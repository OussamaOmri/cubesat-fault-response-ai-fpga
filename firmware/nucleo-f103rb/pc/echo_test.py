"""Step 2 check: the board prints a banner, then echoes every byte back. Usage: python pc/echo_test.py [COM16] [baud]"""
import sys, time
import serial

port = sys.argv[1] if len(sys.argv) > 1 else "COM16"
baud = int(sys.argv[2]) if len(sys.argv) > 2 else 115200
with serial.Serial(port, baud, timeout=1.0) as s:
    s.reset_input_buffer()
    s.dtr = False; time.sleep(0.05)
    # press nothing: ask the board to restart by reading what it already printed after a reset is not possible, so we only echo-test
    data = bytes(range(256)) * 4
    sent = bytearray()
    got = bytearray()
    for i in range(0, len(data), 64):          # small blocks: the board has no receive buffer, bytes must not pile up
        chunk = data[i:i + 64]
        for b in chunk:
            s.write(bytes([b])); sent.append(b)
            r = s.read(1)
            if r: got += r
    ok = bytes(got) == bytes(sent)
    print(f"sent {len(sent)} bytes, received {len(got)} bytes, identical: {ok}")
    sys.exit(0 if ok else 1)
