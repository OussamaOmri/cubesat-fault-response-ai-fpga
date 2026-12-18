"""Step 4-6: stream the 529 test segments to the board, compare every answer with the PC build of the same C code.
Writes ml/out/board_segments.csv (timing per segment), ml/out/board_summary.json and sim/board_frames.hex.
Usage: python pc/segments_test.py [COM16] [baud] [all]    ('all' = every one of the 2,123 segments, not just the 529 test ones)"""
import json, struct, sys, time, pathlib
import numpy as np
import pandas as pd
import serial

ROOT = pathlib.Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "ml"))
from data import load_segments, load_dataset
from frame_ref import crc8

port = sys.argv[1] if len(sys.argv) > 1 else "COM16"
baud = int(sys.argv[2]) if len(sys.argv) > 2 else 921600
everything = len(sys.argv) > 3 and sys.argv[3] == "all"
OUT = ROOT / "ml" / "out"

ids = [sid for sid, _ in load_segments().groupby("segment", sort=False)]
raw = (OUT / "segments.bin").read_bytes()
nseg, = struct.unpack_from("<i", raw, 0); off = 4; segs = []
for _ in range(nseg):
    n, dur = struct.unpack_from("<id", raw, off); off += 12
    segs.append((np.frombuffer(raw, "<f8", n, off).astype("<f4"), np.float32(dur))); off += 8 * n
feat_c = np.fromfile(OUT / "features_c.bin", "<f4").reshape(-1, 14)
proba_c = np.fromfile(OUT / "proba_c.bin", "<f4")
ds = load_dataset()
test_ids = list(ds[ds.train == 0].segment)
pos = {sid: i for i, sid in enumerate(ids)}
order = ids if everything else test_ids
frames_hex = [l.strip() for l in open(ROOT / "sim" / "replay_frames.hex") if l.strip()]

s = serial.Serial(port, baud, timeout=8.0)
s.reset_input_buffer()
# negative test first: a packet with one flipped sample bit must be rejected, and the next good packet accepted
_v = (np.sin(np.arange(60) / 5) * 1e-5).astype("<f4")
_b = bytes([7]) + struct.pack("<H", 60) + struct.pack("<f", 60.0) + _v.tobytes()
_good = b"\xB5" + _b + bytes([crc8(_b)]); _bad = bytearray(_good); _bad[20] ^= 0x10
s.write(bytes(_bad)); _r1 = s.read(77); s.write(_good); _r2 = s.read(77)
corrupt_rejected = len(_r1) == 77 and _r1[20] == 0 and len(_r2) == 77 and _r2[20] == 1
rows, bad_feat, bad_p, bad_frame, bad_flag, max_dp = [], 0, 0, 0, 0, 0.0
board_frames, dec_diff = [], 0
t0 = time.time()
for slot, sid in enumerate(order):
    i = pos[sid]; vals, dur = segs[i]
    body = bytes([slot & 0xFF]) + struct.pack("<H", len(vals)) + struct.pack("<f", dur) + vals.tobytes()
    s.write(b"\xB5" + body + bytes([crc8(body)]))
    r = s.read(77)
    if len(r) != 77:
        print(f"slot {slot} segment {sid}: short reply ({len(r)} bytes)"); sys.exit(2)
    frame, p, cf, cm, flags = r[:8], struct.unpack_from("<f", r, 8)[0], *struct.unpack_from("<II", r, 12), r[20]
    feats = np.frombuffer(r, "<f4", 14, 21)
    if flags != 1: bad_flag += 1
    if not np.array_equal(feats.view("<u4"), feat_c[i].view("<u4")): bad_feat += 1
    dp = float(abs(p - proba_c[i])); max_dp = max(max_dp, dp)
    if dp > 1e-6: bad_p += 1
    board_frames.append(frame.hex().upper())
    if not everything and frame.hex().upper() != frames_hex[slot]: bad_frame += 1
    rows.append(dict(slot=slot, segment=sid, len=len(vals), cyc_feat=cf, cyc_model=cm, p=p))
el = time.time() - t0
df = pd.DataFrame(rows)
suffix = "_all" if everything else ""
df.to_csv(OUT / f"board_segments{suffix}.csv", index=False)
if not everything:
    (ROOT / "sim" / "board_frames.hex").write_text("\n".join(board_frames) + "\n")
mhz = 72.0
summary = dict(corrupted_packet_rejected=corrupt_rejected, segments=len(df), seconds=round(el, 1), baud=baud, flag_errors=bad_flag, features_not_bit_identical=bad_feat,
               score_differs_over_1e6=bad_p, max_abs_score_diff=float(max_dp), frames_differ_from_pc=None if everything else bad_frame,
               feat_ms_mean=float(df.cyc_feat.mean() / mhz / 1e3), feat_ms_max=float(df.cyc_feat.max() / mhz / 1e3),
               model_ms_mean=float(df.cyc_model.mean() / mhz / 1e3), model_ms_max=float(df.cyc_model.max() / mhz / 1e3),
               len_max=int(df.len.max()))
json.dump(summary, open(OUT / f"board_summary{suffix}.json", "w"), indent=1)
print(json.dumps(summary, indent=1))
sys.exit(1 if (bad_flag or bad_feat or bad_p or bad_frame or not corrupt_rejected) else 0)
