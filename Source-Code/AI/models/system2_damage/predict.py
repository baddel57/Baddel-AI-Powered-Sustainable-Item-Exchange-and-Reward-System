import argparse
import json
from pathlib import Path
from inference.furniture_inference import FurniturePredictor

ROOT = Path(__file__).resolve().parent

def main():
    parser = argparse.ArgumentParser(description='Furniture damage prediction')
    parser.add_argument('image', type=Path)
    parser.add_argument('--device', choices=['cpu', 'cuda'], default='cpu')
    args = parser.parse_args()
    predictor = FurniturePredictor(ROOT, device=args.device)
    print(json.dumps(predictor.predict(args.image), indent=2))

if __name__ == '__main__':
    main()
