#!/bin/sh
# Unit test of the cartridge bus master. Needs iverilog.
set -e
cd "$(dirname "$0")"
iverilog -g2012 -o /tmp/tb_cart_bus tb_cart_bus.sv ../../src/gb/cart_bus.sv
vvp /tmp/tb_cart_bus | grep -E "^(ok|FAIL|PASS|cart|      )" | tee /tmp/tb_cart_bus.log
grep -q '^PASS' /tmp/tb_cart_bus.log
