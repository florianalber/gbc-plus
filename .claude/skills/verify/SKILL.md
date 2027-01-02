---
name: verify
description: "Checks changes to GBC Plus and GB Plus with the unit tests, the Quartus build of both cores and test packages, and tries to break them. Use before finishing any change in behaviour, not for changes to documentation or tests only."
user-invocable: true
---

The cores cannot run here. Simulation and the build are checked here, the Pocket only by the owner. Never publish a release to test something.

1. Run the tests of the changed area, then all of `tests/*/run.sh` (rewind, cart, slot, mirror, overlay, video, speed, link, cheats, tilt, playtime, menu, ram, macro). `rewind`, `cart`, `video` and `overlay` take several minutes, so run them in parallel.
2. Try to break the change in simulation, for both cores: 0.5x, 2x and 3x, rewind, a reset in the middle, a Super Game Boy border, a cartridge in "Copy ROM" and in "Direct". Add a test that fails without the change.
3. Push the branch and wait for the `Build` workflow. Both cores must meet timing. If only timing fails, try other seeds for that core before changing RTL.
4. Core flow that must always work: a ROM starts, its save loads and is written, Memories load, fast forward and rewind work, a cartridge starts and keeps its save. Name the steps of it that the change could affect.
5. If a test on the Pocket could damage the save on a cartridge, say so before the test steps.
6. Report what ran and what it showed (slack, ALMs, RAM blocks), the link to the packages, short test steps for the Pocket, and what is untested. On a failure, quote the error.
