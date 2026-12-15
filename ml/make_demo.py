"""Build docs/demo.html: one self-contained page that replays the 529 test segments (waveform, brain decision, frame bytes,
muscle reaction from the real GHDL run). Needs ml/out/*, sim/replay_*.csv from sim/run_replay.ps1."""
import json
from pathlib import Path
import numpy as np
import pandas as pd
from data import load_segments, load_dataset, split
from eval import metrics, threshold_at_far

ROOT = Path(__file__).parent.parent
OUT = Path(__file__).parent / "out"


def aucpr(y, s):
    return round(float(metrics(y, s, 0.5)["auc_pr"]), 3)


def matched(y, s):
    m = metrics(y, s, threshold_at_far(y, s, 0.05))
    return round(m["recall"], 3)


def main():
    segs = {sid: g for sid, g in load_segments().groupby("segment", sort=False)}
    exp = pd.read_csv(ROOT / "sim" / "replay_expect.csv")
    res = pd.read_csv(ROOT / "sim" / "replay_result.csv")
    tr = pd.read_csv(ROOT / "sim" / "replay_trace.csv")
    frames = [l.strip() for l in open(ROOT / "sim" / "replay_frames.hex") if l.strip()]
    _, test = split(load_dataset())
    trees = json.load(open(OUT / "trees.json")); thr = trees["b_no_shortcut"]["threshold"]
    items = []
    for i, r in exp.iterrows():
        g = segs[r.segment]; v = g.value.values
        idx = np.unique(np.linspace(0, len(v) - 1, min(len(v), 240)).astype(int))
        ev = tr[tr.slot == r.slot][["clk_in_slot", "level", "rails"]].values.tolist()
        items.append(dict(i=int(r.slot), seg=int(r.segment), ch=g.channel.iloc[0], n=len(v), samp=int(g.sampling.iloc[0]),
                          y=int(r.y_true), p=round(float(r.p), 4), sev=int(r.sev), frame=frames[i],
                          lvl=int(res.max_level[i]), v=[float(f"{x:.5g}") for x in v[idx]], ev=ev))
    y = test.anomaly.values
    bars = []
    for k in trees:
        if k != "baselines":
            sc = np.load(OUT / f"gbt_{k}_testscores.npy"); bars.append((k, matched(y, sc), aucpr(y, sc)))
    for kind in ("cnn_zscore", "cnn_amp"):
        sc = [np.load(OUT / f"{kind}_seed{s}_testscores.npy") for s in range(3)]
        bars.append((kind + " (mean of 3 seeds)", round(float(np.mean([matched(y, t) for t in sc])), 3),
                     round(float(np.mean([aucpr(y, t) for t in sc])), 3)))
    early = pd.read_csv(OUT / "early.csv").to_dict("records")
    em = pd.read_csv(OUT / "early_model.csv")
    for r, (_, q) in zip(early, em.iterrows()):
        r["recall_p"], r["far_p"] = float(q.recall), float(q.far)
    data = dict(items=items, thr=thr, bars=bars, early=early, perch=trees["b_no_shortcut"]["per_channel"])
    html = (Path(__file__).parent / "demo_template.html").read_text(encoding="utf-8").replace(
        "/*DATA*/null", json.dumps(data, separators=(",", ":"), default=float))
    (ROOT / "docs" / "demo.html").write_text(html, encoding="utf-8")
    print("docs/demo.html", round(len(html) / 1e6, 2), "MB")


if __name__ == "__main__":
    main()
