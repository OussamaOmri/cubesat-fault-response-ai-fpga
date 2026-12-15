# Results (simulation, GHDL 6.0.0, VHDL-2008)

Run everything with `powershell sim/run_all.ps1`. 12 of 12 testbenches pass (about 75 s: 9 s for 11 of them, about 65 s for `defaults`). `brain_replay` is separate (`sim/run_replay.ps1`, needs the generated frames).

| testbench | what it checks |
|---|---|
| crc8 | CRC-8 check value 0xF4 for "123456789", residue 0 |
| uart_rx | back-to-back bytes, stop bit low, 3-clock glitch, +-1 clock baud error, stuck-low line |
| uart_tx | 20-byte loopback, busy = exactly 10 bit times |
| frame_parser | bad CRC, garbage before a frame, SOF byte inside the payload, truncated frame, foreign SOF |
| brain_if | field mapping, duplicate SEQ, SEQ jump and wrap, gap counter saturation, wrong version or type |
| reflex_guard | limit, rate, stuck, interleaved channels, invalid samples, unknown channel, no repeats without telemetry |
| arbiter | model threshold, same bucket max+1, different buckets guard wins, cap 15, agreement inside and outside the window |
| watchdog | silent after the timeout, cleared by alive, quiet when alive arrives in time |
| action_fsm | immediate escalation, step-down per hold, hold refresh, lower event ignored, SAFE entry and exit rules, silent/alive timing |
| status_tx | frame content, every flag bit alone, period, frame on change, follow-up frame for a change during a transmission |
| astra_muscle | six end-to-end scenarios at 921600 baud timing, shortened timeouts (below) |
| defaults | the real default timing end to end (890 ms simulated): alarm to BACKUP, 50 ms step-downs, 500 ms brain silence to SAFE, recovery with three heartbeats, STATUS every 100 ms |

## End-to-end scenarios (`tb_astra_muscle`)

| scenario | result |
|---|---|
| (a) healthy heartbeats and in-range telemetry | rails stay `0111`, state NORMAL |
| (b) model alert, severity 10, risk 200 | BACKUP, rails `1011`, STATUS frame reports it, returns to NORMAL by hold steps |
| (c) telemetry just above the limit, no model | ISOLATE, rails `0011` |
| (d) brain stops sending | SAFE, rails `0000`, STATUS shows the silent flag; one and two frames do not release it, three do |
| (e) frame with a wrong CRC | no action, STATUS shows the CRC flag and error count |
| (f) guard trip (8) and model alert (11) in the same clock | one direct NORMAL to SAFE change |

![scenarios](waveform_scenarios.png)

## Reaction time (scenario b)

Measured: **6 clock cycles = 60 ns at 100 MHz**, from the middle of the stop bit of the last frame byte (the CRC) to the rail change.
The frame itself takes 8 bytes x 10 bits x 109 clocks = 87.2 us on the wire, so from the first start bit of the frame the rails switch about 86.7 us later. The wire time dominates; the logic is not the bottleneck.

![latency](waveform_latency.png)

## Not covered
- No radiation, EMI or thermal test. Simulation only.
- No hardware yet (Nexys3 / Spartan-6 later, with Xilinx ISE).
- Timeouts in the scenarios are shortened (2 ms silent timeout, 1 ms hold). The default generics are 500 ms and 50 ms and were not simulated end to end.
- Guard limits are placeholders until the dataset analysis sets them.
