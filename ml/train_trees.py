"""Gradient-boosted trees on the 18 segment features. Tuning = 5-fold CV inside train only."""
import json, itertools, joblib
from pathlib import Path
import numpy as np
from sklearn.ensemble import GradientBoostingClassifier, AdaBoostClassifier
from sklearn.model_selection import StratifiedKFold, cross_val_predict
from sklearn.metrics import average_precision_score
from data import load_dataset, split
from features import FEATURES
from eval import metrics, threshold_at_far, per_channel

OUT = Path(__file__).resolve().parent / "out"
SHORTCUT = ["len", "duration", "len_weighted", "gaps_squared"]
PEAKS = ["n_peaks", "smooth10_n_peaks", "smooth20_n_peaks", "diff_peaks", "diff2_peaks"]
VARIANTS = {
    "a_all18": FEATURES,
    "b_no_shortcut": [f for f in FEATURES if f not in SHORTCUT],
    "c_no_peaks": [f for f in FEATURES if f not in PEAKS],
    "d_no_shortcut_no_peaks": [f for f in FEATURES if f not in SHORTCUT + PEAKS],
}
FAR = 0.05


def clean(x):
    return np.nan_to_num(np.asarray(x, dtype=np.float64), nan=0.0, posinf=0.0, neginf=0.0)


def _gbt(depth, n, seed):
    return GradientBoostingClassifier(max_depth=depth, n_estimators=n, learning_rate=0.1, random_state=seed)


def fit(X, y, seed=0):
    """Pick depth in {2,3} and trees in {50,100} by 5-fold CV AUC-PR, refit on all of X."""
    cv = StratifiedKFold(5, shuffle=True, random_state=seed)
    best = max(itertools.product((2, 3), (50, 100)), key=lambda p: average_precision_score(
        y, cross_val_predict(_gbt(*p, seed), X, y, cv=cv, method="predict_proba")[:, 1]))
    model = _gbt(*best, seed).fit(X, y)
    model.cv_params_ = best
    return model


def run(feature_subset, seed=0):
    train, test = split(load_dataset())
    Xtr, Xte = clean(train[feature_subset]), clean(test[feature_subset])
    ytr, yte = train.anomaly.values, test.anomaly.values
    model = fit(Xtr, ytr, seed)
    cv = StratifiedKFold(5, shuffle=True, random_state=seed)
    oof = cross_val_predict(_gbt(*model.cv_params_, seed), Xtr, ytr, cv=cv, method="predict_proba")[:, 1]
    thr = threshold_at_far(ytr, oof, FAR)           # from train CV only
    s = model.predict_proba(Xte)[:, 1]              # test read once
    return dict(features=feature_subset, params=dict(depth=model.cv_params_[0], trees=model.cv_params_[1]),
                threshold=thr, train_cv=metrics(ytr, oof, thr), test=metrics(yte, s, thr),
                per_channel=per_channel(test, s, thr).to_dict("records")), model, s


def baselines():
    train, test = split(load_dataset())
    ytr, yte = train.anomaly.values, test.anomaly.values
    out = {}
    thr = threshold_at_far(ytr, train["var"].values, FAR)
    out["single_var_cut"] = metrics(yte, test["var"].values, thr)
    X = clean(train[FEATURES]); ada = AdaBoostClassifier(random_state=0).fit(X, ytr)
    oof = cross_val_predict(AdaBoostClassifier(random_state=0), X, ytr,
                            cv=StratifiedKFold(5, shuffle=True, random_state=0), method="predict_proba")[:, 1]
    t = threshold_at_far(ytr, oof, FAR)
    out["adaboost_18"] = metrics(yte, ada.predict_proba(clean(test[FEATURES]))[:, 1], t)
    return out


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    res = {}
    for name, sub in VARIANTS.items():
        r, model, s = run(sub)
        res[name] = r
        joblib.dump(model, OUT / f"gbt_{name}.joblib")
        np.save(OUT / f"gbt_{name}_testscores.npy", s)
        t = r["test"]
        print(f"{name:26s} {r['params']} thr={r['threshold']:.3f} recall={t['recall']:.3f} far={t['far']:.3f} "
              f"prec={t['precision']:.3f} mcc={t['mcc']:.3f} aucpr={t['auc_pr']:.3f}")
    res["baselines"] = baselines()
    for k, v in res["baselines"].items():
        print(f"{k:26s} recall={v['recall']:.3f} far={v['far']:.3f} aucpr={v['auc_pr']:.3f}")
    json.dump(res, open(OUT / "trees.json", "w"), indent=1, default=float)
