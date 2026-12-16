#!/usr/bin/env bash
# Muscle-side replay check without the dataset: 80 real frames (sim/fixtures, made by ml/make_replay.py) go through the VHDL muscle,
# and ml/check_replay.py compares each slot with the model decision stored next to them. Needs ghdl and python3 with pandas.
cd "$(dirname "$0")/.." || exit 2
mkdir -p sim/work
cp sim/fixtures/replay_frames.hex sim/fixtures/replay_expect.csv sim/
ghdl -i --std=08 --workdir=sim/work rtl/*.vhd tb/tb_brain_replay.vhd >/dev/null 2>&1 \
  && ghdl -m --std=08 --workdir=sim/work tb_brain_replay >/dev/null 2>&1 \
  && out=$(ghdl -r --std=08 --workdir=sim/work tb_brain_replay --assert-level=error --stop-time=60ms 2>&1) \
  && grep -q TB_PASS <<<"$out" || { echo "tb_brain_replay did not pass"; exit 1; }
python3 ml/check_replay.py
