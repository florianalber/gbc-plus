# GBC Plus / GB Plus for Analogue Pocket
Fork of [budude2/openfpga-GBC](https://github.com/budude2/openfpga-GBC), the Pocket port of the
[MiSTer Gameboy core](https://github.com/MiSTer-devel/Gameboy_MiSTer). Two cores come from one source:
GBC Plus (`florianalber.GBCPlus`) and GB Plus (`florianalber.GBPlus`). They install next to budude2's
cores and do not replace them.

## Installation
To install the core, copy the `Assets`, `Cores`, and `Platforms` folders over to the root of your SD card. Please note that Finder on macOS automatically _replaces_ folders, rather than merging them like Windows does, so you have to manually merge the folders.

No BIOS file is needed: both cores carry the open boot ROMs of the MiSTer core (adapted from
[SameBoy](https://github.com/LIJI32/SameBoy), MIT, see `src/BootROMs/LICENSE.txt`). A BIOS of your own
replaces them if it is on the SD card: the GBC BIOS in `/Assets/gbc/common` named "gbc_bios.bin",
the GB BIOS in `/Assets/gb/common` named "gb_bios.bin", the SGB BIOS in `/Assets/gb/common` named "sgb_boot.bin".


## Usage
ROMs should be placed in `/Assets/gbc/common`, and `/Assets/gb/common`

## Controls and settings
The menu follows GBA Plus: same names, same order.

* **Fast Forward Mode**: Hold (default) or Toggle.
* **Fast Forward Speed**: 0.5x (Slow Motion), 2x (default) or 3x. Fast forward and slow motion are silent.
* **Color Correction** (GBC): Off (default) shows the game's own colours.
* **Enable SGB**, **Enable Border**, **Custom Palette** (GB).
* **Cartridge Mode**: Copy ROM (default) or Direct (repro).
* **Protect Cartridge Save**: no writes reach the cartridge's save RAM.
* **Load Last Memory** (Play Cartridge, Copy ROM): loads the last Memory made for this cartridge.

The Pocket keeps Memories made with a physical cartridge only until the core is closed. So every
Memory made during Play Cartridge (from the menu, by the Pocket's quick save, or by Sleep) also goes into a file of the core's own,
`/Saves/<gbc|gb>/common/m_<title>_<checksum>.sta` (or the core's folder if the Pocket refuses
`common`), one per cartridge, overwritten by the next one. "Load Last Memory" in the menu, or
L+R pressed together, brings it back after a restart (the Pocket's own quick load has nothing to
send then). Like every Memory on a cartridge, it does not change the cartridge's own save RAM.

The cartridge slot has power also when a ROM runs from the SD card, as before budude2's 1.4.0: a rumble
cartridge works, and so does a link cable that needs 5 V (Game Boy Color cable).

Always on, without a setting: Rewind, rumble, the copy of a cartridge's save to the SD card, and a quick start: the boot ROM runs silently at full speed behind a black screen, so the game appears after about half a second instead of after the logo. It still sets the colours for Game Boy games on the GBC.

Buttons: Y = Fast Forward, X = Rewind, as in GBA Plus.

While Fast Forward, slow motion or rewind is on, a small icon shows in the top right corner:
two arrows for 2x, three for 3x, a hollow one for 0.5x, orange arrows back for rewind.
With Play Cartridge, a loading screen shows a pixel cartridge that fills up as the ROM is copied,
the game's title and the percentage; "SAVE > SD" while the save goes to the SD card.

## Features

### Supported
* Real-Time Clock
* Fastforward
* Original Gameboy display modes
* Super Gameboy Emulation
* Custom Borders (SGB)
* Custom Palettes (SGB)
* Save States and Sleep
* External Cartridges (ROM copied to memory, save RAM live on the cartridge, backup on the SD card)
* Fast forward 2x/3x, slow motion 0.5x, rewind
* Memories of a cartridge kept over a restart ("Load Last Memory")

### Not supported
* Infrared, Game Boy Printer
* GBA enhancements of GBC games (fixed off: they brighten the colours for the GBA screen, which looks pale on the Pocket)
