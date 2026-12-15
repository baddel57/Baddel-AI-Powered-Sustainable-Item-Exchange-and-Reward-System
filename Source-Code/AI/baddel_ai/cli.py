"""Command-line interface for Baddel Integrated AI.

Usage:
    python -m baddel_ai.cli image1.jpg image2.jpg --out result.json
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path


def main(argv=None) -> int:

    ap = argparse.ArgumentParser(
        description="Baddel Integrated Furniture Assessment"
    )

    ap.add_argument(
        "images",
        nargs="+",
        type=Path,
        help="2–3 photographs of the same furniture item"
    )

    ap.add_argument("--config", default=None)

    ap.add_argument(
        "--device",
        default=None,
        choices=["cpu", "cuda"]
    )

    ap.add_argument("--out", type=Path, default=None)

    a = ap.parse_args(argv)

    if not 2 <= len(a.images) <= 3:
        ap.error("Upload 2–3 photographs of the same furniture item.")

    for path in a.images:
        if not path.is_file():
            ap.error(f"Image not found: {path}")

    from .pipeline import BaddelPipeline, InputError

    pipe = BaddelPipeline(
        config_path=a.config,
        device=a.device
    )

    deployment = pipe.cfg["deployment"]

    try:
        result = pipe.analyze(
            [str(p) for p in a.images],
            mode=deployment["mode"],
            names=[p.name for p in a.images],
            damage_strategy=deployment["damage_strategy"],
            review_policy=deployment["review_policy"]
        )

    except InputError as exc:
        print(f"Input error: {exc}", file=sys.stderr)
        return 2

    text = json.dumps(result, indent=2)

    if a.out:
        a.out.parent.mkdir(parents=True, exist_ok=True)
        a.out.write_text(text, encoding="utf-8")
        print(f"Saved: {a.out}")
    else:
        print(text)

    return 0


if __name__ == "__main__":
    sys.exit(main())