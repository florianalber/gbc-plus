#!/bin/sh
# Tilt from an EverDrive GBA PRO (src/core/edgba_bridge.sv, mbc7_tilt.sv): what a Game Boy cartridge
# in the slot sees while the bridge looks for an EverDrive, the conversion of the readings, and the
# setting's default. Needs iverilog and python3. Takes about two minutes.
set -e
cd "$(dirname "$0")"
OUT=${OUT:-/tmp/tilt}
mkdir -p "$OUT"
iverilog -g2012 -o "$OUT/tb_slot" tb_slot.sv ../../src/core/edgba_bridge.sv
iverilog -g2012 -o "$OUT/tb_convert" tb_convert.sv ../../src/core/mbc7_tilt.sv
: > "$OUT/log"
vvp "$OUT/tb_slot"    | grep -E "^(ok|FAIL|PASS)" | tee -a "$OUT/log"
vvp "$OUT/tb_convert" | grep -E "^(ok|FAIL|PASS)" | tee -a "$OUT/log"
# The bridge must stay off until the user switches it on: it cannot tell a Game Boy cartridge from an EverDrive.
python3 - <<'PY' | tee -a "$OUT/log"
import json, re
v = [e for e in json.load(open("../../pkg/gbc/Cores/florianalber.GBCPlus/interact.json"))["interact"]["variables"] if e["name"] == "Tilt Sensitivity %"]
top = open("../../src/core/core_top.sv").read()
m = re.search(r"reg\s+\[8:0\]\s+tilt_percent\s*=\s*9'd(\d+)", top)
gb = [e for e in json.load(open("../../pkg/gb/Cores/florianalber.GBPlus/interact.json"))["interact"]["variables"] if "Tilt" in e["name"]]
ok = len(v) == 1 and v[0]["defaultval"] == 0 and v[0]["graphical"]["min"] == 0 and m and m.group(1) == "0" and not gb
print("ok:   the setting is off by default, in the menu and in the core" if ok else "FAIL: Tilt Sensitivity % must default to 0 in interact.json and in core_top.sv")
print("PASS" if ok else "FAIL")
PY
! grep -q '^FAIL' "$OUT/log"
[ "$(grep -c '^PASS' "$OUT/log")" = 3 ]
