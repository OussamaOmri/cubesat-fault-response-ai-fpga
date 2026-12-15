"""C feature extractor vs Python features on all 2,123 segments (run inside WSL, needs gcc output)."""
import struct, subprocess, sys
from pathlib import Path
import numpy as np
sys.path.insert(0, str(Path(__file__).parent))
from data import load_segments
from features import segment_features
from train_trees import VARIANTS, clean

OUT = Path(__file__).parent / "out"
SUB = VARIANTS["b_no_shortcut"]
BIN = Path(__file__).parent.parent / "brain" / "test_features"
PEAKS = {"n_peaks", "smooth10_n_peaks", "smooth20_n_peaks", "diff_peaks", "diff2_peaks"}
# Continuous features: rtol 1e-4 plus an atol of 1e-3 of the feature's own spread (skew/kurtosis cross zero).
# Peak counts: float32 vs float64 flips ties in prominence; allow <=1% of segments, each off by <=1.


def main():
    OUT.mkdir(exist_ok=True)
    segs = load_segments()
    ids, X, blob = [], [], bytearray()
    groups = list(segs.groupby("segment", sort=False))
    blob += struct.pack("<i", len(groups))
    for sid, g in groups:
        f = segment_features(g.value.values, g.timestamp.values, int(g.sampling.iloc[0]))
        ids.append(sid); X.append([f[c] for c in SUB])
        blob += struct.pack("<id", len(g), float(f["duration"])) + g.value.values.astype("<f8").tobytes()
    (OUT / "segments.bin").write_bytes(bytes(blob))
    py = clean(X)
    subprocess.run([str(BIN), str(OUT / "segments.bin"), str(OUT / "features_c.bin")], check=True)
    c = np.fromfile(OUT / "features_c.bin", dtype="<f4").reshape(-1, len(SUB)).astype(np.float64)
    ok = True
    print(f"{'feature':20s} {'worst rel err':>14s} {'n out of tol':>13s}")
    for j, name in enumerate(SUB):
        if name in PEAKS:
            d = np.abs(c[:, j] - py[:, j]); bad = int((d > 0).sum()); fail = bad > 0.01 * len(py) or d.max() > 1
            worst = d.max()
        else:
            atol = 1e-3 * (py[:, j].std() + 1e-30)
            err = np.abs(c[:, j] - py[:, j]); tol = 1e-4 * np.abs(py[:, j]) + atol
            bad = int((err > tol).sum()); fail = bad > 0
            worst = float((err / (np.abs(py[:, j]) + atol)).max())
        ok &= not fail
        print(f"{name:20s} {worst:14.3g} {bad:13d}{'  FAIL' if fail else ''}")
    print("FEATURES", "PASS" if ok else "FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
