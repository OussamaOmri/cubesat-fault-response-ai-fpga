Personal re-implementation.

# astra-brain-muscle

The "muscle" half of a CubeSat on-board fault response, written in VHDL and simulated with GHDL. A brain board (a microcontroller running a predictive model, not part of this repo yet) sends assessments over UART. The FPGA decides what to do with them, runs its own reflex checks on telemetry, switches simulated power rails, and falls back to a safe state if the brain goes silent.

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

## Run
```
powershell sim/run_all.ps1                    # all tests
powershell sim/run.ps1 -Tb astra_muscle       # one testbench (must print RESULT: PASS)
powershell sim/run.ps1 -Tb astra_muscle -Vcd sim/run.vcd
python sim/plot_events.py                     # redraw the plots after running astra_muscle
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
