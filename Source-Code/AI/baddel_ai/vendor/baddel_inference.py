"""
Baddel furniture analyzer - the code the APP runs (no training, no CLIP, no notebook).

Load the two trained models ONCE when the server starts, then call analyze() for every request.

    from baddel_inference import FurnitureAnalyzer
    analyzer = FurnitureAnalyzer("models")                  # folder with the 4 export files, see below
    result = analyzer.analyze(["photo1.jpg", "photo2.jpg"])   # 1-3 photos of the SAME room or the SAME item
    print(result["answer"], result["needs_admin_review"])

Files needed in the models folder (they are created by Step 14 of the training notebook, in Baddel_AI_3class/yolo_runs/export):
    furniture_type_cls.pt    the classifier (chair / sofa / table)
    classes.json             class names, image size (320) and the confidence limit (0.70)
    furniture_detector.pt    the item detector (finds every sofa / chair / table in a photo)
    detector.json            detector settings (image size, confidence)
(Ignore the "seat_model" / "seat_prompts" entries of detector.json: seats are now estimated from the shape of the sofa, CLIP is not used.)

Needs only:  pip install ultralytics pillow numpy
"""
from __future__ import annotations

import io
import json
from collections import Counter
from pathlib import Path

import numpy as np
from PIL import Image, ImageOps


