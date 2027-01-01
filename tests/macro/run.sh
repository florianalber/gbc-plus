#!/bin/sh
# Macro player: converts the test macros with tools/macro/macro.js (needs node), plays them
# in iverilog and checks the buttons the game gets.
#   tb_macro_player  the button log of case1.txt must be the one of GBA Plus (expected.log),
#                    whose player this is
#   tb_macro_pad     every button reaches its place on the Game Boy's pad, the real pad is
#                    ignored meanwhile, the file only loads from its own bridge window, and
#                    a frame of game time is 70224 clock enables
set -e
cd "$(dirname "$0")"
OUT=${OUT:-/tmp/macro}
mkdir -p "$OUT"
SRC="$(pwd)/../../src"
convert() {
  node -e '
const m = require("../../tools/macro/macro.js");
const r = m.macroToWords(require("fs").readFileSync(process.argv[1], "utf8"));
if (r.errors.length) { console.error(r.errors.join("\n")); process.exit(1); }
console.log(r.steps.concat([0]).map(w => w.toString(16).padStart(8, "0")).join("\n"));
' "$1"
}

convert case1.txt > "$OUT/words.hex"
iverilog -g2012 -o "$OUT/tb" tb_macro_player.sv "$SRC/gb/macro_player.sv" "$SRC/apf/common.v"
(cd "$OUT" && vvp tb) | grep -E "^(F[0-9]|done|after)" > "$OUT/log"
diff -u expected.log "$OUT/log"
echo "ok   the button log of case1.txt is the one of GBA Plus"

convert buttons.txt > "$OUT/buttons.hex"
iverilog -g2012 -o "$OUT/tb_pad" tb_macro_pad.sv "$SRC/gb/macro_player.sv" "$SRC/gb/macro_pad.sv" \
  "$SRC/gb/game_frame.sv" "$SRC/apf/common.v"
(cd "$OUT" && vvp tb_pad) | grep -E "^(ok|FAIL|PASS)" | tee "$OUT/log_pad"
grep -q '^PASS' "$OUT/log_pad"
