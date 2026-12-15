"""The 18 features of the OPSSAT-AD dataset.csv, recomputed from raw segments."""
import numpy as np
from scipy import signal as sig
from scipy.stats import kurtosis, skew

FEATURES = ["duration", "len", "mean", "var", "std", "kurtosis", "skew",
            "n_peaks", "smooth10_n_peaks", "smooth20_n_peaks", "diff_peaks", "diff2_peaks",
            "diff_var", "diff2_var", "gaps_squared", "len_weighted",
            "var_div_duration", "var_div_len"]


def _peaks(a):
    prom = 0.1 * (np.max(a) - np.min(a)) if len(a) else 0.0
    return len(sig.find_peaks(a, prominence=prom)[0])


def _smooth(a, k):
    return np.convolve(a, np.ones(k) / k, mode="same")


def _secs(td_ns):
    # authors use timedelta.seconds (wraps at one day)
    return int((int(td_ns) // 1_000_000_000) % 86400)


def _var(a):
    return float(np.var(a)) if len(a) else float("nan")


def segment_features(values, timestamps, sampling):
    v = np.asarray(values, dtype=np.float64)
    t = np.asarray(timestamps).astype("datetime64[ns]").astype(np.int64)
    duration = _secs(t[-1] - t[0])
    gaps = sum(_secs(d) ** 2 for d in np.diff(t))
    n = len(v)
    with np.errstate(all="ignore"):
        var = float(np.var(v))
        f = {
            "duration": duration, "len": n, "mean": float(np.mean(v)), "var": var,
            "std": float(np.std(v)),
            "kurtosis": float(kurtosis(v)), "skew": float(skew(v)),
            "n_peaks": _peaks(v), "smooth10_n_peaks": _peaks(_smooth(v, 10)),
            "smooth20_n_peaks": _peaks(_smooth(v, 20)),
            "diff_peaks": _peaks(np.diff(v)), "diff2_peaks": _peaks(np.diff(v, n=2)),
            "diff_var": _var(np.diff(v)), "diff2_var": _var(np.diff(v, n=2)),
            "gaps_squared": gaps, "len_weighted": sampling * n,
            "var_div_duration": var / duration if duration else (float("nan") if var == 0 else float("inf")),
            "var_div_len": var / n,
        }
    return f
