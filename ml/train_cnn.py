"""Small 1D-CNN challenger on raw segment values. Same CV protocol and 5% false-alarm rule as the trees."""
import json, sys
from pathlib import Path
import numpy as np
import torch
import torch.nn as nn
from sklearn.model_selection import StratifiedKFold
sys.path.insert(0, str(Path(__file__).parent))
from data import load_segments, load_dataset, split
from eval import metrics, threshold_at_far, per_channel

L = 128
FAR = 0.05
OUT = Path(__file__).parent / "out"


class Net(nn.Module):
    def __init__(self, extra=0):
        super().__init__()
        self.c1 = nn.Conv1d(2, 16, 5, padding=2)
        self.c2 = nn.Conv1d(16, 32, 5, padding=2)
        self.fc = nn.Linear(32 + extra, 1)
        self.extra = extra

    def forward(self, x, mask, amp=None):
        h = torch.relu(self.c2(torch.relu(self.c1(torch.cat([x, mask], 1)))))
        h = h.masked_fill(mask == 0, -1e9).amax(2)          # global max over real samples only
        if self.extra:
            h = torch.cat([h, amp], 1)
        return self.fc(h).squeeze(1)


def prep(segments):
    """segments: list of 1-D arrays -> x (n,1,L) z-scored per segment, mask (n,1,L), log10 std (n,1)."""
    n = len(segments)
    x = np.zeros((n, 1, L), np.float32); m = np.zeros((n, 1, L), np.float32); a = np.zeros((n, 1), np.float32)
    for i, v in enumerate(segments):
        v = np.asarray(v, np.float64)[:L]
        sd = v.std()
        x[i, 0, :len(v)] = (v - v.mean()) / sd if sd > 0 else 0.0
        m[i, 0, :len(v)] = 1
        a[i, 0] = np.log10(sd + 1e-12)
    return torch.tensor(x), torch.tensor(m), torch.tensor(a)


def fit(train_segments, y, seed=0, amp=False, epochs=60):
    """Returns (model, amp_mean, amp_std)."""
    torch.manual_seed(seed); np.random.seed(seed)
    x, m, a = prep(train_segments)
    mu, sd = float(a.mean()), float(a.std() + 1e-6)
    a = (a - mu) / sd
    y = torch.tensor(np.asarray(y, np.float32))
    net = Net(1 if amp else 0)
    opt = torch.optim.Adam(net.parameters(), lr=3e-3)
    lossf = nn.BCEWithLogitsLoss(pos_weight=torch.tensor(float((y == 0).sum() / max((y == 1).sum(), 1))))
    n = len(y)
    for _ in range(epochs):
        perm = torch.randperm(n)
        for i in range(0, n, 64):
            b = perm[i:i + 64]
            opt.zero_grad()
            loss = lossf(net(x[b], m[b], a[b]), y[b]); loss.backward(); opt.step()
    net.mu, net.sd = mu, sd
    return net


def score(net, segments):
    x, m, a = prep(segments)
    a = (a - net.mu) / net.sd
    net.eval()
    with torch.no_grad():
        return torch.sigmoid(net(x, m, a)).numpy()


def n_params(net):
    return sum(p.numel() for p in net.parameters())


def run(amp, seed):
    segs = load_segments(); ds = load_dataset()
    vals = {sid: g.value.values for sid, g in segs.groupby("segment", sort=False)}
    train, test = split(ds)
    tr = [vals[s] for s in train.segment]; te = [vals[s] for s in test.segment]
    ytr, yte = train.anomaly.values, test.anomaly.values
    oof = np.zeros(len(tr))
    for a, b in StratifiedKFold(5, shuffle=True, random_state=seed).split(tr, ytr):
        net = fit([tr[i] for i in a], ytr[a], seed, amp)
        oof[b] = score(net, [tr[i] for i in b])
    thr = threshold_at_far(ytr, oof, FAR)
    net = fit(tr, ytr, seed, amp)
    s = score(net, te)
    return dict(amp=amp, seed=seed, params=n_params(net), threshold=thr, test=metrics(yte, s, thr),
                per_channel=per_channel(test, s, thr).to_dict("records")), s


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    res = {}
    for amp in (False, True):
        for seed in (0, 1, 2):
            r, s = run(amp, seed)
            k = f"cnn_{'amp' if amp else 'zscore'}_seed{seed}"
            res[k] = r; np.save(OUT / f"{k}_testscores.npy", s)
            t = r["test"]
            print(f"{k:22s} params={r['params']} thr={r['threshold']:.3f} recall={t['recall']:.3f} far={t['far']:.3f} "
                  f"prec={t['precision']:.3f} mcc={t['mcc']:.3f} aucpr={t['auc_pr']:.3f}", flush=True)
    json.dump(res, open(OUT / "cnn.json", "w"), indent=1, default=float)
