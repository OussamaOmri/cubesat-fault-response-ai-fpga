import numpy as np
import pandas as pd
from eval import metrics, threshold_at_far, per_channel


def test_perfect():
    y = np.array([0, 0, 1, 1]); s = np.array([.1, .2, .8, .9])
    m = metrics(y, s, 0.5)
    assert m["recall"] == 1 and m["far"] == 0 and m["auc_pr"] == 1


def test_threshold_far_bound():
    rng = np.random.default_rng(0)
    y = rng.integers(0, 2, 500); s = rng.random(500) + 0.3 * y
    for far in (0.01, 0.05, 0.2):
        t = threshold_at_far(y, s, far)
        assert metrics(y, s, t)["far"] <= far


def test_threshold_with_ties():
    y = np.array([0] * 10 + [1] * 3); s = np.array([0.5] * 10 + [0.9] * 3)
    assert metrics(y, s, threshold_at_far(y, s, 0.05))["far"] <= 0.05


def test_one_class_channel():
    ds = pd.DataFrame(dict(channel=["a"] * 3 + ["b"] * 2, anomaly=[0, 0, 0, 1, 0]))
    out = per_channel(ds, [.1, .2, .3, .9, .1], 0.5)
    assert len(out) == 2 and np.isnan(out.loc[out.channel == "a", "recall"]).all()
