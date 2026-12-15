"""sim/replay_status.csv (payloads of STATUS frames the VHDL muscle sent and its own parser accepted)
-> sim/replay_status_frames.hex (full 8-byte frames, CRC from the Python reference) for brain/test_frame."""
from pathlib import Path
import pandas as pd
from frame_ref import crc8

SIM = Path(__file__).parent.parent / "sim"
d = pd.read_csv(SIM / "replay_status.csv", dtype=str)
lines = []
for p in d.payload:
    body = bytes.fromhex(p)
    lines.append((bytes([0x5A]) + body + bytes([crc8(body)])).hex().upper())
(SIM / "replay_status_frames.hex").write_text("\n".join(lines) + "\n")
print(len(lines), "status frames")
