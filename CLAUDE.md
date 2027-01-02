# GBC Plus / GB Plus
Game Boy Color and Game Boy cores for the Analogue Pocket (openFPGA), a fork of budude2/openfpga-GBC. Both are built from one source; the macro `isgbc` in `src/core/core_top.sv` selects the core. The default branch is `master`.

# Commands
- Test tools: `sudo apt-get install -y ghdl iverilog python3-pil` (and node for `tests/macro`)
- Tests: `for t in rewind cart slot mirror overlay video speed link cheats tilt playtime menu ram macro; do tests/$t/run.sh || break; done` (`rewind`, `cart`, `video` and `overlay` take several minutes; they can run in parallel)
- Build: push the branch. The `Build` workflow compiles both cores with Quartus and uploads `package-gbc` and `package-gb`. It starts only for changes under `src`, `pkg`, `scripts`, `tests` or in `build.yml`

# Working rules
- Run Quartus builds and seed sweeps on GitHub Actions.
- Merge a pull request without asking once its build is green. Pull requests marked as measurement or "do not merge" stay unmerged.
- Publish a release only when the owner asks for it. First set the same version in both `core.json` files and add a `## vX.Y.Z` section to `CHANGELOG.md`; the `Release` workflow (from `master`) checks both. Until then, changes go under `## Unreleased`.
- Never describe something as tested on a Pocket unless the owner reported that test.
- Post nothing (issues, pull requests, comments) in upstream repositories unless the owner asks. Name the source in README, changelog and commit when taking code from another fork.
- Use the `verify` skill before finishing a change in behaviour.

# Conventions
- Buttons and the names of shared menu entries match GBA Plus (Y fast forward, X rewind). Features may differ.
- Do not propose infrared, the Game Boy Printer, "Enable GBA" or frame blending; the owner dropped them.
- List options in `interact.json` should use the values 0, 1, 2 in menu order, so that `defaultval` means the same as a value and as a position.
- New settings get an address of their own in `interact.json` and `src/core/core_top.sv`. 0xF0000000 to 0xF7000000 and 0xF9000000 to 0xFD000000 are taken, 0xF8000000 is the command bridge.
- The menus are nearly full: the Pocket shows 16 entries, and 20 together with the data slots a user can load. GBC Plus has 15 and 19, GB Plus 15 and 20. `tests/menu` checks this, and that menu, `video.json`, `data.json`, `info.txt` and `core_top.sv` agree. A new setting needs a line in both `info.txt` files.

# Pitfalls
- The fitter seed of each core is in the matrix of `.github/workflows/build.yml` and overrides `src/ap_core.qsf`. If one core misses timing, change only that core's seed after trying several on a `build/` branch.
- RAM blocks run out before ALMs. The `Build` workflow fails above `ram_max` in its matrix, and its log lists the blocks of every memory (`scripts/ram_blocks.py`). Quartus cuts a memory into slices of 8,192 words, where a block holds one bit of a word; `max_depth` on the memory chooses a smaller slice (`vbuffer` in `src/gb/lcd.v`: 36 blocks instead of 60). Memory that only one of the two cores uses is sized by `isgbc`.
- Quartus can build a small memory from flip-flops without a message, even with `ramstyle`: four memories of 64 bytes in a generate loop of `cheat_file.sv` cost 2,048 flip-flops until each became a module of its own. Look for a new memory in the build log under "RAM blocks of each memory" and add it to the step "Memories in LUT RAM". A LUT RAM read without a clock must not be asked for a word in the clock after that word was written.
- Quartus treats a register as constant if it is only ever set and its start value stands only in the port declaration (`output reg x = 1'b0`), and removes the logic behind it. Simulation does not show this. Clear such registers explicitly.
- The slot has power also for a game from the SD card, so any cartridge can be in it then. Its pins are driven only in `src/gb/cart_slot.sv`; `tests/slot` checks what a cartridge sees of a change there.
- Do not change cartridge bus timing by guesswork: two such attempts did not make a reproduction cartridge save and were taken back. Measure first; `tests/probe` holds the measuring ROM.
