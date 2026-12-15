"""Python reference for the ASSESS/HEARTBEAT frame (docs/interface-spec.md v0.2)."""


import numpy as np


def crc8(data: bytes) -> int:
    crc = 0
    for b in data:
        crc ^= b
        for _ in range(8):
            crc = ((crc << 1) ^ 0x07) & 0xFF if crc & 0x80 else (crc << 1) & 0xFF
    return crc


def _frame(vt, seq, subsys_sev, cls, risk, horizon) -> bytes:
    body = bytes([vt, seq, subsys_sev, cls, risk, horizon])
    return bytes([0xA5]) + body + bytes([crc8(body)])


def assess_frame(seq, sev, cls, risk, horizon) -> bytes:
    """sev = the whole SUBSYS:SEVERITY byte."""
    return _frame(0x11, seq, sev, cls, risk, horizon)


def heartbeat_frame(seq) -> bytes:
    return _frame(0x12, seq, 0, 0, 0, 0)


def score_to_proba(p, thr):
    """Rescale the model score so the operating threshold maps to 0.5 (float32, same operation order as C)."""
    f = np.float32
    p, thr = f(p), f(thr)
    if p < thr:
        return f(f(0.5) * p / thr)
    return f(f(0.5) + f(0.5) * (p - thr) / (f(1) - thr))


def assess_from_proba(p):
    f = np.float32
    p = min(max(f(p), f(0)), f(1))
    risk = int(f(p * f(255) + f(0.5)))
    sev = 8 + min(3, int(f((p - f(0.5)) * f(8)))) if p >= f(0.5) else 0
    return sev, risk


def status_frame(seq_echo, state, rails, flags, err_count) -> bytes:
    body = bytes([0x18, seq_echo, state, rails, flags, err_count])
    return bytes([0x5A]) + body + bytes([crc8(body)])
