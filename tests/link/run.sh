#!/bin/sh
# Unit test of the link port (src/gb/link.v): two of them on one cable. Needs iverilog.
set -e
cd "$(dirname "$0")"
OUT=${OUT:-/tmp/link}
mkdir -p "$OUT"
iverilog -g2012 -o "$OUT/tb" tb_link.sv ../../src/gb/link.v
vvp "$OUT/tb" | grep -E "^(ok|FAIL|PASS)" | tee "$OUT/log"
grep -q '^PASS' "$OUT/log"
