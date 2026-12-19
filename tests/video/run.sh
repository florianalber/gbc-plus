#!/bin/sh
# Frame blending in the lcd (GBC core). Needs iverilog.
set -e
cd "$(dirname "$0")"
iverilog -g2012 -o /tmp/tb_lcd_blend tb_lcd_blend.sv dpram_dif_model.sv ../../src/gb/lcd.v
vvp /tmp/tb_lcd_blend | tee /tmp/tb_lcd_blend.log | grep -v "^out frame"
grep -q '^PASS' /tmp/tb_lcd_blend.log
