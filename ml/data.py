"""Load OPSSAT-AD (CC BY 4.0, Ruszczak et al.) from data/raw/opssat-ad."""
from pathlib import Path
import pandas as pd

RAW = Path(__file__).resolve().parent.parent / "data" / "raw" / "opssat-ad"


def load_segments() -> pd.DataFrame:
    return pd.read_csv(RAW / "segments.csv", parse_dates=["timestamp"])


def load_dataset() -> pd.DataFrame:
    return pd.read_csv(RAW / "dataset.csv")


def split(ds: pd.DataFrame):
    """Official split: train flag 1 = train, 0 = test."""
    return ds[ds["train"] == 1].reset_index(drop=True), ds[ds["train"] == 0].reset_index(drop=True)
