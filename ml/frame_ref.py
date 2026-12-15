"""Python reference for the ASSESS/HEARTBEAT frame (docs/interface-spec.md v0.2)."""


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


def assess_from_proba(p):
    p = min(max(float(p), 0.0), 1.0)
    risk = int(p * 255 + 0.5)
    sev = 8 + min(3, int((p - 0.5) * 8)) if p >= 0.5 else 0
    return sev, risk
