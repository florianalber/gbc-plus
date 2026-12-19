#!/bin/sh
# Unit test of the SD copy of cartridge Memories. Needs iverilog.
set -e
cd "$(dirname "$0")"
iverilog -g2012 -o /tmp/tb_mem_mirror tb_mem_mirror.sv ../../src/gb/mem_mirror.sv
vvp /tmp/tb_mem_mirror | grep -E "^(ok|FAIL|PASS|      )" | tee /tmp/tb_mem_mirror.log
grep -q '^PASS' /tmp/tb_mem_mirror.log
