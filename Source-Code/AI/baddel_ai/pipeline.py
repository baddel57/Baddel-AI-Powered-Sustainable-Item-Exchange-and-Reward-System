"""Integrated pipeline: full-image same-item assessment; crop strategy retained for research and multiple items."""
from __future__ import annotations

import time
import logging
from collections import defaultdict
from pathlib import Path
from statistics import median
from typing import Any, Dict, List, Optional, Sequence

from PIL import Image

from . import SCHEMA_VERSION, __version__
from .config import MODES, PROJECT_ROOT, ConfigError, load_config, validate_config
from .fusion import ASSESSED_OUTCOMES, GOOD, DAMAGED, UNCERTAIN, fuse_same_item
from .geometry import box_area, containment, crop_validity, overlap_pairs, padded_box
from .integrity import require_integrity, verify_manifest


class InputError(ValueError):
    """The request itself is invalid (unknown mode, wrong number of images)."""


def _dedupe(reasons: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    seen, out = set(), []
    for r in reasons:
        key = (r["code"], r.get("image"), r.get("detection"), tuple(r["pair"]) if r.get("pair") else None, r["message"])
        if key not in seen:
            seen.add(key)
            out.append(r)
    return out


def _reason(code: str, source: str, message: str, **extra) -> Dict[str, Any]:
    return {"code": code, "source": source, "message": message, **extra}


class BaddelPipeline:
    def __init__(self, config: Optional[Dict[str, Any]] = None, config_path: Optional[str] = None,
                 device: Optional[str] = None, overrides: Optional[Dict[str, Any]] = None):
        self.cfg = config or load_config(config_path, overrides)
        validate_config(self.cfg)
        self.device = device or self.cfg.get("device", "cpu")
        self.integrity: Dict[str, Any]
        manifest = Path(self.cfg["paths"]["manifest"])
        if self.cfg["integrity"]["verify_on_startup"]:
            self.integrity = require_integrity(PROJECT_ROOT, manifest)  # raises IntegrityError on any mismatch
        else:
            self.integrity = {"all_ok": None, "note": "integrity verification disabled by configuration"}
        from .system1 import System1  # heavy imports after the integrity gate
        from .system2 import System2
        self.s1 = System1(self.cfg["paths"]["system1_dir"])
        self.s2 = System2(self.cfg["paths"]["system2_dir"], device=self.device)
        self._check_locked_values()
        self._crop_kw: Dict[str, Any] = {}

    # ------------------------------------------------------------------ safety: preserved original settings
    def _check_locked_values(self) -> None:
        lk = self.cfg["locked_original_settings"]
        actual = {
            "system1_classifier_threshold": self.s1.threshold,
            "system1_detector_conf": self.s1.det_conf,
            "system2_t_low": self.s2.t_low,
            "system2_t_high": self.s2.t_high,
            "system2_classification_threshold": float(self.s2.predictor.thr["classification"]),
        }
        for k, v in actual.items():
            if abs(float(lk[k]) - float(v)) > 1e-12:
                raise ConfigError(f"locked original setting {k}: config says {lk[k]} but the original model config has {v}")

    # ------------------------------------------------------------------ building blocks (also used by the evaluation)
    def load_image(self, source) -> Image.Image:
        return self.s2.load_rgb(source)

    def assess_full_image(self, source) -> Dict[str, Any]:
        """E1 baseline: original System 2 prediction on the whole original image (no detection, no crop)."""
        return self.s2.predict(source)

    def assess_detection(self, img: Image.Image, det: Dict[str, Any], padding_fraction: Optional[float] = None,
                         min_side_px: Optional[int] = None, crop_sink: Optional[Dict[str, Image.Image]] = None,
                         sink_key: Optional[str] = None) -> Dict[str, Any]:
        """Crop `det` directly from the original-resolution image and pass the crop to System 2."""
        dc = self.cfg["damage_crop"]
        frac = float(dc["padding_fraction"] if padding_fraction is None else padding_fraction)
        mins = int(dc["min_side_px"] if min_side_px is None else min_side_px)
        W, H = img.size
        cb = padded_box(det["box"], W, H, frac)
        ok, why = crop_validity(cb, mins)
        rec: Dict[str, Any] = {
            "crop": {"detector_box": list(det["box"]), "padded_box": list(cb), "padding_fraction": frac,
                     "min_side_px": mins, "width": cb[2] - cb[0], "height": cb[3] - cb[1], "valid": ok, "invalid_reason": why},
            "status": "Assessed", "damage": None, "outcome": None, "error": None,
        }
        if not ok:
            rec["status"], rec["outcome"] = "InvalidCrop", "InvalidCrop"
            return rec
        crop = img.crop(cb)  # direct crop of the original-resolution image; no resizing, no re-encoding
        if crop_sink is not None and sink_key is not None:
            crop_sink[sink_key] = crop
        try:
            r = self.s2.predict(crop)
        except Exception as exc:  # noqa: BLE001 - any model/preprocessing failure is a failed assessment
            rec["status"], rec["outcome"], rec["error"] = "AssessmentFailed", "AssessmentFailed", "Inference or image processing failed"
            return rec
        decision = GOOD if r["decision"] == "Good" else DAMAGED if r["decision"] == "Damaged" else UNCERTAIN
        rec["damage"] = {
            "decision": decision, "damaged_probability": float(r["damaged_probability"]),
            "good_probability": float(r["good_probability"]), "confidence": float(r["confidence"]),
            "entropy_bits": float(r["entropy_bits"]), "uncertainty_level": r["uncertainty"],
            "system2_manual_review_required": bool(r["manual_review_required"]), "raw_logit": float(r["raw_logit"]),
        }
        rec["outcome"] = decision
        return rec

    def assess_full_image_fallback(self, img: Image.Image) -> Dict[str, Any]:
        """Assess the original image when a reliable target crop is unavailable."""
        rec = {"crop": None, "status": "Assessed", "damage": None,
               "outcome": None, "error": None}
        try:
            r = self.assess_full_image(img)
        except Exception:
            rec["status"], rec["outcome"], rec["error"] = (
                "AssessmentFailed", "AssessmentFailed", "Inference or image processing failed")
            return rec
        decision = GOOD if r["decision"] == "Good" else DAMAGED if r["decision"] == "Damaged" else UNCERTAIN
        rec["damage"] = {
            "decision": decision, "damaged_probability": float(r["damaged_probability"]),
            "good_probability": float(r["good_probability"]), "confidence": float(r["confidence"]),
            "entropy_bits": float(r["entropy_bits"]), "uncertainty_level": r["uncertainty"],
            "system2_manual_review_required": bool(r["manual_review_required"]), "raw_logit": float(r["raw_logit"]),
        }
        rec["outcome"] = decision
        return rec

    # ------------------------------------------------------------------ per-photo analysis
    def _photo(self, idx: int, name: str, source, cache: Optional[Dict[str, Any]] = None, cache_key: Optional[str] = None) -> Dict[str, Any]:
        base = {"index": idx, "name": name}
        try:
            img = self.load_image(source)
        except Exception as exc:  # noqa: BLE001
            return {**base, "status": "ImageLoadFailed", "error": "Inference or image processing failed", "_img": None}
        if cache is not None and cache_key in cache:  # evaluation only: System 1 does not depend on the crop padding
            s1 = cache[cache_key]
        else:
            try:
                s1 = self.s1.analyse_photo(img)
            except Exception:
                logging.getLogger(__name__).exception("System 1 inference failed")
                return {**base, "status": "AssessmentFailed", "error": "Furniture identification failed", "_img": None}
            if cache is not None and cache_key is not None:
                cache[cache_key] = s1
        overlaps = overlap_pairs(s1["detections"], self.cfg["overlap"])
        return {**base, "status": "Loaded", "width": img.size[0], "height": img.size[1], "_img": img, "system1": s1,
                "overlaps": overlaps}

    def _s1_photo_reasons(self, ph: Dict[str, Any]) -> List[Dict[str, Any]]:
        """System 1's EXISTING review requirements, applied per photograph."""
        thr, s1, out = self.s1.threshold, ph["system1"], []
        if s1["mode"] == "room":  # original room rule: any item below the classifier confidence limit
            for d in s1["detections"]:
                if d["confidence"] < thr:
                    out.append(_reason("S1_LOW_CONFIDENCE", "system1", f"{d['label']} confidence {d['confidence']:.0%} is below {thr:.0%}",
                                       image=ph["index"], detection=d["id"]))
        else:  # original single-item rule: whole-image classification below the limit
            fc = s1["full_image_classification"]
            if fc["below_threshold"] and s1["detections"]:
                out.append(_reason("S1_LOW_CONFIDENCE", "system1", f"photo classification {fc['label']} {fc['confidence']:.0%} is below {thr:.0%}",
                                   image=ph["index"]))
        return out

    def _overlap_reasons(self, ph: Dict[str, Any]) -> List[Dict[str, Any]]:
        out = []
        for p in ph["overlaps"]:
            if p["review_required"]:
                out.append(_reason("OVERLAP_REVIEW", "overlap", f"overlapping detections {p['a']}/{p['b']} (IoU {p['iou']}, containment {p['containment']}); rules {p['review_rules_triggered']}",
                                   image=ph["index"], pair=[p["a"], p["b"]]))
        return out

    @staticmethod
    def _public_photo(ph: Dict[str, Any]) -> Dict[str, Any]:
        return {k: v for k, v in ph.items() if not k.startswith("_")}

    # ------------------------------------------------------------------ public API
    def analyze(self, images: Sequence[Any], mode: str, names: Optional[Sequence[str]] = None,
                crop_sink: Optional[Dict[str, Image.Image]] = None, padding_fraction: Optional[float] = None,
                min_side_px: Optional[int] = None, detection_cache: Optional[Dict[str, Any]] = None,
                cache_keys: Optional[Sequence[str]] = None, *, _research: bool = False, damage_strategy: Optional[str] = None, review_policy: Optional[str] = None) -> Dict[str, Any]:
        """images: paths, bytes or PIL images. mode: 'same_item' or 'multiple_items'.
        crop_sink: optional dict that receives the PIL damage crops keyed 'img{i}_{detection id}' (for notebooks/debugging).
        padding_fraction / min_side_px: per-call override of the provisional crop settings (used by the evaluation grid).
        detection_cache + cache_keys: evaluation-only reuse of System 1 results across padding values."""
        deployment = self.cfg["deployment"]
        if damage_strategy is None:
            damage_strategy = deployment["damage_strategy"]
        if review_policy is None:
            review_policy = "mandatory" if _research else deployment["review_policy"]
        if damage_strategy not in ("full_image", "crop"):
            raise InputError("Unknown damage strategy")
        if review_policy not in ("mandatory", "good_no_detection_090", "good_no_detection_095", "submission_evidence_v2"):
            raise InputError("Unknown review policy")
        t0 = time.perf_counter()
        if mode not in MODES:
            raise InputError(f"mode must be one of {MODES}, got {mode!r}")
        images = list(images)
        lim = self.cfg["input_modes"][mode]
        if not (1 if _research else lim["min_images"]) <= len(images) <= lim["max_images"]:
            raise InputError(f"{mode} accepts {lim['min_images']} to {lim['max_images']} images, got {len(images)}")
        names = list(names) if names else [f"image_{i + 1}" for i in range(len(images))]
        photos = [self._photo(i, names[i], src, detection_cache, cache_keys[i] if cache_keys else None) for i, src in enumerate(images)]
        original = self.s1.aggregate(photos, mode)
        self._crop_kw = {"padding_fraction": padding_fraction, "min_side_px": min_side_px}
        res = self._same_item(photos, crop_sink, original, damage_strategy, review_policy) if mode == "same_item" else self._multiple_items(photos, crop_sink, original)
        res.update({
            "schema_version": SCHEMA_VERSION, "software_version": __version__, "mode": mode, "n_images": len(images),
            "config_used": {k: self.cfg[k] for k in ("damage_crop", "target_selection", "overlap", "locked_original_settings")},
            "damage_strategy": damage_strategy if mode == "same_item" else "crop",
            "review_policy": review_policy if mode == "same_item" else "mandatory",
            "model_integrity_verified": self.integrity.get("all_ok"),
            "elapsed_seconds": round(time.perf_counter() - t0, 3),
        })
        return res

    # ------------------------------------------------------------------ same_item
    def _select_target(self, ph: Dict[str, Any]):
        dets = ph["system1"]["detections"]
        if not dets:
            return None, "DetectionFailed", "no supported furniture detected"
        if len(dets) == 1:
            return dets[0], None, "only one furniture detection in the photo"
        ranked = sorted(dets, key=lambda d: box_area(d["box"]), reverse=True)
        a0, a1 = box_area(ranked[0]["box"]), box_area(ranked[1]["box"])
        ratio = a0 / a1 if a1 > 0 else float("inf")
        need = float(self.cfg["target_selection"]["dominance_area_ratio"])
        if ratio >= need:
            return ranked[0], None, f"largest detection is {ratio:.2f}x the second largest (required >= {need})"
        return None, "AmbiguousTarget", f"largest detection is only {ratio:.2f}x the second largest (required >= {need})"

    def _same_item(self, photos, crop_sink, original, damage_strategy="full_image", review_policy="mandatory") -> Dict[str, Any]:
        outcomes: List[str] = []
        probs: List[Optional[float]] = []
        extra: List[Dict[str, Any]] = []
        images_out = []
        targets = []
        for ph in photos:
            out = self._public_photo(ph)
            if ph["status"] != "Loaded":
                outcomes.append(ph["status"]); probs.append(None); images_out.append({**out, "outcome": ph["status"], "damage_probability": None})
                continue
            target, fail, why = self._select_target(ph)
            expected = ((original or {}).get("item") or {}).get("label")
            if target is not None and expected and target["label"] != expected:
                target, fail, why = None, "DetectionFailed", "selected detection does not match the combined furniture category"
            out["target_selection"] = {"selected_detection": target["id"] if target else None, "rule": why}
            rsn = self._overlap_reasons(ph)
            if damage_strategy == "full_image":
                if len(ph["system1"]["detections"]) > 1:
                    rsn.append(_reason("MULTIPLE_FURNITURE_DETECTED", "system1",
                                       "More than one supported furniture detection in a single-item submission", image=ph["index"]))
                a = self.assess_full_image_fallback(ph["_img"])
                out["damage_input"] = "full_image"
                out["fallback_reason"] = None
                if fail:
                    code = "DETECTION_FAILED" if fail == "DetectionFailed" else "AMBIGUOUS_TARGET"
                    rsn.append(_reason(code, "system1", why, image=ph["index"]))
                if target is not None and self.cfg["overlap"]["same_item_review_if_target_overlapped"]:
                    for pair in ph["overlaps"]:
                        if target["id"] in (pair["a"], pair["b"]) and pair["containment"] >= self.cfg["overlap"]["diagnostic_containment"]:
                            rsn.append(_reason("TARGET_OVERLAPPED", "overlap", "Target overlaps another detection", image=ph["index"]))
            else:
                fallback_reason = fail if target is None else None
                a = None
                if target is not None:
                    a = self.assess_detection(ph["_img"], target, **self._crop_kw, crop_sink=crop_sink, sink_key=f"img{ph['index']}_{target['id']}")
                    if a["outcome"] == "InvalidCrop":
                        fallback_reason = "InvalidCrop"
                        out["failed_crop_assessment"] = a
                    targets.append((ph["index"], target))
                    if self.cfg["overlap"]["same_item_review_if_target_overlapped"]:
                        thr = self.cfg["overlap"]["diagnostic_containment"]
                        for p in ph["overlaps"]:
                            if target["id"] in (p["a"], p["b"]) and p["containment"] >= thr:
                                rsn.append(_reason("TARGET_OVERLAPPED", "overlap",
                                                   f"target {target['id']} overlaps {p['b'] if p['a'] == target['id'] else p['a']} (containment {p['containment']})",
                                                   image=ph["index"]))
                if fallback_reason is not None:
                    code = {"DetectionFailed": "DETECTION_FAILED", "AmbiguousTarget": "AMBIGUOUS_TARGET",
                            "InvalidCrop": "INVALID_CROP"}[fallback_reason]
                    rsn.append(_reason(code, "pipeline", f"{fallback_reason}: full-image fallback used; target crop not verified", image=ph["index"]))
                    a = self.assess_full_image_fallback(ph["_img"])
                    out["damage_input"] = "full_image_fallback"
                else:
                    out["damage_input"] = "crop"
                out["fallback_reason"] = fallback_reason
            out["assessment"] = a
            outcome, damage = a["outcome"], a["damage"]
            if damage and damage["system2_manual_review_required"]:
                rsn.append(_reason("S2_REVIEW", "system2", "Original System 2 review required", image=ph["index"]))
            out["outcome"] = outcome
            out["damage_probability"] = damage["damaged_probability"] if damage else None
            out["review_reasons"] = rsn
            outcomes.append(outcome)
            probs.append(out["damage_probability"])
            extra.extend(rsn)
            images_out.append(out)

        item = (original or {}).get("item") or {}
        furniture = {"category": item.get("label"), "category_confidence": item.get("confidence"),
                     "all_probabilities": item.get("all_probabilities"),
                     "sofa_seats_estimate": item.get("seats"),
                     "category_per_image": {str(ph["index"]): ph["system1"]["full_image_classification"]
                                            for ph in photos if ph["status"] == "Loaded"}}
        for message in (original or {}).get("reasons", []):
            extra.append(_reason("CATEGORY_DISAGREEMENT" if "different answers" in message else "S1_REVIEW",
                                 "system1", message))

        if (original or {}).get("needs_admin_review") and not (original or {}).get("reasons"):
            extra.append(_reason("S1_REVIEW", "system1", "Original System 1 review required"))
        
        # High-confidence exception when all detections are missing.
        if damage_strategy == "full_image" and review_policy != "mandatory":

            threshold = .90 if review_policy.endswith("090") else .95

            all_good = bool(outcomes) and all(
                o == GOOD for o in outcomes
            )

            all_damaged = bool(outcomes) and all(
                o == DAMAGED for o in outcomes
            )

            all_loaded = all(
                ph["status"] == "Loaded"
                for ph in photos
            )

            all_missing_detections = all(
                ph["status"] == "Loaded"
                and not ph["system1"]["detections"]
                for ph in photos
            )

            only_detection_failures = bool(extra) and all(
                r["code"] == "DETECTION_FAILED"
                and r["message"] == "no supported furniture detected"
                for r in extra
            )

            combined_category_reliable = (
                item.get("label") in ("chair", "table")
                and (item.get("confidence") or 0) >= threshold
                and not (original or {}).get(
                    "needs_admin_review", False
                )
            )

            individual_categories_reliable = (
                all_loaded
                and all(
                    ph["system1"]["full_image_classification"].get("label")
                    == item.get("label")
                    and (
                        ph["system1"]["full_image_classification"].get("confidence")
                        or 0
                    ) >= .95
                    and not ph["system1"]["full_image_classification"].get(
                        "below_threshold", True
                    )
                    for ph in photos
                )
            )

            # Preserve the original Good-only exception.
            original_good_exception = all_good

            # Extend V2 to consistently Damaged submissions.
            v2_damaged_exception = (
                review_policy == "submission_evidence_v2"
                and 2 <= len(photos) <= 3
                and all_damaged
                and individual_categories_reliable
                and all(p is not None for p in probs)
            )

            if (
                (original_good_exception or v2_damaged_exception)
                and combined_category_reliable
                and all_missing_detections
                and only_detection_failures
            ):
                extra = []

                # Preserve individual diagnostics under V2.
                if review_policy != "submission_evidence_v2":
                    for out in images_out:
                        out["review_reasons"] = []


        # Resolve individual review reasons using submission-level evidence.
        use_submission_policy = (
            review_policy == "submission_evidence_v2"
            and damage_strategy == "full_image"
            and len(photos) >= 2
        )
        if use_submission_policy:
            category = item.get("label")
            threshold = float(self.cfg["locked_original_settings"]["system1_classifier_threshold"])
            loaded = [ph for ph in photos if ph["status"] == "Loaded"]
            category_reliable = (
                category in ("chair", "sofa", "table")
                and (item.get("confidence") or 0) >= threshold
                and not (original or {}).get("needs_admin_review", False)
            )
            seats_resolved = category != "sofa" or (item.get("seats") or 0) > 0
            reliable_views = set()
            conflicting_views = set()

            for ph in loaded:
                idx = ph["index"]
                dets = ph["system1"]["detections"]
                cls = ph["system1"]["full_image_classification"]
                if cls.get("label") != category and (cls.get("confidence") or 0) >= threshold:
                    conflicting_views.add(idx)
                if (
                    len(dets) == 1
                    and dets[0].get("label") == category
                    and (dets[0].get("confidence") or 0) >= threshold
                    and not dets[0].get("below_classifier_threshold", True)
                    and cls.get("label") == category
                    and (cls.get("confidence") or 0) >= threshold
                    and not cls.get("below_threshold", True)
                ):
                    reliable_views.add(idx)

            if conflicting_views:
                extra.append(_reason("CATEGORY_DISAGREEMENT", "system1",
                                     "Confident category conflict across photographs"))
            if not seats_resolved:
                extra.append(_reason("SOFA_SEATS_UNRESOLVED", "system1",
                                     "Sofa seat estimate could not be resolved"))

            if category_reliable and seats_resolved and reliable_views and not conflicting_views:
                resolved_images = set()
                for ph in loaded:
                    idx = ph["index"]
                    if not (reliable_views - {idx}):
                        continue
                    dets = ph["system1"]["detections"]
                    cls = ph["system1"]["full_image_classification"]
                    if not dets:
                        resolved_images.add(idx)
                    elif (
                        len(dets) == 1
                        and dets[0].get("label") != category
                        and cls.get("label") == category
                        and (cls.get("confidence") or 0) >= threshold
                        and not cls.get("below_threshold", True)
                    ):
                        resolved_images.add(idx)

                # Keep per-image diagnostics; remove only resolved top-level reasons.
                extra = [
                    r for r in extra
                    if not (
                        r["code"] == "DETECTION_FAILED"
                        and r.get("image") in resolved_images
                        and r["message"] in (
                            "no supported furniture detected",
                            "selected detection does not match the combined furniture category"
                        )
                    )
                ]

        fused = fuse_same_item(
            outcomes, probs, extra_review_reasons=extra,
            review_policy="submission_evidence_v2" if use_submission_policy else "mandatory"
        )
        uniq = _dedupe(fused["review_reasons"])
        fused["review_reasons"] = uniq
        return {"system1_result": original, "quantity": 1, "furniture": furniture, "condition": fused["condition"],
                "damage_evidence_score": fused["damage_evidence_score"], "damage_evidence_note": fused["damage_evidence_note"],
                "manual_review_required": fused["manual_review_required"], "review_reasons": uniq,
                "n_valid_assessments": fused["n_valid_assessments"], "images": images_out}

    # ------------------------------------------------------------------ multiple_items
    def _multiple_items(self, photos, crop_sink, original) -> Dict[str, Any]:
        items, photos_out, top_reasons = [], [], []
        for ph in photos:
            out = self._public_photo(ph)
            if ph["status"] != "Loaded":
                r = _reason("IMAGE_LOAD_FAILED" if ph["status"] == "ImageLoadFailed" else "ASSESSMENT_FAILED", "pipeline", ph["error"], image=ph["index"])
                out["review_reasons"] = [r]; top_reasons.append(r); photos_out.append(out); continue
            prs = self._overlap_reasons(ph)
            if not ph["system1"]["detections"]:
                prs.append(_reason("DETECTION_FAILED", "fusion", "no supported furniture detected in the image", image=ph["index"]))
            involved = defaultdict(list)
            for p in ph["overlaps"]:
                involved[p["a"]].append(p["b"]); involved[p["b"]].append(p["a"])
            for d in ph["system1"]["detections"]:
                a = self.assess_detection(ph["_img"], d, **self._crop_kw, crop_sink=crop_sink, sink_key=f"img{ph['index']}_{d['id']}")
                irs = []
                if a["damage"] and a["damage"]["system2_manual_review_required"]:
                    irs.append(_reason("S2_REVIEW", "system2", "Original System 2 review required", image=ph["index"], detection=d["id"]))
                if a["outcome"] == UNCERTAIN:
                    irs.append(_reason("IMAGE_UNCERTAIN", "system2", "item classified Uncertain by System 2", image=ph["index"], detection=d["id"]))
                elif a["outcome"] in ("InvalidCrop", "AssessmentFailed"):
                    irs.append(_reason("INVALID_CROP" if a["outcome"] == "InvalidCrop" else "ASSESSMENT_FAILED", "pipeline",
                                       a["crop"]["invalid_reason"] or a["error"], image=ph["index"], detection=d["id"]))
                if d["below_classifier_threshold"]:
                    irs.append(_reason("S1_LOW_CONFIDENCE", "system1", f"{d['label']} confidence {d['confidence']:.0%} is below {self.s1.threshold:.0%}", image=ph["index"], detection=d["id"]))
                for p in ph["overlaps"]:
                    if d["id"] in (p["a"], p["b"]) and p["review_required"]:
                        irs.append(_reason("OVERLAP_REVIEW", "overlap", f"overlaps {p['b'] if p['a'] == d['id'] else p['a']} (IoU {p['iou']}, containment {p['containment']})", image=ph["index"], detection=d["id"]))
                items.append({
                    "item_id": f"p{ph['index']}_{d['id']}", "photo_index": ph["index"], "detection": d, "assessment": a,
                    "condition": a["outcome"] if a["outcome"] in ASSESSED_OUTCOMES else UNCERTAIN,
                    "assessed": a["outcome"] in ASSESSED_OUTCOMES,
                    "damage_probability": a["damage"]["damaged_probability"] if a["damage"] else None,
                    "overlaps_with": involved.get(d["id"], []), "manual_review_required": bool(irs), "review_reasons": irs,
                })
            out["review_reasons"] = prs
            photos_out.append(out)
            top_reasons.extend(prs)
        for it in items:
            top_reasons.extend(it["review_reasons"])
        counts = {"Good": 0, "Damaged": 0, "Uncertain": 0, "not_assessed": 0}
        cats: Dict[str, int] = defaultdict(int)
        for it in items:
            counts[it["condition"] if it["assessed"] else "not_assessed"] += 1
            cats[it["detection"]["label"]] += 1
        for message in (original or {}).get("reasons", []):
            top_reasons.append(_reason("S1_REVIEW", "system1", message))
        return {
            "system1_result": original,
            "quantity": len(original["items"]) if original else None,
            "quantity_note": "Original System 1 category-max estimate, not verified unique identities.",
            "detected_instances": len(items),
            "detected_instances_note": "Individual detections. Items of the same category in different photographs are NOT assumed to be the same physical item, and no de-duplication across photographs is attempted.",
            "category_counts_detected_instances": dict(cats), "condition_counts": counts, "items": items,
            "manual_review_required": bool(top_reasons), "review_reasons": _dedupe(top_reasons), "photos": photos_out,
        }
