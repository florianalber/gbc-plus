#!/bin/sh
# Picture Brightness (picture_dim.sv), the choice of the scaler slot (scaler_slot.sv) and the
# margin around the picture (lcd.v). Needs iverilog.
set -e
cd "$(dirname "$0")"
OUT=${OUT:-/tmp/video}
mkdir -p "$OUT"
iverilog -g2012 -o "$OUT/tb_dim" tb_picture_dim.sv ../../src/gb/picture_dim.sv
vvp -n "$OUT/tb_dim" | tee "$OUT/log_dim"
grep -q '^PASS' "$OUT/log_dim"
iverilog -g2012 -o "$OUT/tb_slot" tb_scaler_slot.sv ../../src/gb/scaler_slot.sv
vvp -n "$OUT/tb_slot" | tee "$OUT/log_slot"
grep -q '^PASS' "$OUT/log_slot"
iverilog -g2012 -o "$OUT/tb" tb_lcd_margin.sv dpram_dif_model.sv ../../src/gb/lcd.v
vvp "$OUT/tb" | tee "$OUT/log"
grep -q '^PASS' "$OUT/log"
