"""Verify the SHA-256 checksums of all copied original models/configs/code.  Exit code 0 = all OK.

    python scripts/verify_models.py
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
from baddel_ai.integrity import verify_manifest  # noqa: E402


def main() -> int:
    rep = verify_manifest(ROOT, ROOT / "models" / "MANIFEST_SHA256.json")
    for r in rep["files"]:
        print(f"{r['status']:9s} {r['file']}")
    print(f"\n{sum(r['status']=='OK' for r in rep['files'])}/{rep['n_files']} files verified")
    return 0 if rep["all_ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
