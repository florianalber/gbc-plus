#!/bin/sh
# Unit test of the link port (src/gb/link.v): two of them on one cable. Needs iverilog.
set -e
cd "$(dirname "$0")"
OUT=${OUT:-/tmp/link}
mkdir -p "$OUT"
iverilog -g2012 -o "$OUT/tb" tb_link.sv ../../src/gb/link.v
vvp "$OUT/tb" | grep -E "^(ok|FAIL|PASS)" | tee "$OUT/log"
grep -q '^PASS' "$OUT/log"

# Link hold: no rewind snapshot, fast forward or slow motion while bytes flow (tb_link_hold.sv)
iverilog -g2012 -o "$OUT/tb_hold" tb_link_hold.sv ../../src/gb/link.v ../../src/gb/link_hold.sv ../../src/gb/game_frame.sv
vvp "$OUT/tb_hold" | grep -E "^(ok|FAIL|PASS|     )" | tee "$OUT/log_hold"
grep -q '^PASS' "$OUT/log_hold"