class FurnitureAnalyzer:
    # ---- seats are estimated from the sofa's box:  seats = (width/height - SEAT_BASE) / SEAT_STEP
    SEAT_BASE = 0.41           # arms + frame, as a share of the sofa height
    SEAT_STEP = 0.71           # width of one seat, as a share of the sofa height  (too few seats on your photos -> smaller, e.g. 0.55)
    MAX_SEATS = 5
    SINGLE_ITEM_COVER = 0.55   # one detected item that fills >= 55% of the photo = a photo of ONE item
    CLS_OVERRIDE = 0.85        # the classifier corrects the detector only when it is at least this sure

    def __init__(self, models_dir, threshold=None, det_conf=None):
        from ultralytics import YOLO                                  # imported here so the file can be read without ultralytics installed
        d = Path(models_dir)
        cls_path = d / "furniture_type_cls.pt"
        if not cls_path.exists():
            raise FileNotFoundError(f"{cls_path} not found")
        self.cls = YOLO(str(cls_path))
        self.classes = [self.cls.names[i] for i in range(len(self.cls.names))]
        cfg = json.load(open(d / "classes.json")) if (d / "classes.json").exists() else {}
        self.imgsz = int(cfg.get("imgsz", 320))
        self.threshold = float(threshold if threshold is not None else cfg.get("threshold", 0.70))

        det_path = d / "furniture_detector.pt"
        self.det = YOLO(str(det_path)) if det_path.exists() else None   # without a detector every photo is treated as ONE item
        dcfg = json.load(open(d / "detector.json")) if (d / "detector.json").exists() else {}
        self.det_imgsz = int(dcfg.get("imgsz", 640))
        self.det_conf = float(det_conf if det_conf is not None else dcfg.get("conf", 0.35))
        self.name_map = dcfg.get("name_map", {"sofa": "sofa", "chair": "chair", "table": "table"})

    # ------------------------------------------------------------------ small helpers
    @staticmethod
    def _load(photo):
        """path / bytes / PIL image -> RGB image. Phone photos are rotated with the EXIF tag, so it is applied here."""
        if isinstance(photo, Image.Image):
            img = photo
        elif isinstance(photo, (bytes, bytearray)):
            img = Image.open(io.BytesIO(photo))
        else:
            img = Image.open(photo)
        return ImageOps.exif_transpose(img).convert("RGB")

    def _probs(self, img):
        """classifier probabilities for a whole photo (averaged with its mirror image)"""
        p = self.cls.predict(img, imgsz=self.imgsz, verbose=False)[0].probs.data.cpu().numpy()
        q = self.cls.predict(ImageOps.mirror(img), imgsz=self.imgsz, verbose=False)[0].probs.data.cpu().numpy()
        return (p + q) / 2

    def seats_from_box(self, box):
        x1, y1, x2, y2 = box
        ratio = (x2 - x1) / max(1, (y2 - y1))
        return int(min(self.MAX_SEATS, max(1, np.floor((ratio - self.SEAT_BASE) / self.SEAT_STEP + 0.5))))

    @staticmethod
    def _name(label, seats):
        return f"{seats} seater sofa" if label == "sofa" and seats else label

    def _describe(self, items):
        counts = Counter((it["label"], it["seats"]) for it in items)
        parts = []
        for (label, seats), n in sorted(counts.items(), key=lambda kv: str(kv[0])):
            if label == "sofa":
                name = f"{seats} seater sofa" + ("s" if n > 1 else "")
                parts.append(name if n == 1 else f"{n} x {name}")
            else:
                parts.append(f"{n} {label}s" if n > 1 else f"1 {label}")
        return ", ".join(parts)

    # ------------------------------------------------------------------ one photo
    def _find_items(self, img):
        if self.det is None:
            return []
        W, H = img.size
        res = self.det.predict(img, imgsz=self.det_imgsz, conf=self.det_conf, iou=0.5, agnostic_nms=True, verbose=False)[0]
        items = []
        for b in res.boxes:
            label = self.name_map.get(self.det.names[int(b.cls)])
            if label is None:
                continue                                            # lamp, tv, window, bed ... are ignored
            x1, y1, x2, y2 = [int(v) for v in b.xyxy[0].tolist()]
            pad = int(0.03 * max(x2 - x1, y2 - y1))
            crop = img.crop((max(0, x1 - pad), max(0, y1 - pad), min(W, x2 + pad), min(H, y2 + pad)))
            conf = float(b.conf)
            if min(crop.size) >= 32:
                pr = self.cls.predict(crop, imgsz=self.imgsz, verbose=False)[0].probs
                c_label, c_conf = self.cls.names[int(pr.top1)], float(pr.top1conf)
                if c_conf >= self.CLS_OVERRIDE:
                    label = c_label
                if c_label == label:
                    conf = c_conf                                   # the classifier agrees: use its confidence
            seats = self.seats_from_box((x1, y1, x2, y2)) if label == "sofa" else None
            items.append({"label": label, "seats": seats, "confidence": conf, "box": [x1, y1, x2, y2]})
        return items

    def _analyse_photo(self, img):
        W, H = img.size
        items = self._find_items(img)
        covers = len(items) == 1 and (lambda b: (b[2] - b[0]) * (b[3] - b[1]))(items[0]["box"]) >= self.SINGLE_ITEM_COVER * W * H
        mode = "room" if (len(items) >= 2 or (len(items) == 1 and not covers)) else "single_item"
        return {"mode": mode, "items": items, "probs": self._probs(img)}

    # ------------------------------------------------------------------ 1-3 photos of the same room / item
    def analyze(self, photos):
        photos = list(photos)
        if not photos:
            raise ValueError("send at least one photo")
        per = [self._analyse_photo(self._load(p)) for p in photos]
        rooms = [(i, r) for i, r in enumerate(per) if r["mode"] == "room"]
        if rooms and len(rooms) * 2 >= len(per):                    # most photos show a room (a tie counts as a room)
            return self._room_result(rooms, len(per))
        return self._single_result([r for r in per if r["mode"] == "single_item"] or per, len(per))

    def _room_result(self, rooms, n_photos):
        # same room in several photos -> for every item type take the photo that shows the MOST of them (never the sum)
        best = {}
        for i, r in rooms:
            for label in {it["label"] for it in r["items"]}:
                mine = [it for it in r["items"] if it["label"] == label]
                key = (len(mine), sum(it["confidence"] for it in mine))
                if label not in best or key > best[label][0]:
                    best[label] = (key, i, mine)
        items = []
        for label in sorted(best):
            _, photo_idx, mine = best[label]
            for it in sorted(mine, key=lambda it: it["box"][0]):    # left to right
                items.append({**it, "photo": photo_idx, "needs_review": it["confidence"] < self.threshold})
        reasons = [f"{self._name(it['label'], it['seats'])}: confidence {it['confidence']:.0%} is below {self.threshold:.0%}" for it in items if it["needs_review"]]
        return {"type": "room", "answer": self._describe(items), "items": items, "item": None, "photos": n_photos,
                "needs_admin_review": bool(reasons), "reasons": reasons, "threshold": self.threshold}

    def _single_result(self, singles, n_photos):
        probs = np.mean([r["probs"] for r in singles], axis=0)
        k = int(np.argmax(probs)); label, conf = self.classes[k], float(probs[k])
        reasons = []
        if conf < self.threshold:
            reasons.append(f"confidence {conf:.0%} is below {self.threshold:.0%}")
        if len({int(np.argmax(r["probs"])) for r in singles}) > 1:
            reasons.append("the photos give different answers")
        seats = None
        if label == "sofa" and conf >= self.threshold:
            seat_list = [r["items"][0]["seats"] for r in singles if len(r["items"]) == 1 and r["items"][0]["label"] == "sofa"]
            seats = int(np.median(seat_list)) if seat_list else None
        answer = (f"ONE ITEM: {self._name(label, seats)} ({conf:.0%})" if not reasons
                  else f"not sure - looks like {label} ({conf:.0%}), or it is not one of {', '.join(self.classes)}")
        return {"type": "single_item", "answer": answer, "items": [], "photos": n_photos,
                "item": {"label": label, "seats": seats, "confidence": conf, "all_probabilities": {c: float(p) for c, p in zip(self.classes, probs)}},
                "needs_admin_review": bool(reasons), "reasons": reasons, "threshold": self.threshold}


if __name__ == "__main__":                                          # python baddel_inference.py models_folder photo1.jpg [photo2.jpg ...]
    import sys
    print(json.dumps(FurnitureAnalyzer(sys.argv[1]).analyze(sys.argv[2:]), indent=2))
