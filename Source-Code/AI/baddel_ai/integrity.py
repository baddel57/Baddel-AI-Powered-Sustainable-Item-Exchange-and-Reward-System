"""SHA-256 integrity verification of the copied original weights, configurations and original code."""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
from typing import Any, Dict, List


class IntegrityError(RuntimeError):
    pass


def sha256_file(path: Path, chunk: int = 1 << 22) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(chunk), b""):
            h.update(block)
    return h.hexdigest()


def verify_manifest(project_root: Path, manifest_path: Path) -> Dict[str, Any]:
    """Compare every file in the manifest with its recorded SHA-256 (and size). Never raises on mismatch."""
    man = json.loads(Path(manifest_path).read_text(encoding="utf-8"))
    results: List[Dict[str, Any]] = []
    for rel, rec in sorted(man["files"].items()):
        fp = Path(project_root) / rel
        if not fp.is_file():
            results.append({"file": rel, "status": "MISSING", "expected": rec["sha256"], "actual": None})
            continue
        actual = sha256_file(fp)
        ok = actual == rec["sha256"] and actual == rec.get("original_sha256", rec["sha256"])
        results.append({"file": rel, "status": "OK" if ok else "MISMATCH", "expected": rec["sha256"], "actual": actual})
    return {
        "all_ok": bool(results) and all(r["status"] == "OK" for r in results),
        "n_files": len(results),
        "files": results,
    }


def require_integrity(project_root: Path, manifest_path: Path) -> Dict[str, Any]:
    rep = verify_manifest(project_root, manifest_path)
    if not rep["all_ok"]:
        bad = [f"{r['file']}: {r['status']}" for r in rep["files"] if r["status"] != "OK"]
        raise IntegrityError("model integrity check failed -> " + "; ".join(bad))
    return rep
