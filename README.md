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
* **Picture Brightness**: 100% (default), 50%, 25%, 10% or 5%. Makes the picture darker than the Pocket's
  lowest backlight step. It scales the colours, so black stays as bright as the backlight makes it, dark
  scenes lose contrast and the battery lasts no longer.
* **Color Correction** (GBC): Off (default) shows the game's own colours.
* **Enable SGB**, **Enable Border**, **Custom Palette** (GB).
* **Cartridge Mode**: Copy ROM (default) or Direct (repro).
* **Protect Cartridge Save**: no writes reach the cartridge's save RAM.
* **Load Last Memory** (Play Cartridge, Copy ROM): loads the last Memory made for this cartridge.
* **GB Game Colors** (GBC): GBC (default) keeps the colours the boot ROM picks for a Game Boy game;
  Palette File shows Game Boy games in the four colours of a `.gbp` file (data slot **Palette**, the
  file is remembered; without one the green of the original Game Boy).
* **Margin**: Off (default), White, Grey, Black, White + Grey or White + Black. Puts a border around the
  picture (20 pixels left and right, 18 above and below), as the screen of the original Game Boy has;
  the picture is shown at 8x instead of 10x. In the two-colour options a white line of one pixel runs
  next to the picture. For Game Boy games the colours are shades of the palette. A Super Game Boy
  border takes its place. The margin comes from
  [GrouchoGlasses42/openfpga-GBC](https://github.com/GrouchoGlasses42/openfpga-GBC), the idea from
  u/blickblocks.
* **Autofire**: Off (default), A, B or A + B. A held button is pressed and released every second
  frame of the game (15 times a second at normal speed).
* **Cheats**: on (default) applies the codes of a loaded cheat file, off switches them all off.

### Cheats
Game Genie and GameShark codes from libretro `.cht` files. Put the file next to the ROM and name it
after the whole ROM file name plus `.cht`, for example `Zelda.gbc.cht`. A file of Cheat
Manager for the same game (below) goes first. With a cartridge (or for any
other file), pick it in the menu with the data slot **Cheats**; that has to be done again after a
restart. Every cheat whose `cheatN_enable` is `true` (or that has no `_enable` line) is on; files
from the libretro database list everything as `false`, so set the ones you want to `true`.
Up to 32 codes can be on.

To switch cheats on the Pocket itself, install
[Cheat Manager](https://github.com/GuardianSoul/openfpga-CheatManager) and run the plugin
[Update Cheat Files](https://github.com/GuardianSoul/openfpga-CheatManager-plugin) in Pocket Sync or
pupdate. Then switch cheats on in Cheat Manager and start the game. The files are in
`Assets/cheats/common/gbc` (`gb` for GB Plus), named after the ROM without its extension
(`Zelda.cht` for `Zelda.gbc`). In these files a cheat without an `_enable` line is off. The plugin moves your own `.cht` files from next to the ROMs there.

```
cheat0_desc = "Infinite Hearts"
cheat0_code = "010CAAC6"
cheat0_enable = true
```

Game Genie codes check their compare byte and do nothing on another version of the game. GameShark
codes are written into the game's RAM every frame and do not check anything: a code for another
version can damage the save, on a cartridge too. The cheat engine comes from
[kroy-the-rabbit/openfpga-GBC-cheats](https://github.com/kroy-the-rabbit/openfpga-GBC-cheats).

### Tilt (Kirby Tilt 'n' Tumble)
For MBC7 games from the SD card, the left stick of a docked controller with analog sticks tilts the
game; otherwise the D-pad does (smoothly, full tilt after about 0.2 s). A real Kirby Tilt 'n' Tumble
cartridge uses its own sensor.

With an EverDrive GBA PRO in the cartridge slot, its tilt sensor can be used instead: tilt the Pocket. For this,
put `pocketsensor.gba` from [PocketSensor](https://github.com/GrouchoGlasses42/PocketSensor) in the root of the
EverDrive's microSD card, start the game from the Pocket's SD card and raise **Tilt Sensitivity %** (GBC) from
0, which is off and the default; 100 is like the original cartridge, 200 is the most. With a docked controller
the sensor is not used: the stick or the D-pad tilts, as above.

Leave the setting at 0 unless an EverDrive GBA PRO is in the slot. The core cannot tell what is in the slot:
while the setting is on, it talks to the slot as to a GBA cartridge for about 90 seconds after an MBC7 game
starts, and a Game Boy cartridge is not made for that.

### Super Game Boy extra buttons (GB)
With **Enable SGB** on, a game that asks the Super Game Boy for several joypads and has no second
controller gets X, Y, L, R as A, B, Left, Right of joypad 2, as the SNES does for the
[Super Awakening](https://github.com/GoodLuckTrying/super-awakening) hack of Link's Awakening. During
that, X, Y and L+R do not rewind, fast forward or load a Memory.

### Cartridge slot and Memories
The Pocket keeps Memories made with a physical cartridge only until the core is closed. So every
Memory made during Play Cartridge (from the menu, by the Pocket's quick save, or by Sleep) also goes into a file of the core's own,
`/Saves/<gbc|gb>/common/m_<title>_<checksum>.sta` (or the core's folder if the Pocket refuses
`common`), one per cartridge, overwritten by the next one. "Load Last Memory" in the menu, or
L+R pressed together, brings it back after a restart (the Pocket's own quick load has nothing to
send then). Like every Memory on a cartridge, it does not change the cartridge's own save RAM.

The cartridge slot has power also when a ROM runs from the SD card, as before budude2's 1.4.0: a rumble
cartridge works, and so does a link cable that needs 5 V (Game Boy Color cable).

### Always on and buttons
Always on, without a setting: Rewind, rumble, the copy of a cartridge's save to the SD card, and a quick start: the boot ROM runs silently at full speed behind a black screen, so the game appears after about half a second instead of after the logo. It still sets the colours for Game Boy games on the GBC.

Buttons: Y = Fast Forward, X = Rewind, as in GBA Plus.

While Fast Forward, slow motion or rewind is on, a small icon shows in the top right corner:
two arrows for 2x, three for 3x, a hollow one for 0.5x, orange arrows back for rewind.
With Play Cartridge, a loading screen shows a pixel cartridge that fills up as the ROM is copied,
the game's title and the percentage; "SAVE > SD" while the save goes to the SD card.

## Features

### Supported
* Real-Time Clock
* Original Gameboy display modes
* Super Gameboy Emulation
* Custom Borders (SGB)
* Margin around the picture
* Picture darker than the Pocket's lowest backlight step ("Picture Brightness")
* Custom Palettes (`.gbp` files, in both cores)
* Save States and Sleep
* External Cartridges (ROM copied to memory, save RAM live on the cartridge, backup on the SD card at every start: eight recent ones and eight that last about half a year)
* Fast forward 2x/3x, slow motion 0.5x, rewind
* Memories of a cartridge kept over a restart ("Load Last Memory")
* Cheats (Game Genie, GameShark), also with Cheat Manager, autofire
* Link cable, with the fast mode of the Game Boy Color (GBC)
* Tilt for MBC7 games, also from the sensor of an EverDrive GBA PRO in the slot (GBC), Super Game Boy extra buttons (GB)

### Not supported
* Infrared, Game Boy Printer
* GBA enhancements of GBC games (fixed off: they brighten the colours for the GBA screen, which looks pale on the Pocket)
