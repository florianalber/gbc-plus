#!/bin/sh
# Margin around the picture (lcd.v). Needs iverilog.
set -e
cd "$(dirname "$0")"
OUT=${OUT:-/tmp/video}
mkdir -p "$OUT"
iverilog -g2012 -o "$OUT/tb" tb_lcd_margin.sv dpram_dif_model.sv ../../src/gb/lcd.v
vvp "$OUT/tb" | tee "$OUT/log"
grep -q '^PASS' "$OUT/log"
