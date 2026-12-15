#!/usr/bin/env bash
# Linux/macOS twin of run_all.ps1. Usage: sim/run_all.sh [--fast]   (--fast skips tb_defaults, which takes about a minute)
cd "$(dirname "$0")/.." || exit 2
mkdir -p sim/work
failed=0
echo "| testbench | result |"; echo "|---|---|"
for f in tb/tb_*.vhd; do
  name=$(basename "$f" .vhd); name=${name#tb_}
  [ "$name" = brain_replay ] && continue            # needs generated frames
  [ "$name" = defaults ] && [ "${1:-}" = --fast ] && continue
  stop=100ms; [ "$name" = defaults ] && stop=2500ms
  if ghdl -i --std=08 --workdir=sim/work rtl/*.vhd "$f" >/dev/null 2>&1 \
     && ghdl -m --std=08 --workdir=sim/work "tb_$name" >/dev/null 2>&1 \
     && out=$(ghdl -r --std=08 --workdir=sim/work "tb_$name" --assert-level=error --stop-time=$stop 2>&1) \
     && grep -q TB_PASS <<<"$out"; then
    echo "| $name | PASS |"
  else
    echo "| $name | FAIL |"; failed=$((failed + 1))
  fi
done
[ "$failed" -gt 0 ] && { echo "$failed testbench(es) failed"; exit 1; }
exit 0
