#!/bin/sh
# Unit test of the rewind controller. Needs iverilog.
set -e
cd "$(dirname "$0")"
iverilog -g2012 -o /tmp/tb_rewind tb_rewind.sv ../../src/gb/rewind_ctrl.sv ../../src/gb/psram.sv
vvp /tmp/tb_rewind | grep -E "^(ok|FAIL|PASS|bad|      one)" | tee /tmp/tb_rewind.log
grep -q '^PASS' /tmp/tb_rewind.log
