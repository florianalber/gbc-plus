#!/bin/sh
# The pins of the cartridge slot (src/gb/cart_slot.sv, src/gb/rumbler.sv): what a cartridge in the
# slot sees while a game runs from the SD card, with Play Cartridge, and while the tilt bridge has
# the slot. Needs iverilog and python3. Takes about a minute.
set -e
cd "$(dirname "$0")"
OUT=${OUT:-/tmp/slot}
mkdir -p "$OUT"
iverilog -g2012 -o "$OUT/tb" tb_cart_slot.sv ../../src/gb/cart_slot.sv ../../src/gb/rumbler.sv
: > "$OUT/log"
vvp "$OUT/tb" | grep -E "^(ok|FAIL|PASS|      )" | tee -a "$OUT/log"
# The bench covers the core only if cart_slot is all that drives the slot's pins there.
python3 - <<'PY' | tee -a "$OUT/log"
import re
top = open("../../src/core/core_top.sv").read()
own = re.findall(r"^\s*assign\s+(cart_tran_\w+|cart_pin30_\w+)", top, re.M)
inst = re.search(r"\bcart_slot\s+cart_slot\b", top)
rumb = re.search(r"\.rumble_en\s*\(\s*rumble_en\s*&\s*~cart_physical_mode\s*\)", top)
ok = not own and inst and rumb
print("ok:   core_top drives the slot through cart_slot alone, the rumbler rests with Play Cartridge" if ok
      else "FAIL: core_top.sv: " + ("assigns %s itself" % ", ".join(own) if own
                                    else "no cart_slot, or the rumbler runs with Play Cartridge"))
print("PASS" if ok else "FAIL")
PY
! grep -q '^FAIL' "$OUT/log"
[ "$(grep -c '^PASS' "$OUT/log")" = 2 ]
