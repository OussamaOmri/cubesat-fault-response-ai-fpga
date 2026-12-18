"""Step 3 check: send frames to the board, compare each STATUS reply with what the Python reference says it must be.
Usage: python pc/frame_test.py [COM16] [baud]"""
import random, sys, pathlib
import serial
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[3] / "ml"))
from frame_ref import assess_frame, heartbeat_frame, status_frame

port = sys.argv[1] if len(sys.argv) > 1 else "COM16"
baud = int(sys.argv[2]) if len(sys.argv) > 2 else 115200
s = serial.Serial(port, baud, timeout=1.0)
s.reset_input_buffer()

seq, state, rails, errs = 0, 0, 0x7, 0     # what the board must report; first, it has seen nothing
fails = 0


def exchange(frame, note):
    global fails
    s.write(frame)
    got = s.read(8)
    want = status_frame(seq, state, rails, 0, errs)
    if got != want:
        fails += 1
        print(f"FAIL {note}: got {got.hex(' ')} want {want.hex(' ')}")


def good_assess(n, sev, risk):
    global seq, state, rails
    seq = n & 0xFF
    alarm = sev >= 8 and risk >= 128
    state, rails = (3, 0xB) if alarm else (0, 0x7)
    exchange(assess_frame(n, sev, 255, risk, 255), f"assess seq {n} sev {sev} risk {risk}")


def bad(frame, note):
    global errs
    errs = min(errs + 1, 255)
    exchange(frame, note)


good_assess(1, 0, 0)
good_assess(2, 9, 200)                              # alarm: BACKUP, rails 1011
good_assess(3, 9, 100)                              # severity high but risk below 128: no alarm
good_assess(4, 11, 255)
seq = 5                                             # a heartbeat updates the sequence number, not the state
exchange(heartbeat_frame(5), "heartbeat")
f = bytearray(assess_frame(6, 9, 255, 200, 255)); f[7] ^= 0x01
bad(bytes(f), "bad CRC")
f = bytearray(assess_frame(6, 9, 255, 200, 255)); f[3] ^= 0x08
bad(bytes(f), "payload changed, CRC not")

rng = random.Random(1)
for i in range(200):                                # 200 random frames, one in four corrupted
    n, sev, risk = rng.randrange(256), rng.randrange(16), rng.randrange(256)
    fr = bytearray(assess_frame(n, sev, 255, risk, 255))
    if rng.random() < 0.25:
        fr[rng.randrange(1, 8)] ^= 1 << rng.randrange(8)
        bad(bytes(fr), f"random corrupted {i}")
    else:
        good_assess(n, sev, risk)

print(f"frames checked: 207, failures: {fails}, CRC errors the board counted: {errs}")
sys.exit(1 if fails else 0)
