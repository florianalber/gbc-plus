#!/bin/sh
# Test of the second Game Boy's ROM in PSRAM (link variant). Needs iverilog.
set -e
cd "$(dirname "$0")"
iverilog -g2012 -o /tmp/tb_link_rom tb_link_rom.sv ../../src/gb/link_rom.sv ../../src/gb/psram.sv
vvp /tmp/tb_link_rom | grep -E "^(ok|FAIL|PASS|bad|      one)" | tee /tmp/tb_link_rom.log
grep -q '^PASS' /tmp/tb_link_rom.log
