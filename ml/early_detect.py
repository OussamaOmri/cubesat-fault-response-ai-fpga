"""How early is a segment flagged? Truncate each test segment to its first k samples and rescore.
This measures early flagging of whole-segment anomalies. It is not forecasting."""
import numpy as np
import pandas as pd
from features import segment_features
from train_trees import clean
from eval import metrics


def curve(model, subset, threshold, test, segs, ks=(8, 12, 16, 24, 32, 48, 64)):
    groups = {sid: g for sid, g in segs.groupby("segment", sort=False)}
    rows = []
    for k in ks:
        X = []
        for sid in test.segment:
            g = groups[sid].iloc[:k]
            f = segment_features(g.value.values, g.timestamp.values, int(g.sampling.iloc[0]))
            X.append([f[c] for c in subset])
        m = metrics(test.anomaly.values, model.predict_proba(clean(X))[:, 1], threshold)
        rows.append(dict(k=k, recall=m["recall"], far=m["far"]))
    return pd.DataFrame(rows)
