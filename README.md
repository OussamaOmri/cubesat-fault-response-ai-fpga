Personal re-implementation.

# cubesat-fault-response-ai-fpga

[![tests](https://github.com/OussamaOmri/cubesat-fault-response-ai-fpga/actions/workflows/ci.yml/badge.svg)](https://github.com/OussamaOmri/cubesat-fault-response-ai-fpga/actions/workflows/ci.yml)

A small satellite has to survive faults without waiting for a human on the ground. This project is a software-in-the-loop prototype of that on-board reflex: **a learned model that spots anomalies in telemetry (normal or anomalous; the data has no fault types), and a hard-wired FPGA circuit that decides what to switch off or on.** The model is trained and tested on real satellite telemetry (OPS-SAT-AD); the FPGA part is VHDL, simulated with GHDL.

## What "brain" and "muscle" mean here

Think of a person touching a hot pan. The eyes and the mind notice that something is wrong; the hand pulls back by reflex. Here:

| | the **brain** | the **muscle** |
|---|---|---|
| what it is | an anomaly-detection model (gradient-boosted trees), trained in Python and re-written in C so it can run on a microcontroller (runs today on a NUCLEO-F103RB board and on a PC; planned target: STM32 Nucleo-F446RE) | a circuit in an FPGA (VHDL; for now simulated) |
| what it does | reads telemetry and estimates "how likely is this an anomaly", then maps that to a severity | applies actions: cuts the payload, isolates a part, switches to the backup power rail, enters safe mode |
| strengths | flexible, can learn subtle patterns | fast (about 60 ns after the last byte's stop bit is sampled) and predictable |
| weakness | can be wrong, can hang | simple, fixed rules |

They talk over a UART with fixed 8-byte frames with a CRC. **The brain suggests, the muscle decides:** the brain never switches a power rail itself. The muscle maps the suggestion to an action by its own rules, has its own reflex checks on raw telemetry (limit, rate of change, stuck value) that can overrule the model, and drops to a safe state if the brain goes silent (a watchdog). So a wrong or frozen model cannot take the satellite down on its own.

Example from the demo ([docs/demo.html](docs/demo.html)): a telemetry segment arrives, the brain scores it 96%, sends severity 11; the muscle switches to BACKUP about 60 ns after the last byte is received, then steps back to NORMAL.

**Status:** the muscle is verified in simulation (no FPGA board yet). The brain runs on a real NUCLEO-F103RB microcontroller and gives the same answers as the PC build on all 2,123 segments (see "On a real chip").

## Model comparison: boosted trees vs a neural network

Two models were trained on the same real telemetry and judged on the same 529 held-out segments, with the same rule (alarm threshold set so that normal segments are wrongly flagged 5% of the time, chosen on training data only):

![trees vs 1D-CNN](docs/model_comparison.png)

| model | what it is | recall at 5% false alarms | AUC-PR |
|---|---|---|---|
| **Gradient-boosted trees (chosen)** | 100 small decision trees, 14 summary features, 13 KB | **0.894** | **0.953** |
| 1D-CNN (z-scored input) | small neural net on the raw samples, 2,801 weights, 3 seeds | 0.779 | 0.910 |
| 1D-CNN (+ amplitude input) | same, with the signal's amplitude added | 0.755 | 0.909 |

The trees win by at least 11 recall points and they are tiny and explainable, so they are the brain. The CNN was not tuned as heavily as the trees (fixed settings, 3 seeds); the gap is large and stable across seeds, but a heavily tuned network could close part of it. Seed check for the trees: recall 0.885 to 0.894 over 5 seeds. Full tables, per-channel results and the protocol: [docs/brain-results.md](docs/brain-results.md).

```mermaid
flowchart LR
  T[telemetry frames] --> G[reflex guard<br/>limit, rate, stuck]
  B[brain frames<br/>assess / heartbeat] --> I[brain interface<br/>dup + gap check]
  G --> A[arbiter]
  I --> A
  I -->|alive| W[watchdog 500 ms]
  A --> F[action FSM<br/>NORMAL WATCH ISOLATE BACKUP SAFE]
  W -->|silent| F
  F --> R[rails 4 bits]
  F --> S[status frames back to brain]
```

## Results
12 of 12 testbenches pass (one of them, `tb_defaults`, runs the real default timeouts: 50 ms steps, 500 ms brain silence, 100 ms status); six end-to-end scenarios; measured reaction time 6 clocks (60 ns at 100 MHz) after the last frame byte's stop bit is sampled. Details and plots: [docs/results.md](docs/results.md).

## Brain model
Gradient-boosted trees (100 trees, depth 3, 14 features, 13 KB of C arrays) trained on OPS-SAT-AD real telemetry (2,123 labelled segments, ESA operators' labels). Test set (529 segments): recall 0.894 at 5.8% false alarms with the threshold chosen on training data (0.894 also when the threshold is set to exactly 5% on the test scores), AUC-PR 0.953. A 1,100-sample-buffer C feature extractor and the exported trees match Python (trees alone to 3e-7); the 529 test segments, run through the C brain and the VHDL muscle at real baud timing, made the muscle act in 125 slots, exactly as the model decided (529 of 529 slots matched). A small 1D-CNN (2,801 parameters) was trained as challenger and lost (see the comparison above). All numbers and the ways they can mislead: [docs/brain-results.md](docs/brain-results.md).

Limits: labels are binary (no fault class), detection is per whole segment (a second model trained on partial segments catches about half of the anomalies from the first 32 to 64 samples at about 3% false alarms, and little before that; this is not forecasting), one satellite and one mission, and the C port differs from Python on 9 of 2,123 segments because float32 flips near-tied peak counts (2 decision flips).

## On a real chip
The brain's C code (features, 100 trees, frame encoder) runs on a **NUCLEO-F103RB** (Cortex-M3, 72 MHz, 20 KB RAM, no floating-point unit). The PC streams the real telemetry segments over the board's USB serial port and checks every answer:

- **529 of 529** test-segment answers byte-identical to the PC build (ASSESS frames), features bit-identical on **all 2,123** segments, largest score difference 6e-8.
- Frames made by the board, fed into the simulated VHDL muscle: all 529 slots act as the model decided.
- **18.5 KB of flash** (14%), **13.5 KB of RAM** (66%).
- Model: **0.79 ms**; feature extraction: **a few ms for short segments up to 380 ms for the longest** (mean 26 ms), far below the seconds a segment takes to collect.

Details, limits and how to reproduce: [docs/hardware-results.md](docs/hardware-results.md). Firmware and bring-up steps (LED blink, serial echo, frame check): [firmware/nucleo-f103rb](firmware/nucleo-f103rb/README.md).

## See it
![demo](docs/demo.png)

Open `docs/demo.html` in a browser (GitHub shows HTML as source, so download it or clone): click any of the 529 real test segments to see its waveform, the brain's score, the 8 frame bytes, and the muscle's simulated reaction (state and rails over time). `powershell sim/run_replay.ps1` then `python ml/make_demo.py` rebuilds it.

## Run
```
powershell sim/run_all.ps1                    # all tests
powershell sim/run.ps1 -Tb astra_muscle       # one testbench (must print RESULT: PASS)
powershell sim/run.ps1 -Tb astra_muscle -Vcd sim/run.vcd
python sim/plot_events.py                     # redraw the plots after running astra_muscle

# brain side (needs data/raw/opssat-ad, see docs/brain-results.md; C part builds in WSL/Linux with gcc)
python -m pytest ml -q                        # features, metrics, early detection (test_cnn needs torch)
python ml/train_trees.py                      # trains and evaluates the four tree variants
wsl make -C brain test_features test_frame make_frames && python ml/check_c_equiv.py   # C vs Python
powershell sim/run_replay.ps1                 # 529 real segments -> C brain -> VHDL muscle -> check
```
Needs GHDL (tested locally with 6.0.0 mcode, and in CI with 4.1.0 on Linux) and Python with matplotlib for the plots. On Linux or macOS use `bash sim/run_all.sh` (`--fast` skips the 10-minute real-timeout testbench).

## What the CI checks
GitHub Actions (badge at the top) runs on every push: the 11 fast VHDL testbenches, a replay of 80 real model decisions through the VHDL muscle (frames and expectations in `sim/fixtures/`, no dataset needed), the C unit tests and a warning-free build of all C programs, and the Python tests that need no dataset. A separate workflow (`slow.yml`, weekly and on demand) runs `tb_defaults`. **Not run in CI**, because they need the OPS-SAT-AD dataset: the check that my features match the authors' `dataset.csv`, the C-against-Python equivalence on all 2,123 segments, the training scripts and the full 529-segment replay. Run those locally as shown above (pytest lists the skipped ones). The tests on the real board (`firmware/nucleo-f103rb/pc/`) need the board and are not run in CI.

## Layout
`firmware/` code for the NUCLEO-F103RB and the PC tools that test it, `brain/` the brain's C code, `ml/` training and evaluation, `rtl/` design files, `tb/` one self-checking testbench per entity plus the top-level scenarios, `sim/` runners and plot script, `docs/` interface spec, results, brain results, demo page and plots.

## What this is not
- The muscle is simulation only (no FPGA board yet), and the link brain to FPGA is not wired. No radiation, EMI or thermal testing.
- The guard limits are placeholders. Real values come from healthy telemetry.
- The six end-to-end scenarios use shortened timeouts. The real defaults (50 ms hold, 500 ms brain silence, 100 ms status) are simulated end to end by `tb_defaults`, which takes about a minute locally and 10 minutes on a CI runner.

## Known limits
- If the telemetry link dies, the reflex guard simply sees nothing and does not raise an alarm. Only the brain link has a watchdog.
- A false start byte followed immediately by a good frame costs that one frame; the next one decodes (tested).
- After reset the brain counts as silent until its first frame, so a brain that never speaks leaves the system in SAFE after the timeout.
- The reset input is assumed synchronous. A button reset on real hardware needs a synchroniser.
- Model assessments below severity 8 are ignored by the arbiter on purpose. The guard only produces severities 5, 6 and 8, so nothing escalates to WATCH: that level is only passed through when stepping down or leaving SAFE.
- Telemetry frames have a SEQ byte that is not checked.

## Next
- Nexys3 FPGA board (expected end of December 2026): synthesize the VHDL with Xilinx ISE 14.7, then wire the brain's UART (3.3 V, TX, RX, ground) to it and replay the segments for real.
- On the board firmware: timeouts for half-sent frames, heartbeat and STATUS handling, then the same on the NUCLEO-F446RE (with FPU).
- Feed the reflex guard with real telemetry and replace its placeholder limits.

## License
Code: MIT (see [LICENSE](LICENSE)). Data: OPS-SAT-AD v2 by Ruszczak et al., CC BY 4.0, not included in this repository; download it separately.
