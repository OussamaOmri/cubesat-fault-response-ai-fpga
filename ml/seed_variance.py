"""Does the tree result depend on the random seed (CV folds, tie-breaking)? 5 seeds, chosen variant."""
import json
from pathlib import Path
import numpy as np
from train_trees import run, VARIANTS

OUT = Path(__file__).parent / "out"
if __name__ == "__main__":
    rows = []
    for seed in range(5):
        r, _, s = run(VARIANTS["b_no_shortcut"], seed)
        t = r["test"]; rows.append(dict(seed=seed, thr=r["threshold"], recall=t["recall"], far=t["far"], auc_pr=t["auc_pr"], params=r["params"]))
        print(rows[-1], flush=True)
    agg = {k: dict(mean=float(np.mean([x[k] for x in rows])), min=float(min(x[k] for x in rows)), max=float(max(x[k] for x in rows)))
           for k in ("thr", "recall", "far", "auc_pr")}
    json.dump(dict(runs=rows, agg=agg), open(OUT / "seeds.json", "w"), indent=1, default=float)
    print(agg)
