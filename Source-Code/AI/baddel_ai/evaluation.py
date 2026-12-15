"""Evaluation utilities for E1 / E2 / E3 and multi-view damage-priority fusion.

NOTHING here trains or tunes the models. The original weights and the locked System 2 thresholds are untouched; the
integration strategy and review policy are selected on development data only.

Required labelled-data CSV (one row per photograph) - see evaluation/README.md:
    image_path, item_id, split, item_label [, image_label, view_order, category]
    split in {dev, test}; labels in {Good, Damaged}. All photographs of one physical item share an item_id and
    must be in the same split (checked: item-level leakage is rejected).
The furniture-CLASSIFICATION dataset has no damage labels and must NOT be used as damage ground truth.
"""
from __future__ import annotations

from pathlib import Path
from typing import Any, Callable, Dict, List, Optional, Sequence

import numpy as np
import pandas as pd

LABELS = ("Good", "Damaged")
REQUIRED = ["image_path", "item_id", "split", "item_label"]
FAIL_STATUSES = ("ImageLoadFailed", "DetectionFailed", "AmbiguousTarget", "InvalidCrop", "AssessmentFailed")


class LabelDataError(ValueError):
    pass


# ----------------------------------------------------------------------------------------------- data
def load_labels(csv_path: Path, base_dir: Optional[Path] = None, check_files: bool = True) -> pd.DataFrame:
    df = pd.read_csv(csv_path, dtype=str).fillna("")
    miss = [c for c in REQUIRED if c not in df.columns]
    if miss:
        raise LabelDataError(f"labels file is missing columns: {miss}")
    df["item_label"] = df["item_label"].str.strip().str.capitalize()
    df["split"] = df["split"].str.strip().str.lower()
    if "image_label" not in df.columns or (df["image_label"] == "").all():
        df["image_label"] = df["item_label"]  # assumption, reported by the notebook: no per-photo label supplied
        df.attrs["image_label_source"] = "item_label (no per-image labels supplied)"
    else:
        df["image_label"] = df["image_label"].str.strip().str.capitalize()
        df.attrs["image_label_source"] = "image_label column"
    for c in ("item_label", "image_label"):
        bad = set(df[c]) - set(LABELS)
        if bad:
            raise LabelDataError(f"{c} contains values outside {LABELS}: {sorted(bad)}")
    if set(df["split"]) - {"dev", "test"}:
        raise LabelDataError("split must be 'dev' or 'test'")
    if (df.groupby("item_id")["item_label"].nunique() > 1).any():
        raise LabelDataError("inconsistent item labels")
    leak = df.groupby("item_id")["split"].nunique()
    if (leak > 1).any():
        raise LabelDataError(f"items appear in both dev and test: {list(leak[leak > 1].index[:5])}")
    if base_dir is not None:
        df["image_path"] = [str(Path(base_dir) / p) for p in df["image_path"]]
    if check_files:
        missing = [p for p in df["image_path"] if not Path(p).is_file()]
        if missing:
            raise LabelDataError(f"{len(missing)} image files not found, e.g. {missing[:3]}")
    if "view_order" in df.columns and (df["view_order"] != "").any():
        df["view_order"] = pd.to_numeric(df["view_order"])
    else:
        df["view_order"] = df.groupby("item_id").cumcount()
    return df.reset_index(drop=True)


# ----------------------------------------------------------------------------------------------- predictions
def predict_e1(pipe, paths: Sequence[str]) -> pd.DataFrame:
    """E1: ORIGINAL System 2 on the whole original image (no detection, no crop)."""
    rows = []
    for p in paths:
        try:
            r = pipe.assess_full_image(p)
            rows.append({"image_path": p, "status": "Assessed", "decision": _norm(r["decision"]), "p_damage": r["damaged_probability"],
                         "review": bool(r["manual_review_required"])})
        except Exception as exc:  # noqa: BLE001
            rows.append({"image_path": p, "status": "ImageLoadFailed", "decision": None, "p_damage": np.nan, "review": True, "error": str(exc)})
    return pd.DataFrame(rows)


