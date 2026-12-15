# Furniture Damage Detection — deployment

M4 knowledge-distilled MobileNetV3-Large with M5 uncertainty-aware decisions. Original uploaded weights and shared modules are preserved. No teacher models or training dataset needed.

## Windows setup (Command Prompt)

Extract the ZIP, open a terminal in Furniture_Damage_Model, then run:

```bat
py -3.11 -m venv .venv
.venv\Scripts\activate.bat
python -m pip install -r requirements.txt
python predict.py "C:\path\to\furniture.jpg"
```

CPU is the default. For CUDA, install a compatible PyTorch/torchvision CUDA pair and use `--device cuda`. Existing compatible environments can be reused. The original training environment used different versions; exact numerical parity is not guaranteed.

## Python integration

```python
from pathlib import Path
from inference.furniture_inference import FurniturePredictor
predictor = FurniturePredictor(Path('path/to/Furniture_Damage_Model').resolve(), device='cpu')
result = predictor.predict('furniture.jpg')
print(result)
```

Load the predictor once and reuse it. Input may be a path, image bytes or PIL image. Output is a dictionary with probabilities, decision, confidence, entropy_bits, uncertainty, manual_review_required and raw_logit. Only use trusted checkpoint files (the original loader uses weights_only=False).

## Locked decisions

Good at p <= 0.19; Damaged at p >= 0.5900000000000001; otherwise Uncertain - Manual Review Required. Binary threshold 0.48; no calibration transform. The model assesses condition, not furniture category or damage location. Probabilities are not guaranteed calibrated. Intended for chair, sofa and table images; manual review remains necessary.

## Verification

CPU smoke test passed with PyTorch 2.10.0+cpu and torchvision 0.25.0+cpu: strict state dict loading, 2,972,913 parameters, synthetic RGB image prediction, finite logit, probabilities summing to one and boundary decision checks. This is not an accuracy test. GPU and real-image validation were not repeated. Original held-out test metrics: M4 AUROC 0.9094; M5 selective accuracy 87.65% at 76.58% coverage. Single-image predictions can differ slightly from locked batched evaluation.
