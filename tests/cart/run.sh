#!/bin/sh
# Unit tests of the cartridge bus master and of the SD backup. Needs iverilog.
set -e
cd "$(dirname "$0")"
iverilog -g2012 -o /tmp/tb_cart_backup tb_cart_backup.sv ../../src/gb/cart_backup.sv
vvp /tmp/tb_cart_backup | grep -E "^(ok|FAIL|PASS|      )" | tee /tmp/tb_cart_backup.log
grep -q '^PASS' /tmp/tb_cart_backup.log
iverilog -g2012 -o /tmp/tb_cart_blank tb_cart_blank.sv ../../src/gb/cart_bus.sv
vvp /tmp/tb_cart_blank | grep -E "^(ok|FAIL|PASS)" | tee /tmp/tb_cart_blank.log
grep -q '^PASS' /tmp/tb_cart_blank.log
iverilog -g2012 -o /tmp/tb_cart_bus tb_cart_bus.sv ../../src/gb/cart_bus.sv
vvp /tmp/tb_cart_bus | grep -E "^(ok|FAIL|PASS|cart|      )" | tee /tmp/tb_cart_bus.log
grep -q '^PASS' /tmp/tb_cart_bus.log