def predict_crops(pipe, paths: Sequence[str], padding_fraction: float, cache: Dict[str, Any]) -> pd.DataFrame:
    """E2 (padding_fraction=0.0, tight box) and E3 (padded). Each photo is treated as a one-image same_item request, so the
    production target-selection / review logic is what is evaluated. System 1 results are cached across paddings."""
    rows = []
    for p in paths:
        r = pipe.analyze([p], "same_item", padding_fraction=padding_fraction, detection_cache=cache, cache_keys=[p], _research=True, damage_strategy="crop")
        im = r["images"][0]
        status = {"Good": "Assessed", "Damaged": "Assessed", "Uncertain": "Assessed"}.get(im["outcome"], im["outcome"])
        rows.append({"image_path": p, "status": status, "decision": im["outcome"] if status == "Assessed" else None,
                     "p_damage": im.get("damage_probability") if im.get("damage_probability") is not None else np.nan,
                     "review": r["manual_review_required"], "n_detections": len(im["system1"]["detections"]) if "system1" in im else 0})
    return pd.DataFrame(rows)


def _norm(d: str) -> str:
    return d if d in ("Good", "Damaged") else "Uncertain"


# ----------------------------------------------------------------------------------------------- metrics
def auroc(y_true: np.ndarray, score: np.ndarray) -> float:
    """Rank-based AUROC (positive = Damaged). NaN if only one class present."""
    y = np.asarray(y_true).astype(int)
    s = np.asarray(score, dtype=float)
    n1, n0 = int(y.sum()), int((1 - y).sum())
    if n1 == 0 or n0 == 0:
        return float("nan")
    ranks = pd.Series(s).rank(method="average").to_numpy()
    return float((ranks[y == 1].sum() - n1 * (n1 + 1) / 2) / (n1 * n0))


def summarize(pred: pd.DataFrame, label_col: str = "label", forced_threshold: float = 0.48) -> Dict[str, Any]:
    """pred columns: status, decision (Good/Damaged/Uncertain/None), p_damage, review (bool), label (Good/Damaged).

    coverage            = items with a final Good/Damaged decision / ALL items (failures count against coverage)
    uncertainty_rate    = Uncertain / assessed
    forced_*            = binary decision at the locked 0.48 classification threshold on assessed items (no abstention)
    """
    n = len(pred)
    if n == 0:
        return {"n": 0}
    st = pred["status"]
    assessed = pred[st == "Assessed"]
    decided = assessed[assessed["decision"].isin(LABELS)]
    out: Dict[str, Any] = {
        "n": n, "n_assessed": len(assessed), "n_decided": len(decided),
        "detection_failure_rate": float((st == "DetectionFailed").mean()),
        "ambiguous_target_rate": float((st == "AmbiguousTarget").mean()),
        "invalid_crop_rate": float((st == "InvalidCrop").mean()),
        "assessment_or_load_failure_rate": float(st.isin(["AssessmentFailed", "ImageLoadFailed"]).mean()),
        "uncertainty_rate": float((assessed["decision"] == "Uncertain").mean()) if len(assessed) else float("nan"),
        "manual_review_rate": float(pred["review"].astype(bool).mean()),
        "coverage": len(decided) / n,
        "decision_coverage": len(decided) / n,
        "automatic_coverage": float((~pred["review"].astype(bool) & pred["decision"].isin(LABELS)).mean()),
    }
    has_labels = label_col in pred.columns
    if has_labels and len(decided):
        yt, yp = (decided[label_col] == "Damaged").to_numpy(), (decided["decision"] == "Damaged").to_numpy()
        tp, tn = int((yt & yp).sum()), int((~yt & ~yp).sum())
        fp, fn = int((~yt & yp).sum()), int((yt & ~yp).sum())
        sens = tp / (tp + fn) if tp + fn else float("nan")
        spec = tn / (tn + fp) if tn + fp else float("nan")
        prec = tp / (tp + fp) if tp + fp else float("nan")
        out.update({"selective_accuracy": (tp + tn) / len(decided), "sensitivity_damaged": sens, "specificity_good": spec,
                    "precision_damaged": prec, "f1_damaged": (2 * prec * sens / (prec + sens)) if prec == prec and sens == sens and (prec + sens) > 0 else float("nan"),
                    "balanced_accuracy": (sens + spec) / 2, "confusion": {"TP": tp, "FP": fp, "TN": tn, "FN": fn}})
    accepted = decided[~decided["review"].astype(bool)]
    if has_labels:
        out["automatically_accepted_accuracy"] = float((accepted[label_col] == accepted["decision"]).mean()) if len(accepted) else float("nan")
    assessed = assessed[np.isfinite(assessed["p_damage"].astype(float))]
    p = assessed["p_damage"].to_numpy(dtype=float)
    if has_labels and len(assessed):
        yt_all = (assessed[label_col] == "Damaged").to_numpy()
        out["auroc_assessed"] = auroc(yt_all, p)
        fb = p >= forced_threshold
        out["forced_accuracy_at_0.48"] = float((fb == yt_all).mean())
    return out


