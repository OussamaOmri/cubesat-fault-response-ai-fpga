import numpy as np
import pandas as pd
from sklearn.metrics import average_precision_score, roc_auc_score, matthews_corrcoef


def _div(a, b):
    return float(a / b) if b else float("nan")


def metrics(y_true, y_score, threshold):
    y = np.asarray(y_true).astype(int)
    s = np.asarray(y_score, dtype=float)
    p = s >= threshold
    tp = int((p & (y == 1)).sum()); fp = int((p & (y == 0)).sum())
    fn = int((~p & (y == 1)).sum()); tn = int((~p & (y == 0)).sum())
    rec, prec = _div(tp, tp + fn), _div(tp, tp + fp)
    two = len(set(y.tolist())) == 2
    return dict(recall=rec, precision=prec, f1=_div(2 * tp, 2 * tp + fp + fn),
                mcc=float(matthews_corrcoef(y, p)) if two else float("nan"),
                far=_div(fp, fp + tn),
                auc_pr=float(average_precision_score(y, s)) if y.sum() else float("nan"),
                auc_roc=float(roc_auc_score(y, s)) if two else float("nan"),
                tp=tp, fp=fp, fn=fn, tn=tn)


def threshold_at_far(y_true, y_score, far):
    """Smallest threshold t (predict score >= t) whose false-alarm rate on these labels is <= far."""
    y = np.asarray(y_true).astype(int); s = np.asarray(y_score, dtype=float)
    neg = np.sort(s[y == 0])[::-1]
    k = int(np.floor(far * len(neg)))          # negatives allowed above threshold
    if k >= len(neg):
        return float(neg[-1])
    # threshold just above the (k+1)-th highest negative
    return float(np.nextafter(neg[k], np.inf))


def per_channel(ds, y_score, threshold):
    rows = []
    d = ds.reset_index(drop=True).assign(score=np.asarray(y_score, dtype=float))
    for ch, g in d.groupby("channel"):
        m = metrics(g.anomaly, g.score, threshold)
        rows.append(dict(channel=ch, n=len(g), n_anom=int(g.anomaly.sum()),
                         recall=m["recall"], far=m["far"]))
    return pd.DataFrame(rows)
