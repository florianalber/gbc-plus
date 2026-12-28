#!/bin/sh
# Picture Brightness (picture_dim.sv) and margin around the picture (lcd.v). Needs iverilog.
set -e
cd "$(dirname "$0")"
OUT=${OUT:-/tmp/video}
mkdir -p "$OUT"
iverilog -g2012 -o "$OUT/tb_dim" tb_picture_dim.sv ../../src/gb/picture_dim.sv
vvp -n "$OUT/tb_dim" | tee "$OUT/log_dim"
grep -q '^PASS' "$OUT/log_dim"
iverilog -g2012 -o "$OUT/tb" tb_lcd_margin.sv dpram_dif_model.sv ../../src/gb/lcd.v
vvp "$OUT/tb" | tee "$OUT/log"
grep -q '^PASS' "$OUT/log"
