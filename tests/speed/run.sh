#!/bin/sh
# Prints the speed of the fast forward pacer for 2x, 3x and unpaced. Needs ghdl. Not part of the CI.
set -e
cd "$(dirname "$0")"
ghdl -a --std=08 ../../src/gb/speedcontrol.vhd tb_speedcontrol.vhd
ghdl -e --std=08 tb
ghdl -r --std=08 tb
