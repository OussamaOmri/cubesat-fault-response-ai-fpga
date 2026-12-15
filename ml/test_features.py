import numpy as np
import pytest
from data import RAW, load_segments, load_dataset
from features import FEATURES, segment_features

pytestmark = pytest.mark.skipif(not (RAW / "dataset.csv").exists(), reason="OPS-SAT-AD data not downloaded (data/raw/opssat-ad)")


def test_feature_list_matches_csv():
    assert [c for c in load_dataset().columns if c in FEATURES] == FEATURES
    assert len(FEATURES) == 18


def test_matches_dataset_csv():
    segs, ds = load_segments(), load_dataset().set_index("segment")
    bad = {}
    for sid, g in segs.groupby("segment", sort=False):
        f = segment_features(g.value.values, g.timestamp.values, int(g.sampling.iloc[0]))
        for k in FEATURES:
            if not np.isclose(f[k], ds.loc[sid, k], rtol=1e-6, atol=0, equal_nan=True):
                bad.setdefault(k, []).append((sid, f[k], ds.loc[sid, k]))
    # Documented tolerance: smooth20_n_peaks differs by 1 (once by 2) on 11 of 2123 segments where two
    # smoothed peaks tie in prominence (float rounding differs between library versions).
    soft = bad.pop("smooth20_n_peaks", [])
    assert len(soft) <= 12 and all(abs(a - b) <= 2 for _, a, b in soft), soft
    assert not bad, {k: (len(v), v[:2]) for k, v in bad.items()}


def test_edge_cases():
    ts = np.array(["2022-01-01T00:00:%02d" % i for i in range(8)], dtype="datetime64[ns]")
    f = segment_features(np.full(8, 3.0), ts, 1)
    assert np.isnan(f["skew"]) and np.isnan(f["kurtosis"])
    assert f["var"] == 0 and f["len"] == 8 and np.isfinite(f["var_div_len"])
    assert not np.isinf(f["var_div_duration"])
