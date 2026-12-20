#!/bin/sh
# Cheat engine (src/gb/cheat_loader.sv, cheatcodes.sv, cheat_poker.sv; from kroy-the-rabbit/openfpga-GBC-cheats).
# Checks the Game Genie decoder, the code store, the parser on hand-made traps and on example
# .cht files against the Python reference model, and the poker. Needs iverilog and python3.
# Set CHT_DB to a directory of libretro .cht files to cross-check a whole database as well.
set -e
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
cd "$root"
mkdir -p build/sim-cheats
python3 "$here/ggdecode.py" --test
iverilog -g2012 -o build/sim-cheats/tb_codes "$here/tb_codes.sv" src/gb/cheatcodes.sv
vvp -n build/sim-cheats/tb_codes
iverilog -g2012 -o build/sim-cheats/tb_fast "$here/tb_cheat_loader_fast.sv" src/gb/cheat_loader.sv
vvp -n build/sim-cheats/tb_fast
python3 "$here/run_fixtures.py"
python3 "$here/run.py" "$here"/examples/*.cht "$here"/fixtures/*.cht
if [ -n "$CHT_DB" ]; then python3 "$here/run.py"; fi
iverilog -g2012 -o build/sim-cheats/tb_poker "$here/tb_poker.sv" src/gb/cheatcodes.sv src/gb/cheat_poker.sv
vvp -n build/sim-cheats/tb_poker
