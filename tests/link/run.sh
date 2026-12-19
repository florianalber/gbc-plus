#!/bin/sh
# Tests of the link variant: the second Game Boy's ROM in PSRAM, and two serial ports wired
# to each other. Needs iverilog.
set -e
cd "$(dirname "$0")"
iverilog -g2012 -o /tmp/tb_link_rom tb_link_rom.sv ../../src/gb/link_rom.sv ../../src/gb/psram.sv
vvp /tmp/tb_link_rom | grep -E "^(ok|FAIL|PASS|bad|      one)" | tee /tmp/tb_link_rom.log
grep -q '^PASS' /tmp/tb_link_rom.log
iverilog -g2012 -o /tmp/tb_link_pair tb_link_pair.sv ../../src/gb/link.v
vvp /tmp/tb_link_pair | grep -E "^(ok|FAIL|PASS|bad)" | tee /tmp/tb_link_pair.log
grep -q '^PASS' /tmp/tb_link_pair.log
iverilog -g2012 -o /tmp/tb_link_pip tb_link_pip.sv ../../src/gb/link_pip.sv
vvp /tmp/tb_link_pip | grep -E "^(ok|FAIL|PASS|bad)" | tee /tmp/tb_link_pip.log
grep -q '^PASS' /tmp/tb_link_pip.log