def bootstrap_ci(pred: pd.DataFrame, metric: str, cluster_col: str = "item_id", n_boot: int = 1000, seed: int = 0, label_col: str = "label"):
    """Percentile CI of one summarize() metric, resampling whole items (photographs of one item are not independent)."""
    rng = np.random.default_rng(seed)
    groups = {k: g for k, g in pred.groupby(cluster_col)}
    keys = list(groups)
    vals = []
    for _ in range(n_boot):
        samp = pd.concat([groups[k] for k in rng.choice(keys, size=len(keys), replace=True)], ignore_index=True)
        v = summarize(samp, label_col).get(metric)
        if v is not None and v == v:
            vals.append(v)
    return (float(np.percentile(vals, 2.5)), float(np.percentile(vals, 97.5))) if vals else (float("nan"), float("nan"))


# ----------------------------------------------------------------------------------------------- padding selection (dev only)
def select_padding(dev_table: pd.DataFrame, coverage_floor: float = 0.95, tie_tol: float = 0.005) -> Dict[str, Any]:
    """Pre-specified rule, applied to DEV data only:
       1) keep paddings whose end-to-end coverage >= coverage_floor * (best coverage among the candidates);
       2) among those, take the highest balanced accuracy (on decided items);
       3) paddings within tie_tol of the best balanced accuracy are tied -> choose the SMALLEST padding.
    dev_table: one row per padding with columns padding_fraction, coverage, balanced_accuracy."""
    t = dev_table.dropna(subset=["balanced_accuracy"]).copy()
    if t.empty:
        raise LabelDataError("no padding has a defined balanced accuracy on dev data")
    t = t[t["coverage"] >= coverage_floor * dev_table["coverage"].max()]
    if t.empty:
        raise LabelDataError("No candidate meets coverage and balanced accuracy requirements")
    best = t["balanced_accuracy"].max()
    pick = t[t["balanced_accuracy"] >= best - tie_tol].sort_values("padding_fraction").iloc[0]
    return {"selected_padding_fraction": float(pick["padding_fraction"]), "rule": f"coverage >= {coverage_floor} x best; max balanced accuracy; ties within {tie_tol} -> smallest padding",
            "candidates_considered": t["padding_fraction"].tolist()}


# ----------------------------------------------------------------------------------------------- multi-view evaluation
def evaluate_multiview(pipe, df: pd.DataFrame, padding_fraction: float, cache: Dict[str, Any], ks: Sequence[int] = (1, 2, 3)) -> pd.DataFrame:
    """For every item and k = 1..3 views (first k photographs by view_order) run the production same_item pipeline."""
    rows = []
    for item_id, g in df.sort_values(["item_id", "view_order"]).groupby("item_id"):
        paths = g["image_path"].tolist()
        for k in ks:
            if len(paths) < k:
                continue
            sub = paths[:k]
            r = pipe.analyze(sub, "same_item", padding_fraction=padding_fraction, detection_cache=cache, cache_keys=sub, _research=True, damage_strategy="crop")
            rows.append({"item_id": item_id, "k_views": k, "label": g["item_label"].iloc[0], "split": g["split"].iloc[0],
                         "condition": r["condition"], "review": r["manual_review_required"],
                         "damage_evidence_score": r["damage_evidence_score"], "n_valid": r["n_valid_assessments"]})
    return pd.DataFrame(rows)


def summarize_multiview(mv: pd.DataFrame) -> pd.DataFrame:
    """Per k: condition distribution, coverage (Good/Damaged fused condition), selective accuracy, sens/spec, review rate."""
    out = []
    for k, g in mv.groupby("k_views"):
        pred = pd.DataFrame({"item_id": g["item_id"], "label": g["label"], "status": "Assessed",
                             "decision": g["condition"], "p_damage": g["damage_evidence_score"].astype(float), "review": g["review"]})
        s = summarize(pred)
        s["k_views"], s["n_items"] = k, len(g)
        s["fused_Uncertain_rate"] = float((g["condition"] == "Uncertain").mean())
        out.append(s)
    return pd.DataFrame(out)


