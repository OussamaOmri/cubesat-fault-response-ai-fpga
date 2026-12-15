Personal re-implementation.

# astra-brain-muscle

The "muscle" half of a CubeSat on-board fault response, written in VHDL and simulated with GHDL. A brain (a predictive model trained on real satellite telemetry and ported to C; it will run on an STM32 Nucleo-F446RE, but for now it runs on the PC) sends assessments over UART. The FPGA decides what to do with them, runs its own reflex checks on telemetry, switches simulated power rails, and falls back to a safe state if the brain goes silent.

**Principle: the brain suggests, the muscle decides.** The brain never commands a rail directly. The FPGA maps severity to an action itself, and its guard overrules the model when they disagree.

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
11 of 11 testbenches pass; six end-to-end scenarios; measured reaction time 6 clocks (60 ns at 100 MHz) after the last frame byte. Details and plots: [docs/results.md](docs/results.md).

## Brain model
Gradient-boosted trees (100 trees, depth 3, 14 features, 13 KB of C arrays) trained on OPS-SAT-AD real telemetry (2,123 labelled segments, ESA operators' labels). Test set (529 segments): recall 0.894 at 5.8% false alarms, AUC-PR 0.953. A 1,100-sample-buffer C feature extractor and the exported trees match Python (trees alone to 3e-7); the 529 test segments, run through the C brain and the VHDL muscle at real baud timing, made the muscle act in 125 slots, exactly as the model decided (529 of 529 slots matched). A small 1D-CNN (2,801 parameters) was trained as challenger and lost: 0.779 recall at 5% false alarms against 0.912 for the trees. All numbers and the ways they can mislead: [docs/brain-results.md](docs/brain-results.md).

Limits: labels are binary (no fault class), detection is per whole segment (flagging from the first 8-64 samples only works with many false alarms; this is not forecasting), one satellite and one mission, and the C port differs from Python on 9 of 2,123 segments because float32 flips near-tied peak counts (2 decision flips).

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
Needs GHDL (tested with 6.0.0, mcode) and Python with matplotlib for the plots.

## Layout
`rtl/` design files, `tb/` one self-checking testbench per entity plus the top-level scenarios, `sim/` runners and plot script, `docs/` interface spec, results, brain results, demo page and plots.

## What this is not
- Simulation only. No board yet, no radiation / EMI / thermal testing.
- The guard limits are placeholders. Real values come from healthy telemetry.
- Timeouts in the scenarios are shortened; the default generics (500 ms silent timeout, 50 ms hold) were not simulated end to end.

## Known limits
- If the telemetry link dies, the reflex guard simply sees nothing and does not raise an alarm. Only the brain link has a watchdog.
- A false start byte followed immediately by a good frame costs that one frame; the next one decodes (tested).
- After reset the brain counts as silent until its first frame, so a brain that never speaks leaves the system in SAFE after the timeout.
- The reset input is assumed synchronous. A button reset on real hardware needs a synchroniser.
- Model assessments below severity 8 are ignored by the arbiter on purpose; the WATCH level is only reached through the guard.
- Telemetry frames have a SEQ byte that is not checked.

## Next: firmware on the board (not started)
Needs the Nucleo-F446RE connected over USB, a toolchain (STM32CubeIDE 2.3.0 includes `arm-none-eabi-gcc` 14.3; PlatformIO has no ARM packages installed), DWT cycle counter to time `feat_finish` and `gbt_predict_proba`, UART to the PC first and later to the Nexys3 (which also needs Xilinx ISE 14.7). The C in `brain/` is written for that target (float32, no malloc; `expf` and `sqrtf` from libm).
