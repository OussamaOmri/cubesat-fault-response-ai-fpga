import numpy as np
import pytest

torch = pytest.importorskip("torch")
from train_cnn import fit, score, prep, n_params, Net


def _toy(n=60, seed=0):
    rng = np.random.default_rng(seed)
    segs = [rng.normal(size=rng.integers(8, 200)) for _ in range(n)]
    y = np.arange(n) % 2
    for i in np.where(y == 1)[0]:
        segs[i] = segs[i] + 3 * np.sin(np.arange(len(segs[i])) / 2)
    return segs, y


def test_shape_range_and_size():
    segs, y = _toy()
    net = fit(segs, y, epochs=1)
    p = score(net, segs)
    assert p.shape == (60,) and ((p >= 0) & (p <= 1)).all()
    assert n_params(net) <= 5000


def test_training_lowers_loss():
    segs, y = _toy()
    x, m, a = prep(segs); yt = torch.tensor(y, dtype=torch.float32)
    f = torch.nn.BCEWithLogitsLoss()
    torch.manual_seed(0); untrained = Net()
    l0 = float(f(untrained(x, m, a), yt))
    net = fit(segs, y, epochs=3)
    assert float(f(net(x, m, (a - net.mu) / net.sd), yt)) < l0


def test_constant_and_short_segment():
    segs = [np.full(40, 1e-5), np.full(8, 0.0), np.array([1e-9] * 8)]
    p = score(fit(segs * 10, [0, 1, 0] * 10, epochs=1), segs)
    assert np.isfinite(p).all()
