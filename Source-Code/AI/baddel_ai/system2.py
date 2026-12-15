"""System 2 wrapper: M4 MobileNetV3-Large damage student, using the ORIGINAL FurniturePredictor unchanged."""
from __future__ import annotations

import sys
from pathlib import Path
from typing import Any, Dict

from PIL import Image


class System2:
    def __init__(self, root: str | Path, device: str = "cpu"):
        self.root = Path(root).resolve()
        # The original predictor does sys.path.insert(<root>/inference) and imports furniture_preprocessing from there.
        sys.path.insert(0, str(self.root / "inference"))
        import furniture_inference  # original module, loaded from the project's copy
        self.mod = furniture_inference
        self.predictor = furniture_inference.FurniturePredictor(self.root, device=device)
        self.t_low = float(self.predictor.thr["t_low"])
        self.t_high = float(self.predictor.thr["t_high"])
        self.load_rgb = self.predictor.fp.load_rgb  # original loader (EXIF, alpha -> grey, pixel cap)

    def predict(self, source) -> Dict[str, Any]:
        """The image/crop goes DIRECTLY into the original predict(): original preprocessing (aspect-preserving Lanczos resize
        to 224 + neutral grey padding) and original locked thresholds. Nothing is added in between."""
        return self.predictor.predict(source)
