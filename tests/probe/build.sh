#!/bin/sh
# Builds probe.gbc (and probe-quick.gbc, which sums only every 64th bank, for simulation).
# Needs rgbds (https://rgbds.gbdev.io) in the PATH or in $RGBDS.
set -e
cd "$(dirname "$0")"
PATH="${RGBDS:+$RGBDS:}$PATH"
python3 make_font.py font.inc
build() { # name, extra rgbasm options
  n=$1; shift
  rgbasm "$@" -o "$n.o" probe.asm
  rgblink -o "$n.gbc" -m "$n.map" "$n.o"
  rgbfix -v -C -m 0x1B -r 0x04 -p 0xFF -t "GBCPLUSPROBE" "$n.gbc"
  rm -f "$n.o"
}
build probe
build probe-quick -D BANKSTEP=64