# ----------------------------------------------------------------------------------------------- label-free diagnostics
def operational_diagnostics(pipe, paths: Sequence[str], padding_fraction: float, cache: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    """Rates that need NO damage labels (detection failure, ambiguous target, invalid crop, uncertainty, review, coverage).
    These describe pipeline behaviour on a set of photographs; they are not accuracy measurements."""
    pred = predict_crops(pipe, paths, padding_fraction, cache if cache is not None else {})
    return {"padding_fraction": padding_fraction, **summarize(pred, label_col="__none__")}


# ----------------------------------------------------------------------------------------------- full evaluation driver
DEFAULT_PADDINGS = (0.0, 0.03, 0.05, 0.10, 0.15, 0.20, 0.30)


def _with_labels(pred: pd.DataFrame, df: pd.DataFrame) -> pd.DataFrame:
    m = pred.merge(df[["image_path", "item_id", "image_label"]], on="image_path", how="left").rename(columns={"image_label": "label"})
    return m


def run_full_evaluation(pipe, df: pd.DataFrame, paddings: Sequence[float] = DEFAULT_PADDINGS, out_dir: Optional[Path] = None,
                        n_boot: int = 1000) -> Dict[str, Any]:
    """E1 / E2 / E3 + multi-view, with the padding chosen on DEV only and the TEST split touched once, after the choice.

    E1: whole original image -> System 2.   E2: tight detector box (padding 0).   E3: padded box.
    """
    cache: Dict[str, Any] = {}
    dev, test = df[df["split"] == "dev"], df[df["split"] == "test"]
    if dev.empty:
        raise LabelDataError("a dev split is required to select the crop padding")
    out: Dict[str, Any] = {}

    # ---- development data: padding grid (E2 = 0.0)
    rows = []
    for pad in paddings:
        s = summarize(_with_labels(predict_crops(pipe, dev["image_path"].tolist(), pad, cache), dev))
        rows.append({"padding_fraction": pad, **{k: v for k, v in s.items() if k != "confusion"}})
    out["dev_padding_grid"] = pd.DataFrame(rows)
    sel = select_padding(out["dev_padding_grid"])
    out["selected_padding"] = sel
    chosen = sel["selected_padding_fraction"]
    out["dev_E1"] = summarize(_with_labels(predict_e1(pipe, dev["image_path"].tolist()), dev))

    # ---- test data: evaluated ONCE with the frozen settings
    if not test.empty:
        paths = test["image_path"].tolist()
        configs = {"E1_full_image": None, "E2_tight_box": 0.0, f"E3_padded_{chosen:.2f}_selected_on_dev": chosen, "E3_padded_0.10_provisional_default": 0.10}
        tab, ci = [], {}
        for name, pad in configs.items():
            pred = _with_labels(predict_e1(pipe, paths) if pad is None else predict_crops(pipe, paths, pad, cache), test)
            s = summarize(pred)
            tab.append({"experiment": name, **{k: v for k, v in s.items() if k != "confusion"}})
            for m in ("balanced_accuracy", "coverage"):
                ci[(name, m)] = bootstrap_ci(pred, m, n_boot=n_boot)
        out["test_summary"] = pd.DataFrame(tab)
        out["test_bootstrap_ci_95"] = pd.DataFrame([{"experiment": k[0], "metric": k[1], "ci_low": v[0], "ci_high": v[1]} for k, v in ci.items()])
        out["test_multiview"] = summarize_multiview(evaluate_multiview(pipe, test, chosen, cache))
    out["dev_multiview"] = summarize_multiview(evaluate_multiview(pipe, dev, chosen, cache))
    if out_dir is not None:
        out_dir = Path(out_dir)
        out_dir.mkdir(parents=True, exist_ok=True)
        for k, v in out.items():
            if isinstance(v, pd.DataFrame):
                v.to_csv(out_dir / f"{k}.csv", index=False)
        (out_dir / "selected_padding.json").write_text(__import__("json").dumps(sel, indent=2))
    return out

# Staged single-image integration evaluation (no model changes).
def predict_integrated(pipe, paths, padding_fraction, cache):
    rows = []
    for i, p in enumerate(paths):
        r = pipe.analyze([p], "same_item", padding_fraction=padding_fraction,
                         detection_cache=cache, cache_keys=[p], _research=True, damage_strategy="crop")
        im = r["images"][0]
        outcome = im["outcome"]
        f = r.get("furniture") or {}
        reasons = [x["code"] for x in r["review_reasons"]]
        rows.append(dict(image_path=p, status="Assessed" if outcome in ("Good","Damaged","Uncertain") else outcome,
                         decision=outcome if outcome in ("Good","Damaged","Uncertain") else None,
                         p_damage=im.get("damage_probability"), review=r["manual_review_required"],
                         damage_input=im.get("damage_input"), fallback_reason=im.get("fallback_reason"),
                         n_detections=len(im.get("system1", {}).get("detections", [])),
                         category_confidence=f.get("category_confidence"),
                         predicted_category=f.get("category"),
                         review_codes="|".join(sorted(set(reasons)))))
        if (i+1) % 100 == 0 or i+1 == len(paths):
            print(f"Padding {padding_fraction:.2f}: {i+1}/{len(paths)}")
    return pd.DataFrame(rows)

def crop_only(pred):
    p = pred.copy()
    fallback = p["damage_input"].eq("full_image_fallback")
    p.loc[fallback, "status"] = p.loc[fallback, "fallback_reason"]
    p.loc[fallback, "decision"] = None
    p.loc[fallback, "p_damage"] = np.nan
    p.loc[fallback, "review"] = True
    return p

def predict_crops(pipe, paths, padding_fraction, cache):
    return crop_only(predict_integrated(pipe, paths, padding_fraction, cache))

def integration_summary(p):
    s = summarize(p)
    if "fallback_reason" in p:
        for reason, key in [("DetectionFailed","detection_failure_rate"),
                            ("AmbiguousTarget","ambiguous_target_rate"),
                            ("InvalidCrop","invalid_crop_rate")]:
            s[key] = float(p["fallback_reason"].eq(reason).mean())
        s["no_detection_rate"] = float(p["n_detections"].eq(0).mean())
        s["fallback_rate"] = float(p["damage_input"].eq("full_image_fallback").mean())
    accepted_good = p["decision"].eq("Good") & ~p["review"].astype(bool)
    damaged = p["label"].eq("Damaged")
    s["n_auto_good"] = int(accepted_good.sum())
    s["n_damaged_auto_good"] = int((accepted_good & damaged).sum())
    s["damaged_auto_good_rate"] = float((accepted_good & damaged).sum()/damaged.sum()) if damaged.any() else np.nan
    s["auto_good_error_rate"] = float((accepted_good & damaged).sum()/accepted_good.sum()) if accepted_good.any() else np.nan
    return s

def apply_review_policy(p, policy="mandatory"):
    p = p.copy()
    if policy == "mandatory":
        return p
    if policy not in ("good_no_detection_090", "good_no_detection_095"):
        raise ValueError("Unknown review policy")
    threshold = .90 if policy.endswith("090") else .95
    eligible = (p["damage_input"].eq("full_image_fallback") &
                p["fallback_reason"].eq("DetectionFailed") &
                p["n_detections"].eq(0) & p["decision"].eq("Good") &
                p["category_confidence"].ge(threshold) &
                p["review_codes"].eq("DETECTION_FAILED"))
    p.loc[eligible, "review"] = False
    return p

def _save_roc(predictions, out_dir, name, common=False):
    import matplotlib.pyplot as plt
    from sklearn.metrics import roc_curve, roc_auc_score
    valid = {k: v.loc[v["status"].eq("Assessed") & np.isfinite(pd.to_numeric(v["p_damage"], errors="coerce"))].copy()
             for k,v in predictions.items()}
    if common:
        shared = set.intersection(*(set(v["image_path"]) for v in valid.values()))
        valid = {k:v[v["image_path"].isin(shared)] for k,v in valid.items()}
    fig, ax = plt.subplots(figsize=(7,6))
    for k,v in valid.items():
        y = v["label"].eq("Damaged").astype(int)
        if y.nunique() != 2:
            continue
        fpr,tpr,_ = roc_curve(y,v["p_damage"].astype(float))
        ax.plot(fpr,tpr,label=f"{k} (AUC={roc_auc_score(y,v['p_damage']):.3f}, n={len(v)})")
    ax.plot([0,1],[0,1],"--",color="gray",label="Random")
    ax.set(xlabel="False positive rate",ylabel="True positive rate",title=name.replace("_"," "))
    ax.legend(fontsize=8,loc="lower right")
    fig.tight_layout()
    fig.savefig(out_dir / (name+".png"),dpi=300)
    plt.close(fig)

def run_development(pipe, df, paddings=DEFAULT_PADDINGS, out_dir=None):
    dev = df[df["split"].eq("dev")]
    if dev.empty:
        raise LabelDataError("Development data required")
    out_dir = Path(out_dir or "evaluation/results") / "dev"
    out_dir.mkdir(parents=True,exist_ok=True)
    cache = {}
    e1 = _with_labels(predict_e1(pipe,dev["image_path"].tolist()),dev)
    e1.to_csv(out_dir/"E1.csv",index=False)
    crops, integrated, rows = {}, {}, []
    for pad in paddings:
        p = _with_labels(predict_integrated(pipe,dev["image_path"].tolist(),pad,cache),dev)
        c = crop_only(p)
        integrated[pad], crops[pad] = p,c
        p.to_csv(out_dir/f"integrated_{pad:.2f}.csv",index=False)
        c.to_csv(out_dir/f"crop_{pad:.2f}.csv",index=False)
        rows.append(dict(padding_fraction=pad,**summarize(c)))
    grid = pd.DataFrame(rows)
    selected = select_padding(grid)
    chosen = selected["selected_padding_fraction"]
    p = integrated[chosen]
    policies = pd.DataFrame([dict(policy=k,**integration_summary(apply_review_policy(p,k)))
        for k in ("mandatory","good_no_detection_090","good_no_detection_095")])
    fallback = p[p["damage_input"].eq("full_image_fallback")]
    grid.to_csv(out_dir/"padding_grid.csv",index=False)
    policies.to_csv(out_dir/"review_policies.csv",index=False)
    _save_roc({"E1":e1,**{f"Crop {k:.0%}":v for k,v in crops.items()}},out_dir,"dev_ROC_available")
    _save_roc({"E1":e1,**{f"Crop {k:.0%}":v for k,v in crops.items()}},out_dir,"dev_ROC_common",True)
    return dict(selected_padding=selected,dev_padding_grid=grid,dev_E1=summarize(e1),
                fallback_summary=integration_summary(fallback) if len(fallback) else {"n":0},
                review_policies=policies,dev_integrated=integration_summary(p))

def run_final_test(pipe, df, selected_padding, policy, out_dir=None, n_boot=1000):
    test = df[df["split"].eq("test")]
    if test.empty:
        raise LabelDataError("Test data required")
    out_dir = Path(out_dir or "evaluation/results") / "test"
    out_dir.mkdir(parents=True,exist_ok=True)
    import json
    lock = out_dir/"locked_configuration.json"
    if lock.exists():
        raise RuntimeError("Test configuration already locked; inspect existing results before any rerun")
    if policy not in ("mandatory","good_no_detection_090","good_no_detection_095"):
        raise ValueError("Unknown policy")
    lock.write_text(json.dumps(dict(padding=selected_padding,policy=policy),indent=2))
    paths = test["image_path"].tolist()
    cache = {}
    preds = {"E1":_with_labels(predict_e1(pipe,paths),test)}
    integrated = {}
    for pad in dict.fromkeys([0.,float(selected_padding),.10]):
        integrated[pad] = _with_labels(predict_integrated(pipe,paths,pad,cache),test)
    preds.update({"E2":crop_only(integrated[0.]),"E3_selected":crop_only(integrated[selected_padding]),
                  "E3_default":crop_only(integrated[.10]),
                  "Integrated":apply_review_policy(integrated[selected_padding],policy)})
    rows, cis = [], []
    for name,p in preds.items():
        p.to_csv(out_dir/f"{name}.csv",index=False)
        s = integration_summary(p) if name=="Integrated" else summarize(p)
        rows.append(dict(experiment=name,**s))
        for metric in ("balanced_accuracy","coverage","auroc_assessed"):
            lo,hi = bootstrap_ci(p,metric,n_boot=n_boot)
            cis.append(dict(experiment=name,metric=metric,ci_low=lo,ci_high=hi))
    summary, ci = pd.DataFrame(rows),pd.DataFrame(cis)
    summary.to_csv(out_dir/"test_summary.csv",index=False)
    ci.to_csv(out_dir/"test_bootstrap_ci_95.csv",index=False)
    _save_roc(preds,out_dir,"test_ROC_available")
    _save_roc(preds,out_dir,"test_ROC_common",True)
    _save_roc({"M4 full image":preds["E1"]},out_dir,"M4_original_ROC")
    _save_roc({"Integrated":preds["Integrated"]},out_dir,"Integrated_ROC")
    return dict(test_summary=summary,test_bootstrap_ci_95=ci)


def predict_full_integration(pipe, paths, policy="mandatory", cache=None):
    """Evaluate the actual same-item full-image pipeline using one research view."""
    cache = {} if cache is None else cache
    rows = []
    for i, p in enumerate(paths):
        r = pipe.analyze([p], "same_item", detection_cache=cache, cache_keys=[p],
                         _research=True, damage_strategy="full_image", review_policy=policy)
        im = r["images"][0]
        outcome = im["outcome"]
        rows.append(dict(image_path=p, status="Assessed" if outcome in ("Good","Damaged","Uncertain") else outcome,
                         decision=outcome if outcome in ("Good","Damaged","Uncertain") else None,
                         p_damage=im.get("damage_probability"), review=r["manual_review_required"],
                         n_detections=len(im.get("system1", {}).get("detections", [])),
                         category_confidence=r["furniture"].get("category_confidence"),
                         predicted_category=r["furniture"].get("category"),
                         review_codes="|".join(sorted({x["code"] for x in r["review_reasons"]}))))
        if (i+1)%100 == 0 or i+1 == len(paths):
            print(f"{policy}: {i+1}/{len(paths)}")
    return pd.DataFrame(rows)


def run_full_image_development(pipe, df, out_dir):
    dev = df[df["split"].eq("dev")]
    if dev.empty:
        raise LabelDataError("Development data required")
    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    rows, cache = [], {}
    for policy in ("mandatory", "good_no_detection_090", "good_no_detection_095"):
        p = _with_labels(predict_full_integration(pipe, dev["image_path"].tolist(), policy, cache), dev)
        p.to_csv(out_dir / f"{policy}.csv", index=False)
        rows.append(dict(policy=policy, **integration_summary(p)))
    table = pd.DataFrame(rows)
    table.to_csv(out_dir / "review_policies.csv", index=False)
    return table


def run_full_image_test(pipe, df, policy, out_dir, n_boot=1000):
    import json
    if policy not in ("mandatory", "good_no_detection_090", "good_no_detection_095"):
        raise ValueError("Unknown review policy")
    test = df[df["split"].eq("test")]
    if test.empty:
        raise LabelDataError("Test data required")
    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    with (out_dir / "locked_configuration.json").open("x") as f:
        json.dump(dict(damage_strategy="full_image", policy=policy), f, indent=2)
    paths = test["image_path"].tolist()
    e1 = _with_labels(predict_e1(pipe, paths), test)
    integrated = _with_labels(predict_full_integration(pipe, paths, policy), test)
    rows, cis = [], []
    for name, p in (("E1", e1), ("Integrated", integrated)):
        p.to_csv(out_dir / f"{name}.csv", index=False)
        rows.append(dict(experiment=name, **(summarize(p) if name=="E1" else integration_summary(p))))
        for metric in ("balanced_accuracy", "coverage", "auroc_assessed"):
            lo, hi = bootstrap_ci(p, metric, n_boot=n_boot)
            cis.append(dict(experiment=name, metric=metric, ci_low=lo, ci_high=hi))
    summary, ci = pd.DataFrame(rows), pd.DataFrame(cis)
    summary.to_csv(out_dir/"test_summary.csv", index=False)
    ci.to_csv(out_dir/"test_bootstrap_ci_95.csv", index=False)
    _save_roc({"M4 full image": e1}, out_dir, "M4_full_image_ROC")
    _save_roc({"Integrated full image": integrated}, out_dir, "Integrated_full_image_ROC")
    return dict(test_summary=summary, test_bootstrap_ci_95=ci)
