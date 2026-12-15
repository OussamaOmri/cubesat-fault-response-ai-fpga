"""Test segments -> C brain (features + model + frame encoder) -> sim/replay_frames.hex, sim/replay_expect.csv.
Needs ml/check_c_equiv.py to have run (ml/out/proba_c.bin). Frames from C are checked byte for byte
against the Python reference (frame_ref.py)."""
import os, subprocess, sys
from pathlib import Path
import numpy as np
import pandas as pd
sys.path.insert(0, str(Path(__file__).parent))
from data import load_segments, load_dataset
from frame_ref import assess_frame, assess_from_proba, score_to_proba
from check_c_equiv import run_c, OUT

ROOT = Path(__file__).parent.parent
SIM = ROOT / "sim"


def main():
    ids = [sid for sid, _ in load_segments().groupby("segment", sort=False)]
    proba = dict(zip(ids, np.fromfile(OUT / "proba_c.bin", dtype="<f4")))
    ds = load_dataset(); test = ds[ds.train == 0].reset_index(drop=True)
    p = np.array([proba[s] for s in test.segment], dtype="<f4")
    p.tofile(OUT / "test_proba.bin")
    run_c(ROOT / "brain" / "make_frames", OUT / "test_proba.bin", SIM / "replay_frames.hex")
    frames = [bytes.fromhex(l.strip()) for l in open(SIM / "replay_frames.hex") if l.strip()]
    thr = float(__import__("json").load(open(OUT / "trees.json"))["b_no_shortcut"]["threshold"])
    rows, mism = [], 0
    for slot, (seg, y, pp, fr) in enumerate(zip(test.segment, test.anomaly, p, frames)):
        sev, risk = assess_from_proba(score_to_proba(pp, np.float32(thr)))
        if assess_frame(slot & 0xFF, sev, 255, risk, 255) != fr:
            mism += 1
        rows.append(dict(slot=slot, segment=seg, y_true=int(y), p=float(pp), sev=sev))
    pd.DataFrame(rows).to_csv(SIM / "replay_expect.csv", index=False)
    print(f"{len(frames)} frames, {mism} differ between C and Python reference, "
          f"{sum(r['sev'] >= 8 for r in rows)} alarm slots")
    return 0 if mism == 0 and len(frames) == len(test) else 1


if __name__ == "__main__":
    sys.exit(main())
