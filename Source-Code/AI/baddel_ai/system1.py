"""System 1 wrapper: furniture detector (YOLO) + furniture type classifier (YOLO-cls).

The ORIGINAL, unmodified System 1 code (baddel_ai/vendor/baddel_inference.py, SHA-256 verified) is used as the base
class. The only extension is `_find_items`, which returns exactly the same label / seats / confidence / box as the
original and additionally records the raw detector and classifier outputs for transparency. Equivalence with the
original `_find_items` is checked by tests/test_system1_equivalence.py.
"""
from __future__ import annotations

from pathlib import Path
from typing import Any, Dict

import numpy as np
from PIL import Image

from .vendor.baddel_inference import FurnitureAnalyzer as _OriginalAnalyzer


class _DetailedAnalyzer(_OriginalAnalyzer):
    def _find_items(self, img):  # same logic as the original, plus provenance fields
        if self.det is None:
            return []
        W, H = img.size
        res = self.det.predict(img, imgsz=self.det_imgsz, conf=self.det_conf, iou=0.5, agnostic_nms=True, verbose=False)[0]
        items = []
        for b in res.boxes:
            det_label_raw = self.det.names[int(b.cls)]
            label = self.name_map.get(det_label_raw)
            if label is None:
                continue  # lamp, tv, window, bed ... are ignored (original behaviour)
            x1, y1, x2, y2 = [int(v) for v in b.xyxy[0].tolist()]
            pad = int(0.03 * max(x2 - x1, y2 - y1))  # ORIGINAL 3% classification padding
            crop = img.crop((max(0, x1 - pad), max(0, y1 - pad), min(W, x2 + pad), min(H, y2 + pad)))
            conf = float(b.conf)
            det_conf = conf
            c_label = c_conf = None
            if min(crop.size) >= 32:
                pr = self.cls.predict(crop, imgsz=self.imgsz, verbose=False)[0].probs
                c_label, c_conf = self.cls.names[int(pr.top1)], float(pr.top1conf)
                if c_conf >= self.CLS_OVERRIDE:
                    label = c_label
                if c_label == label:
                    conf = c_conf
            seats = self.seats_from_box((x1, y1, x2, y2)) if label == "sofa" else None
            items.append({"label": label, "seats": seats, "confidence": conf, "box": [x1, y1, x2, y2],
                          "detector_label": self.name_map.get(det_label_raw), "detector_confidence": det_conf,
                          "classifier_label": c_label, "classifier_confidence": c_conf})
        return items


class System1:
    def __init__(self, models_dir: str | Path):
        self.analyzer = _DetailedAnalyzer(str(models_dir))
        self.threshold = self.analyzer.threshold
        self.det_conf = self.analyzer.det_conf
        self.classes = list(self.analyzer.classes)

    def analyse_photo(self, img: Image.Image) -> Dict[str, Any]:
        """Run the original per-photo analysis on an EXIF-corrected RGB image.

        Detections are ALWAYS returned, including when the original logic labels the photo 'single_item'
        (the original single-item result discarded them).
        """
        raw = self.analyzer._analyse_photo(img)
        W, H = img.size
        dets = []
        for k, it in enumerate(raw["items"]):
            b = it["box"]
            dets.append({
                "id": f"d{k}", "label": it["label"], "seats_estimate": it["seats"],
                "confidence": it["confidence"], "box": list(b),
                "box_area_fraction": round(((b[2] - b[0]) * (b[3] - b[1])) / float(W * H), 4),
                "detector_label": it["detector_label"], "detector_confidence": it["detector_confidence"],
                "classifier_label": it["classifier_label"], "classifier_confidence": it["classifier_confidence"],
                "below_classifier_threshold": it["confidence"] < self.threshold,
            })
        probs = np.asarray(raw["probs"], dtype=float)
        k = int(np.argmax(probs))
        return {
            "mode": raw["mode"],  # System 1's original 'room' / 'single_item' decision (informational)
            "detections": dets,
            "full_image_classification": {
                "label": self.classes[k], "confidence": float(probs[k]),
                "all_probabilities": {c: float(p) for c, p in zip(self.classes, probs)},
                "below_threshold": bool(probs[k] < self.threshold),
            },
        }

    def aggregate(self, photos, mode):
        """Use the original aggregation methods on already computed original predictions."""
        per = []
        for ph in photos:
            if ph["status"] != "Loaded":
                continue
            s = ph["system1"]
            raw = {"mode": s["mode"], "probs": np.array(
                [s["full_image_classification"]["all_probabilities"][c] for c in self.classes], dtype=np.float32),
                "items": [{"label": d["label"], "seats": d["seats_estimate"],
                           "confidence": d["confidence"], "box": d["box"]} for d in s["detections"]]}
            per.append((ph["index"], raw))
        if not per:
            return None
        rooms = [(i, r) for i, r in per if r["mode"] == "room"]
        singles = [r for _, r in per if r["mode"] == "single_item"]
        if mode == "same_item":
            return self.analyzer._single_result(singles or [r for _, r in per], len(photos))
        return self.analyzer._room_result(rooms or per, len(photos))
