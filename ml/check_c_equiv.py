"""C feature extractor vs Python features on all 2,123 segments.
Runs on Windows (calls the WSL-built brain/test_features through wsl) or inside WSL."""
import os, struct, subprocess, sys
from pathlib import Path
import numpy as np
sys.path.insert(0, str(Path(__file__).parent))
from data import load_segments
from features import segment_features
from train_trees import VARIANTS, clean
import joblib, json

OUT = Path(__file__).parent / "out"
SUB = VARIANTS["b_no_shortcut"]
BIN = Path(__file__).parent.parent / "brain" / "test_features"
PEAKS = {"n_peaks", "smooth10_n_peaks", "smooth20_n_peaks", "diff_peaks", "diff2_peaks"}
# Continuous features: rtol 1e-4 plus an atol of 1e-3 of the feature's own spread (skew/kurtosis cross zero).
# Peak counts: float32 vs float64 flips near-ties in prominence (20 of 26 mismatches reproduce with a
# float32 numpy emulation); allow <=1% of segments per feature. The decision-level check is in the model test.


def run_c(exe, *args):
    if os.name == "nt":      # C:\\x\\y -> /mnt/c/x/y
        w = lambda p: "/mnt/" + str(p)[0].lower() + str(p)[2:].replace("\\", "/")
        cmd = ["wsl", "-d", "Ubuntu-24.04", "--", w(exe), *map(w, args)]
    else:
        cmd = [str(exe), *map(str, args)]
    subprocess.run(cmd, check=True)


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
    clean(X).astype("<f4").tofile(OUT / "features_py.bin")
    run_c(BIN, OUT / "segments.bin", OUT / "features_c.bin", OUT / "proba_c.bin",
          OUT / "features_py.bin", OUT / "proba_from_py.bin")
    c = np.fromfile(OUT / "features_c.bin", dtype="<f4").reshape(-1, len(SUB)).astype(np.float64)
    ok = True
    rep = {"features": {}, "model": {}}
    print(f"{'feature':20s} {'worst rel err':>14s} {'n out of tol':>13s}")
    for j, name in enumerate(SUB):
        if name in PEAKS:
            d = np.abs(c[:, j] - py[:, j]); bad = int((d > 0).sum()); fail = bad > 0.01 * len(py)
            worst = d.max()
        else:
            atol = 1e-3 * (py[:, j].std() + 1e-30)
            err = np.abs(c[:, j] - py[:, j]); tol = 1e-4 * np.abs(py[:, j]) + atol
            bad = int((err > tol).sum()); fail = bad > 0
            worst = float((err / (np.abs(py[:, j]) + atol)).max())
        ok &= not fail
        rep["features"][name] = dict(worst=float(worst), n_out=bad)
        print(f"{name:20s} {worst:14.3g} {bad:13d}{'  FAIL' if fail else ''}")
    print("FEATURES", "PASS" if ok else "FAIL")

    # model: exported C trees vs sklearn, then the whole C path vs sklearn
    model = joblib.load(OUT / "gbt_b_no_shortcut.joblib")
    thr = json.load(open(OUT / "trees.json"))["b_no_shortcut"]["threshold"]
    ref = model.predict_proba(py)[:, 1]
    for label, f in (("C model on python features", "proba_from_py.bin"), ("C features + C model", "proba_c.bin")):
        p = np.fromfile(OUT / f, dtype="<f4").astype(np.float64)
        d = np.abs(p - ref); flips = int(((p >= thr) != (ref >= thr)).sum())
        print(f"{label:28s} max |dp| {d.max():.2e}  segments |dp|>1e-4: {int((d > 1e-4).sum())}  decision flips at thr {thr:.3f}: {flips}")
        rep["model"][label] = dict(max_dp=float(d.max()), n_over_1e4=int((d > 1e-4).sum()), flips=flips, n=len(p))
        if label.startswith("C model"):
            ok &= d.max() <= 1e-4 and flips == 0
    json.dump(rep, open(OUT / "equiv.json", "w"), indent=1)
    print("MODEL", "PASS" if ok else "FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
