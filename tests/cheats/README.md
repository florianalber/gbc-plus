# Cheat engine tests

`run.sh` checks the cheat engine in `src/gb/` (cheat_loader.sv, cheatcodes.sv, cheat_poker.sv):
the Game Genie decoder, the code store, hand-made parser traps (`fixtures/`), the parser against
the Python reference model (`chtparse.py`) on the example files, and the GameShark poker.

The engine, the test benches except `tb_poker.sv`, the Python models and the fixtures come from
[kroy-the-rabbit/openfpga-GBC-cheats](https://github.com/kroy-the-rabbit/openfpga-GBC-cheats)
(GPL-3.0-or-later). The files in `examples/` are cheat files of the
[libretro database](https://github.com/libretro/libretro-database) (CC-BY-SA-4.0), as shipped there.

`CHT_DB=<directory of .cht files> tests/cheats/run.sh` also cross-checks a whole database.
