"""Draw detections (solid boxes) and padded damage crops (dashed-style thin boxes) on an image. Debug/notebook helper."""
from __future__ import annotations

from typing import Any, Dict, Optional

from PIL import Image, ImageDraw

_COL = {"Good": (21, 128, 61), "Damaged": (220, 38, 38), "Uncertain": (217, 119, 6)}


def draw_overlay(img: Image.Image, photo: Dict[str, Any], items: Optional[list] = None, max_side: int = 900) -> Image.Image:
    """photo: one entry of result['images'] (same_item) or result['photos'] (multiple_items); items: result['items'] filtered to this photo."""
    out = img.copy()
    d = ImageDraw.Draw(out)
    dets = photo["system1"]["detections"] if "system1" in photo else []
    cond = {}
    for it in items or []:
        cond[it["detection"]["id"]] = it["condition"] if it["assessed"] else "Uncertain"
    if "assessment" in photo and photo.get("assessment") and photo.get("target_selection", {}).get("selected_detection"):
        a = photo["assessment"]
        cond[photo["target_selection"]["selected_detection"]] = a["outcome"] if a["outcome"] in _COL else "Uncertain"
    for det in dets:
        c = _COL.get(cond.get(det["id"]), (60, 60, 60))
        d.rectangle(det["box"], outline=c, width=max(2, out.size[0] // 250))
        d.text((det["box"][0] + 3, det["box"][1] + 3), f"{det['id']} {det['label']} {det['confidence']:.2f}", fill=c)
    s = max_side / max(out.size)
    return out.resize((int(out.size[0] * s), int(out.size[1] * s))) if s < 1 else out


def per_image_table(result: Dict[str, Any]):
    """same_item result -> one row per photograph (pandas DataFrame)."""
    import pandas as pd
    rows = []
    for im in result["images"]:
        a = im.get("assessment") or {}
        d = a.get("damage") or {}
        c = a.get("crop") or {}
        rows.append({"image": im["name"], "outcome": im["outcome"], "S1 mode": im.get("system1", {}).get("mode"),
                     "n detections": len(im.get("system1", {}).get("detections", [])),
                     "target": (im.get("target_selection") or {}).get("selected_detection"),
                     "damage p": None if d.get("damaged_probability") is None else round(d["damaged_probability"], 4),
                     "crop (w x h)": f"{c.get('width')} x {c.get('height')}" if c else None,
                     "review reasons": ", ".join(sorted({r["code"] for r in im.get("review_reasons", [])})) or "-"})
    return pd.DataFrame(rows)


def items_table(result: Dict[str, Any]):
    """multiple_items result -> one row per detected item (pandas DataFrame)."""
    import pandas as pd
    rows = []
    for it in result["items"]:
        d = it["detection"]
        rows.append({"item_id": it["item_id"], "label": d["label"], "S1 conf": round(d["confidence"], 3), "box": d["box"],
                     "condition": it["condition"] if it["assessed"] else f"not assessed ({it['assessment']['outcome']})",
                     "damage p": None if it["damage_probability"] is None else round(it["damage_probability"], 4),
                     "review": it["manual_review_required"], "reasons": ", ".join(sorted({r["code"] for r in it["review_reasons"]})) or "-"})
    return pd.DataFrame(rows)
