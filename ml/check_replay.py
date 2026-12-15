"""Slots with sev >= 8 must reach BACKUP (3); all other slots stay NORMAL (0). Also reports CRC errors seen."""
import sys
from pathlib import Path
import pandas as pd

SIM = Path(__file__).parent.parent / "sim"


def main():
    exp = pd.read_csv(SIM / "replay_expect.csv")
    res = pd.read_csv(SIM / "replay_result.csv")
    if len(res) != len(exp):
        print(f"FAIL: {len(res)} result rows, {len(exp)} expected"); return 1
    d = exp.merge(res, on="slot")
    d["acted"] = d.max_level >= 3
    want = d.sev >= 8
    wrong = d[(want & (d.max_level != 3)) | (~want & (d.max_level != 0))]
    print(f"slots {len(d)}, alarm slots {int(want.sum())}, acted {int(d.acted.sum())}, wrong {len(wrong)}, "
          f"CRC errors seen by muscle {int(res.err_count.max())}")
    if len(wrong):
        print(wrong.head(10).to_string(index=False))
    print("REPLAY", "FAIL" if len(wrong) else "PASS")
    return 1 if len(wrong) else 0


if __name__ == "__main__":
    sys.exit(main())
