#!/bin/sh
# Checks the speed of the fast forward pacer for 0.5x (slow motion), 2x, 3x and the boot ROM run. Needs ghdl.
# GHDL writes its library (work-obj08.cf) to a temporary folder, not into the repository.
set -e
here="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work"
ghdl -a --std=08 "$here/../../src/gb/speedcontrol.vhd" "$here/tb_speedcontrol.vhd"
ghdl -e --std=08 tb
ghdl -r --std=08 tb
