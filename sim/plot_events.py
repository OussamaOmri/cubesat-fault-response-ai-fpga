"""Reads sim/events.csv written by tb_astra_muscle and draws docs/waveform_scenarios.png and docs/waveform_latency.png."""
import csv, os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rows = [(int(r["t_ns"]), r["signal"], r["value"]) for r in csv.DictReader(open(os.path.join(root, "sim", "events.csv")))]
CPB, CLK_NS = 109, 10
STATES = ["NORMAL", "WATCH", "ISOLATE", "BACKUP", "SAFE"]

def series(name, conv):
    return [(t, conv(v)) for t, s, v in rows if s == name]

state = [(0, 0)] + series("state", lambda v: STATES.index(v.upper()))
rail = series("rail_mask", lambda v: v)                      # string, bit 3 first
scen = [(t, v) for t, s, v in rows if s == "scenario" and v.strip()]
brain = series("brain_rx", lambda v: 1 if "1" in v else 0)
t_end = rows[-1][0]

def step(ax, pts, t0, t1, y_of=lambda v: v, **kw):
    xs, ys = [], []
    last = None
    for t, v in pts:
        y = y_of(v)
        if last is not None:
            xs.append(t); ys.append(last)
        xs.append(t); ys.append(y); last = y
    if last is not None:
        xs.append(t1); ys.append(last)
    ax.plot(xs, ys, drawstyle="default", **kw)

# 1. whole run
fig, axs = plt.subplots(5, 1, figsize=(11, 6.5), sharex=True, gridspec_kw={"height_ratios": [2, 1, 1, 1, 1]})
step(axs[0], state, 0, t_end, color="tab:purple", lw=1.6)
axs[0].set_yticks(range(5)); axs[0].set_yticklabels(STATES); axs[0].set_ylabel("FPGA state")
for i, (name, bit) in enumerate([("payload", 0), ("comms", 1), ("aux", 2), ("backup en.", 3)], start=1):
    step(axs[i], rail, 0, t_end, y_of=lambda v, b=bit: int(v[3 - b]), color="teal", lw=1.4)
    axs[i].set_ylim(-0.2, 1.3); axs[i].set_yticks([0, 1]); axs[i].set_ylabel(name, rotation=0, ha="right", va="center")
for t, v in scen:
    for ax in axs:
        ax.axvline(t, color="gray", ls="--", lw=0.7)
    axs[0].text(t, 4.35, "(" + v + ")", ha="left", fontsize=10)
axs[0].set_ylim(-0.3, 4.9)
axs[-1].set_xlabel("simulated time [us]")
ticks = [t for t in range(0, t_end, 2_000_000)]
axs[-1].set_xticks(ticks); axs[-1].set_xticklabels([f"{t/1000:.0f}" for t in ticks])
fig.suptitle("Scenarios: (a) healthy (b) model alert (c) guard only (d) brain silent (e) corrupt CRC (f) guard + model together")
fig.tight_layout()
fig.savefig(os.path.join(root, "docs", "waveform_scenarios.png"), dpi=130)

# 2. reaction time in scenario (b)
t_b = next(t for t, v in scen if v == "b")
t_stop = next(t for t, s, v in rows if s == "t_stop" and t > t_b)
t_mid = t_stop + CPB * CLK_NS // 2
t_rail = next(t for t, v in rail if t > t_stop)
lat_clk = (t_rail - t_mid) // CLK_NS
t0, t1 = t_mid - 3_000, t_rail + 400
fig, axs = plt.subplots(2, 1, figsize=(10, 4), sharex=True, gridspec_kw={"height_ratios": [1, 1]})
step(axs[0], [(t, v) for t, v in brain if t <= t1], t0, t1, color="tab:blue", lw=1.4)
axs[0].set_ylabel("brain_rx"); axs[0].set_yticks([0, 1]); axs[0].set_ylim(-0.2, 1.3)
step(axs[1], [(t, int(v[0])) for t, v in rail if t <= t1], t0, t1, color="teal", lw=1.4)
axs[1].set_ylabel("rail backup bit"); axs[1].set_yticks([0, 1]); axs[1].set_ylim(-0.2, 1.3)
for ax in axs:
    ax.axvline(t_mid, color="tab:orange", ls="--"); ax.axvline(t_rail, color="tab:red", ls="--")
axs[0].text(t_mid, 1.15, " middle of the stop bit of the last (CRC) byte", color="tab:orange", fontsize=9, va="bottom", ha="right")
axs[1].text(t_rail, 0.5, f"  rail change: {lat_clk} clocks = {lat_clk*CLK_NS} ns later", color="tab:red", fontsize=9)
axs[1].set_xlim(t0, t1)
axs[1].ticklabel_format(useOffset=False, style="plain")
axs[1].set_xlabel("time [ns], absolute simulation time")
fig.suptitle("Scenario (b): from the last frame byte to the rail change (100 MHz clock, 921600 baud)")
fig.tight_layout()
fig.savefig(os.path.join(root, "docs", "waveform_latency.png"), dpi=130)
print("latency clocks:", lat_clk)
