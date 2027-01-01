#!/bin/sh
# Work RAM of the Game Boy core (ram_part.sv): 8 KiB built, savestates as with 32 KiB. Needs iverilog.
set -e
cd "$(dirname "$0")"
OUT=${OUT:-/tmp/ram}
mkdir -p "$OUT"
iverilog -g2012 -o "$OUT/tb" tb_ram_part.sv dpram_model.sv ../../src/gb/ram_part.sv
vvp -n "$OUT/tb" | tee "$OUT/log"
grep -q '^PASS' "$OUT/log"
