"""Early-detection model: trees trained on prefixes (first k samples), so a truncated segment is judged by a model that
expects truncated segments. Threshold per k from grouped train CV (5% false alarms). Test read once.
Extra feature n_seen = samples available so far (the device knows it)."""
import json
from pathlib import Path
import numpy as np
import pandas as pd
from sklearn.ensemble import GradientBoostingClassifier
from sklearn.model_selection import StratifiedGroupKFold
from data import load_segments, load_dataset, split
from features import segment_features
from train_trees import VARIANTS, clean
from eval import metrics, threshold_at_far

OUT = Path(__file__).parent / "out"
KS = (8, 12, 16, 24, 32, 48, 64)
SUB = VARIANTS["b_no_shortcut"]


def build(ds, groups, ks):
    X, y, g, kk = [], [], [], []
    for sid, a in zip(ds.segment, ds.anomaly):
        d = groups[sid]
        for k in ks:
            p = d.iloc[:k]
            f = segment_features(p.value.values, p.timestamp.values, int(p.sampling.iloc[0]))
            X.append([f[c] for c in SUB] + [len(p)]); y.append(a); g.append(sid); kk.append(min(k, len(d)) if k < 10**6 else len(d))
    return clean(X), np.array(y), np.array(g), np.array(kk)


def main():
    groups = {sid: g for sid, g in load_segments().groupby("segment", sort=False)}
    train, test = split(load_dataset())
    ks = KS + (10**6,)                                  # 10**6 = the full segment
    Xtr, ytr, gtr, ktr = build(train, groups, ks)
    Xte, yte, gte, kte = build(test, groups, ks)
    mk = lambda: GradientBoostingClassifier(max_depth=3, n_estimators=100, learning_rate=0.1, random_state=0)
    oof = np.zeros(len(ytr))
    for a, b in StratifiedGroupKFold(5, shuffle=True, random_state=0).split(Xtr, ytr, gtr):
        oof[b] = mk().fit(Xtr[a], ytr[a]).predict_proba(Xtr[b])[:, 1]
    model = mk().fit(Xtr, ytr)
    s = model.predict_proba(Xte)[:, 1]
    rows = []
    per_k = np.tile(np.array(ks), len(train))[: len(ytr)]
    per_k_te = np.tile(np.array(ks), len(test))[: len(yte)]
    for k in ks:
        m_tr, m_te = per_k == k, per_k_te == k
        thr = threshold_at_far(ytr[m_tr], oof[m_tr], 0.05)
        m = metrics(yte[m_te], s[m_te], thr)
        rows.append(dict(k=k, thr=thr, recall=m["recall"], far=m["far"], precision=m["precision"], auc_pr=m["auc_pr"]))
        print(rows[-1], flush=True)
    pd.DataFrame(rows).to_csv(OUT / "early_model.csv", index=False)


if __name__ == "__main__":
    main()
