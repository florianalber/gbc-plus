#!/bin/sh
# Unit test of the loading screen, the indicator, the signature and the time text. Needs iverilog. Leaves PPM pictures in $OUT
# (default /tmp/overlay), converted to PNG if python3 with PIL is there.
set -e
cd "$(dirname "$0")"
OUT=${OUT:-/tmp/overlay}
mkdir -p "$OUT"
SRC="$(pwd)/../../src/gb"
TB="$(pwd)/tb_screen_overlay.sv"
iverilog -g2012 -o "$OUT/tb" "$TB" "$SRC/screen_overlay.sv" "$SRC/screen_overlay_rom.sv"
(cd "$OUT" && vvp -n tb | grep -E "^(picture|ok|FAIL|PASS|  )") | tee "$OUT/log"
grep -q '^PASS' "$OUT/log"
# GB Plus differs in its signature alone
mkdir -p "$OUT/gb"
iverilog -g2012 -P tb.SIGN=2 -P tb.ONLY_SIGN=1 -o "$OUT/gb/tb" "$TB" "$SRC/screen_overlay.sv" "$SRC/screen_overlay_rom.sv"
(cd "$OUT/gb" && vvp -n tb | grep -E "^(picture|ok|FAIL|PASS|  )") | tee "$OUT/gb/log"
grep -q '^PASS' "$OUT/gb/log"
# the time text ("Show Time"): the game alone, with the margin, with a Super Game Boy border
for size in "160 144" "200 180" "256 224"; do
  set -- $size
  iverilog -g2012 -P tb_overlay_time.W=$1 -P tb_overlay_time.H=$2 -o "$OUT/tb_time" \
    "$(pwd)/tb_overlay_time.sv" "$SRC/screen_overlay.sv" "$SRC/screen_overlay_rom.sv"
  vvp -n "$OUT/tb_time" | tee "$OUT/log_time"
  grep -q '^PASS' "$OUT/log_time"
done
python3 -c "
import glob,sys
from PIL import Image
for p in glob.glob('$OUT/*.ppm') + glob.glob('$OUT/gb/*.ppm'):
    im=Image.open(p); im.resize((im.width*4,im.height*4),Image.NEAREST).save(p[:-4]+'.png')
" 2>/dev/null || true
