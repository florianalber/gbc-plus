# Pocket simulator

Runs the cores on a PC, without a Pocket: `core_top` as it goes into the FPGA, the memory
chips around it as models, and a test bench that does what the Pocket's firmware does on the
bridge. No screen: a scenario presses buttons and takes screenshots.

    sim/run.py sim/tests/link/scenario.json      # the link core, two test ROMs
    sim/run.py sim/tests/acid2/scenario.json     # the Game Boy Color core, cgb-acid2

Needs `verilator` (5.x), `ghdl`, `g++`, zlib and Python 3 (Ubuntu 24.04: `apt install
verilator ghdl zlib1g-dev`). The first run builds the simulator (about half a minute). Output
goes to `sim/out/<scenario>/`: screenshots (`name.png` is the picture on the Pocket's video
pins, `name_gb1.png` and `name_gb2.png` come straight from each Game Boy's LCD stream),
`sound.wav`, `link.log` (every byte that went over the link cable), the saves read back the
way the Pocket does it, `sim.log` and `summary.md`. The workflow `Simulate` runs both
scenarios on every push.

## What a scenario is

A JSON file: which core, which file goes into which data slot, settings, and steps (wait,
press, hold, release, shot). `run.py` reads `data.json` and `interact.json` of the core's
package, so the simulator loads and writes what the Pocket would. The format is described at
the top of `run.py`. Your own games work the same way: name the ROM (and a save) under
`slots`. They are not part of this repository, and neither is the Game Boy Color BIOS: the
simulator starts games with a boot ROM of its own (`make_bootrom.py`, no logo), a real one
can be given with `--bios`.

## Speed

Slow, because every flip-flop is computed on every clock edge: on a 4 core cloud machine
about 80 s per second of Game Boy time for the single core and 120 s for the link core. More
threads make it slower. Good for the start of a game and scenes of a few seconds, not for
playing.

## What is real and what is a model

Real: everything below `core_top` (`src/core`, `src/gb`), including the bridge command
handler. The VHDL parts (CPU, sound, speed control, savestates) are turned into Verilog net
lists by GHDL, `build.sh` says which three lines it has to patch for that.

Models (`sim/models`, `sim_top.sv`, `sim_main.cpp`):

- SDRAM and both PSRAM chips: they follow the command order and the PSRAM's 70 ns access time,
  not nanoseconds on the pins. Timing closure stays a job for Quartus and the device.
- Block RAM, the dual clock FIFOs and the PLL. The FIFOs behave like Intel's when they are
  read empty or written full without checking, because the core depends on it (see below).
- The Pocket: boot sequence as in Analogue's "Core Boot Process" (status, cartridge notify,
  data slots with their table, all complete, RTC, ready to run, interact values, reset exit),
  buttons, the read back of the saves at the end. One bridge access every 150 cycles of
  clk_74a by default.
- Left out: the I2S sound serialiser (the WAV file takes the core's samples), the cartridge
  port (pulled up), the real BIOS.

## Things the simulator showed

- At the shortest spacing Analogue documents for the bridge (88 cycles of clk_74a per word)
  the FIFO of `data_loader` overflows and ROM bytes are lost: with `WRITE_MEM_CLOCK_DELAY` 20
  it needs about 97 cycles per word. The Pocket evidently is slower than that in practice.
  `--gap 88` shows it.
- `data_unloader` (reading a save back) asks its FIFO for the second word before it is there.
  That works on the FPGA only because an unguarded Intel FIFO then runs through its old words
  until the read pointer meets the write pointer again.
- The video output pauses while a game has the LCD switched off, so a "frame" in a scenario
  is a fixed 16.74 ms and not a `video_vs`.
