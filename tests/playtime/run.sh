#!/bin/sh
# Show Time: the clock, the session time, the total play time and its record of 16 bytes
# (play_clock.sv), the time of day on its way from the Pocket's command (core_bridge_cmd.v,
# time_told.sv), and the sizes the core tells the Pocket for the files it writes
# (save_handler.sv). Needs iverilog.
set -e
cd "$(dirname "$0")"
OUT=${OUT:-/tmp/playtime}
mkdir -p "$OUT"
iverilog -g2012 -o "$OUT/tb_clock" tb_play_clock.sv ../../src/gb/play_clock.sv
vvp -n "$OUT/tb_clock" | tee "$OUT/log_clock"
grep -q '^PASS' "$OUT/log_clock"
iverilog -g2012 -o "$OUT/tb_pocket" tb_pocket_time.sv ../../src/gb/play_clock.sv ../../src/gb/time_told.sv ../../src/core/core_bridge_cmd.v
vvp -n "$OUT/tb_pocket" | tee "$OUT/log_pocket"
grep -q '^PASS' "$OUT/log_pocket"
# (iverilog notes for every part select in an always_comb of save_handler that it reads all bits)
iverilog -g2012 -o "$OUT/tb_sizes" tb_save_sizes.sv ../../src/gb/save_handler.sv 2>&1 | grep -v 'constant selects in always' || true
vvp -n "$OUT/tb_sizes" | tee "$OUT/log_sizes"
grep -q '^PASS' "$OUT/log_sizes"
