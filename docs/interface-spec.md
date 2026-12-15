# Interface spec v0.1 (DRAFT)
Status 2026-12-15: the principle "brain suggests, muscle decides" is a fixed design rule. Frame layouts, timeouts and arbiter rule are still draft.

Brain board (STM32 Nucleo-F446RE) <-> FPGA muscle (VHDL, simulated in GHDL, later Nexys3). Personal re-implementation of a CubeSat on-board anomaly response; no code or data from other projects.

## Principle
The brain suggests, the muscle decides. The brain sends an assessment (class, severity, risk). It never sends "cut rail X". The FPGA maps the assessment to an action with its own table and its own reflex guard, so a faulty or hacked brain cannot switch power arbitrarily.

## Link
UART 3.3 V, 8N1, 921600 baud target (115200 for bring-up). One frame = 8 bytes = 87 us at 921600. All frames are fixed length, one byte per field, CRC-8 (poly 0x07, init 0x00) over bytes 1..6.

## Frames

### 1. ASSESS (brain -> FPGA), SOF 0xA5
| Byte | Field | Notes |
|---|---|---|
| 0 | SOF | 0xA5 |
| 1 | VER:TYPE | high nibble version (1), low nibble type: 0x1 ASSESS, 0x2 HEARTBEAT |
| 2 | SEQ | wraps 0..255 |
| 3 | SUBSYS:SEVERITY | high nibble subsystem id (0 power, 1 thermal, 2 OBC, 3..15 reserved), low nibble severity 0 ok .. 15 critical |
| 4 | CLASS | fault class id (table below) |
| 5 | RISK | 0..255, model probability scaled |
| 6 | HORIZON | warning time bucket: 0 now, 1 under 1 min, 2 under 5 min, 3 under 15 min, 255 unknown |
| 7 | CRC8 | over bytes 1..6 |
HEARTBEAT uses the same layout with bytes 3..6 = 0.

### 2. TELEM (source -> FPGA), SOF 0xC3
SOF, CH (channel id), SEQ, VALUE_HI, VALUE_LO (int16 fixed point, scale per channel), FLAGS (bit0 sample valid, bit1 gap before), RESERVED=0, CRC8. In flight this comes from the OBC sensors through an ADC; in simulation a PC replays real telemetry. The reflex guard reads only TELEM.

### 3. STATUS (FPGA -> brain), SOF 0x5A
SOF, VER:TYPE (type 0x8), SEQ_ECHO (last accepted ASSESS seq), STATE, RAIL_MASK, FLAGS (bit0 guard tripped, bit1 brain-silent, bit2 crc error seen), ERR_COUNT (CRC errors, saturating), CRC8. Sent every 100 ms and on every state change. It doubles as the muscle's heartbeat to the brain.

## Fault classes (placeholder, to be set from the data analysis)
0 none, 1 level out of range, 2 fast change, 3 stuck sensor, 4 drift, 5 multi-channel event, 255 unknown. Final classes depend on what ESA-ADB and OPSSAT-AD labels allow.

## FPGA states and actions
States: NORMAL, WATCH, ISOLATE, BACKUP, SAFE.
Rails (RAIL_MASK bits): 0 payload, 1 comms, 2 auxiliary, 3 backup enabled.
Actions the FSM can take: none, raise watch, isolate one non-essential rail, switch to backup, enter SAFE (only essential rails on).
Arbiter rule v0: guard trip -> act immediately at the guard's severity. Model assessment with severity >= 8 and risk >= threshold -> act at the model's severity. Both agree -> raise severity by one step. Model asks for an action the guard contradicts -> guard wins.

## Heartbeat and safe state
Any valid ASSESS or HEARTBEAT counts as brain alive. No valid frame for 500 ms -> brain-silent flag, FSM enters SAFE. First valid frame afterwards -> leave SAFE only after 3 consecutive good frames, so a flapping link does not toggle the rails.

## Frame errors
SOF hunt: the receiver discards bytes until 0xA5/0xC3. Bad CRC -> drop frame, increment ERR_COUNT, resync at the next SOF. Same SEQ as the previous frame -> ignore (duplicate). SEQ jump -> accept, set a gap counter.

## Timing targets (to be measured, not promised)
At 100 MHz FPGA clock: frame received to rail action in under 20 clock cycles; end to end including the 87 us frame time under 150 us.

## Open questions
1. Is a 500 ms brain timeout right for the telemetry rate we replay (1 s or 5 s sampling)? Probably it must scale with the sampling period.
2. Guard limits: percentile limits from healthy data, per channel, loaded as FPGA constants for now.
3. Subsystem ids depend on which ESA-ADB subsystem we use (anonymised, so labels like "power" may not be known).
