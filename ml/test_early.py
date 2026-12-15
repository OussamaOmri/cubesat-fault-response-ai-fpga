import numpy as np
import pytest
from sklearn.ensemble import GradientBoostingClassifier
from data import RAW, load_segments, load_dataset, split
from features import segment_features
from train_trees import clean
from eval import metrics
from early_detect import curve

pytestmark = pytest.mark.skipif(not (RAW / "dataset.csv").exists(), reason="OPS-SAT-AD data not downloaded (data/raw/opssat-ad)")
SUB = ["mean", "var", "std", "kurtosis", "skew", "diff_var", "diff2_var", "n_peaks"]


def _setup():
    train, test = split(load_dataset())
    m = GradientBoostingClassifier(n_estimators=20, max_depth=2, random_state=0).fit(clean(train[SUB]), train.anomaly)
    return m, test.iloc[:120], load_segments()


def test_large_k_equals_full():
    m, test, segs = _setup()
    c = curve(m, SUB, 0.3, test, segs, ks=(10_000,))
    X = []
    for sid in test.segment:
        g = segs[segs.segment == sid]
        f = segment_features(g.value.values, g.timestamp.values, int(g.sampling.iloc[0]))
        X.append([f[x] for x in SUB])
    full = metrics(test.anomaly.values, m.predict_proba(clean(X))[:, 1], 0.3)
    assert c.recall[0] == full["recall"] and c.far[0] == full["far"]


def test_recall_bounded():
    m, test, segs = _setup()
    c = curve(m, SUB, 0.3, test, segs, ks=(8,))
    assert 0 <= c.recall[0] <= 1
