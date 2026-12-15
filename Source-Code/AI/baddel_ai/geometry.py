"""Box geometry: padded crops, minimum-size validation and overlap diagnostics. Pure Python, no models."""
from __future__ import annotations

from typing import Any, Dict, List, Optional, Sequence, Tuple

Box = Tuple[int, int, int, int]  # x1, y1, x2, y2 in ORIGINAL-resolution, EXIF-corrected pixel coordinates


def box_area(b: Sequence[float]) -> float:
    return max(0.0, b[2] - b[0]) * max(0.0, b[3] - b[1])


def intersection_area(a: Sequence[float], b: Sequence[float]) -> float:
    return max(0.0, min(a[2], b[2]) - max(a[0], b[0])) * max(0.0, min(a[3], b[3]) - max(a[1], b[1]))


def iou(a: Sequence[float], b: Sequence[float]) -> float:
    inter = intersection_area(a, b)
    union = box_area(a) + box_area(b) - inter
    return inter / union if union > 0 else 0.0


def containment(a: Sequence[float], b: Sequence[float]) -> float:
    """intersection / area of the SMALLER box (1.0 = the smaller box lies fully inside the larger one)."""
    small = min(box_area(a), box_area(b))
    return intersection_area(a, b) / small if small > 0 else 0.0


def padded_box(box: Sequence[int], width: int, height: int, fraction: float) -> Box:
    """Pad on all four sides by fraction * (longer box side), clamped to the image. Same formula as System 1's 3% padding."""
    x1, y1, x2, y2 = [int(v) for v in box]
    pad = int(round(fraction * max(x2 - x1, y2 - y1)))
    return (max(0, x1 - pad), max(0, y1 - pad), min(width, x2 + pad), min(height, y2 + pad))


def crop_validity(crop_box: Sequence[int], min_side_px: int) -> Tuple[bool, Optional[str]]:
    w, h = crop_box[2] - crop_box[0], crop_box[3] - crop_box[1]
    if w <= 0 or h <= 0:
        return False, "empty crop"
    if min(w, h) < min_side_px:
        return False, f"shorter crop side {min(w, h)}px is below the minimum {min_side_px}px"
    return True, None


def overlap_pairs(dets: List[Dict[str, Any]], cfg: Dict[str, Any]) -> List[Dict[str, Any]]:
    """Pairwise overlap diagnostics for the detections of ONE photo. Nothing is removed or merged.

    Each reported pair has iou, containment (intersection / smaller box), whether the classes match, which
    thresholds it crossed, and whether it triggers a review rule.
    """
    out: List[Dict[str, Any]] = []
    for i in range(len(dets)):
        for j in range(i + 1, len(dets)):
            a, b = dets[i], dets[j]
            iv, ct = iou(a["box"], b["box"]), containment(a["box"], b["box"])
            same = a["label"] == b["label"]
            diag = (iv >= cfg["diagnostic_iou"]) or (ct >= cfg["diagnostic_containment"])
            if not diag:
                continue
            rules = []
            if cfg.get("review_iou") is not None and iv >= cfg["review_iou"]:
                rules.append("review_iou")
            key = "review_same_class_containment" if same else "review_cross_class_containment"
            if cfg.get(key) is not None and ct >= cfg[key]:
                rules.append(key)
            larger = a if box_area(a["box"]) >= box_area(b["box"]) else b
            smaller = b if larger is a else a
            out.append({
                "a": a["id"], "b": b["id"], "labels": [a["label"], b["label"]], "same_class": same,
                "iou": round(iv, 4), "containment": round(ct, 4),
                "smaller_inside_larger": {"smaller": smaller["id"], "larger": larger["id"]} if ct >= cfg["diagnostic_containment"] else None,
                "review_rules_triggered": rules, "review_required": bool(rules),
            })
    return out
