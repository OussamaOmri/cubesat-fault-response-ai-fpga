"""docs/model_comparison.png: trees vs 1D-CNN on the same 529 test segments."""
from pathlib import Path
import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from sklearn.metrics import precision_recall_curve, average_precision_score
from data import load_dataset, split
from eval import metrics, threshold_at_far

OUT = Path(__file__).parent / "out"
y = split(load_dataset())[1].anomaly.values
BLUE, PURPLE, GREY = "#0969da", "#8250df", "#8c959f"


def rec5(s):
    return metrics(y, s, threshold_at_far(y, s, 0.05))["recall"]


def main():
    tree = {k: np.load(OUT / f"gbt_{k}_testscores.npy") for k in ("a_all18", "b_no_shortcut", "c_no_peaks", "d_no_shortcut_no_peaks")}
    cz = [np.load(OUT / f"cnn_zscore_seed{i}_testscores.npy") for i in range(3)]
    ca = [np.load(OUT / f"cnn_amp_seed{i}_testscores.npy") for i in range(3)]
    fig, (a, b) = plt.subplots(1, 2, figsize=(12, 4.6), gridspec_kw=dict(width_ratios=[1.05, 1]))
    rows = [("Trees, 14 features (chosen)", rec5(tree["b_no_shortcut"]), 0, BLUE),
            ("Trees, 18 features", rec5(tree["a_all18"]), 0, BLUE),
            ("Trees, no peak features", rec5(tree["c_no_peaks"]), 0, BLUE),
            ("1D-CNN, z-scored input", np.mean([rec5(s) for s in cz]), np.ptp([rec5(s) for s in cz]) / 2, PURPLE),
            ("1D-CNN, + amplitude", np.mean([rec5(s) for s in ca]), np.ptp([rec5(s) for s in ca]) / 2, PURPLE)]
    yy = np.arange(len(rows))[::-1]
    a.barh(yy, [r[1] for r in rows], xerr=[r[2] for r in rows], color=[r[3] for r in rows], capsize=3)
    for yi, r in zip(yy, rows):
        a.text(r[1] + r[2] + 0.01, yi, f"{r[1]:.3f}", va="center")
    a.set_yticks(yy, [r[0] for r in rows]); a.set_xlim(0, 1.05)
    a.set_xlabel("recall (anomalies caught) at 5% false alarms, test set")
    a.set_title("Which model catches more anomalies?", loc="left", fontweight="bold")
    for k, s in tree.items():
        if k == "b_no_shortcut":
            continue
    p, r, _ = precision_recall_curve(y, tree["b_no_shortcut"]); b.plot(r, p, color=BLUE, lw=2.5, label=f"trees, 14 features (AUC-PR {average_precision_score(y, tree['b_no_shortcut']):.3f})")
    for i, s in enumerate(cz):
        p, r, _ = precision_recall_curve(y, s); b.plot(r, p, color=PURPLE, lw=1, alpha=.7, label=f"1D-CNN, 3 seeds (AUC-PR {np.mean([average_precision_score(y, t) for t in cz]):.3f} mean)" if i == 0 else None)
    b.axhline(y.mean(), color=GREY, ls=":", lw=1); b.text(0.02, y.mean() + .015, "random guessing", color=GREY, fontsize=9)
    b.set_xlabel("recall"); b.set_ylabel("precision"); b.set_ylim(0, 1.03); b.set_xlim(0, 1)
    b.legend(loc="lower left", fontsize=9); b.set_title("Precision vs recall (up and right is better)", loc="left", fontweight="bold")
    for ax in (a, b):
        ax.spines[["top", "right"]].set_visible(False)
    fig.suptitle("Gradient-boosted trees vs 1D-CNN, same data, same protocol: trees win", fontsize=13, fontweight="bold", x=0.01, ha="left")
    fig.tight_layout(rect=(0, 0, 1, .94))
    fig.savefig(Path(__file__).parent.parent / "docs" / "model_comparison.png", dpi=130)
    print("ok")


if __name__ == "__main__":
    main()
