
"""Pipeline configuration: loading, defaults and validation.
No trained values are changed here.
"""

from __future__ import annotations

import copy
import json
import os
from pathlib import Path
from typing import Any, Dict, Optional


PROJECT_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_CONFIG_PATH = PROJECT_ROOT / "configs" / "pipeline_config.json"

MODES = ("same_item", "multiple_items")


class ConfigError(ValueError):
    pass


def _deep_update(
    base: Dict[str, Any],
    upd: Dict[str, Any]
) -> Dict[str, Any]:

    for k, v in upd.items():
        if isinstance(v, dict) and isinstance(base.get(k), dict):
            _deep_update(base[k], v)
        else:
            base[k] = v

    return base


def load_config(
    path: Optional[os.PathLike] = None,
    overrides: Optional[Dict[str, Any]] = None
) -> Dict[str, Any]:

    """Load, resolve and validate the pipeline configuration."""

    p = Path(
        path or os.environ.get("BADDEL_CONFIG")
        or DEFAULT_CONFIG_PATH
    )

    cfg = json.loads(p.read_text(encoding="utf-8"))

    if overrides:
        _deep_update(cfg, copy.deepcopy(overrides))

    base = PROJECT_ROOT

    for k, v in list(cfg["paths"].items()):
        pv = Path(v)
        cfg["paths"][k] = str(
            pv if pv.is_absolute()
            else (base / pv).resolve()
        )

    validate_config(cfg)

    return cfg


def validate_config(cfg: Dict[str, Any]) -> None:

    # Final deployment configuration
    deployment = cfg.get("deployment", {})

    required_deployment = {
        "mode": "same_item",
        "damage_strategy": "full_image",
        "multiple_furniture_requires_review": True,
        "physical_identity_verified": False
    }

    for key, expected in required_deployment.items():
        if deployment.get(key) != expected:
            raise ConfigError(
                f"deployment.{key} must be {expected!r}"
            )

    # Supported deployment review policies.
    # Preserve the original policy for comparison
    # and allow the updated submission-level policy.
    allowed_review_policies = (
        "good_no_detection_095",
        "submission_evidence_v2"
    )

    if deployment.get("review_policy") not in allowed_review_policies:
        raise ConfigError(
            "deployment.review_policy must be one of "
            f"{allowed_review_policies}"
        )

    # Research cropping configuration
    dc = cfg["damage_crop"]

    if not 0.0 <= float(dc["padding_fraction"]) <= 1.0:
        raise ConfigError(
            "damage_crop.padding_fraction must be within [0, 1]"
        )

    if int(dc["min_side_px"]) < 1:
        raise ConfigError(
            "damage_crop.min_side_px must be >= 1"
        )

    # Production input limits
    si = cfg["input_modes"]["same_item"]

    if si["min_images"] != 2 or si["max_images"] != 3:
        raise ConfigError(
            "same_item must accept exactly 2–3 images"
        )

    # Internal research mode
    mi = cfg["input_modes"]["multiple_items"]

    if not (
        1 <= int(mi["min_images"]) <= int(mi["max_images"])
    ):
        raise ConfigError(
            "multiple_items image limits are invalid"
        )

    # Target selection
    if float(
        cfg["target_selection"]["dominance_area_ratio"]
    ) < 1.0:
        raise ConfigError(
            "target_selection.dominance_area_ratio must be >= 1"
        )

    # Overlap safety thresholds
    for k in (
        "diagnostic_iou",
        "diagnostic_containment",
        "review_iou",
        "review_same_class_containment",
        "review_cross_class_containment"
    ):
        v = cfg["overlap"].get(k)

        if v is not None and not 0.0 <= float(v) <= 1.0:
            raise ConfigError(
                f"overlap.{k} must be null or within [0, 1]"
            )
