# Changelog

GBC Plus (`florianalber.GBCPlus`) and GB Plus (`florianalber.GBPlus`) are built from one source.

## Unreleased

Not yet tested on a Pocket: everything in this section.

### Both cores
- **Icons that move.** The speed icon slides in from the edge and leaves its shadow for a moment when it goes. At 2x and 3x a light in the core's colour runs through the arrows, and at 0.5x the hollow arrow fills and empties slowly.
- **Rewind you can see.** While you rewind, the picture has the lines of a tape and a darker band that climbs. The two orange arrows show how much of the 15 seconds is left: they empty from the top and blink when you have reached the end.
- **Macro and lock.** An arrow with an M shows while a macro plays. A lock shows when Y or X does nothing, because a link partner is there or a cartridge is saving.
- **Show Time** has a box with round corners, and the colon of Clock blinks.
- **"GBC+"** or **"GB+"** stands in the bottom right corner for two seconds when a game starts from a ROM file.
- **Loading screen of Play Cartridge.** The cartridge has one of six colours, chosen by the game's title, and a gleam runs over it when the copy is done.
- One RAM block more in each core (248 in GBC Plus, 231 in GB Plus): the icons are a small picture memory now instead of logic.
- **A cartridge left in the slot while a game runs from the SD card** is now held in reset, and the slot's pins rest as in a core that does not use the slot. Since the slot got its power back for ROMs from the SD card (v1.0.0), the cartridge was out of reset there, and a game with rumble pulled its write line low while most of the address and the data were not driven. In simulation that changed mapper registers and, with noise on the lines nobody drove, bytes of a save; what those lines carry on a Pocket is not known. The rest state and the reset are from Jello's pull request 102 for openfpga-GBC.
- **Rumble commands** for a rumble cartridge now carry a whole address, one that a Game Boy cartridge takes neither as a mapper register nor as its save, and the bit stands 9 clocks before the write pulse in every command instead of 1.
- **Play Cartridge with a game that rumbles:** the core no longer adds write pulses of its own between the game's accesses. They reached the cartridge as writes to its mapper registers without data. The game still switches the motor of its cartridge itself.

## v1.6.0

Not yet tested on a Pocket: the link hold, which takes a second console and a link cable.

### Both cores
- **Show Time** (Off, Clock, This Session, Total Play Time): small digits in the top left corner of the picture, as in GBA Plus. Clock is the time of day, This Session the time since the core was started, Total Play Time the sum of all sessions of a game. The total is kept in a 16-byte file next to the save, `/Saves/<gbc|gb>/common/<game>.time`, for games from a ROM file; with Play Cartridge it starts at zero with every start. The idea of the three displays comes from BitBird GBA by kewalker.
- **Fill Screen** (Off, On): stretches the picture over the whole TV (16:9) while the Pocket sits in the Dock, as in GBA Plus. On the Pocket itself the picture fills the screen already; only a Super Game Boy border gets a little taller.
- The core's info text on the Pocket now explains every setting in one line, and the README lists what each setting does.
- **Macros**, as in GBA Plus: Select + X plays a button sequence from the file `macro.bin`, for example a soft reset up to an encounter; Select + X again, rewind or Reset Core stop it. The sequence is written as text on the converter page `tools/macro/index.html`. The file goes to `/Assets/gbc/florianalber.GBCPlus/` or `/Assets/gb/florianalber.GBPlus/`; the data slot **Macro** in the menu loads another one. A file made for GBA Plus plays too.
- **Link hold**, as in GBA Plus: while the game exchanges data over the link cable, and for about a second after, fast forward, slow motion and rewind are off. A rewind snapshot stops the core for a few milliseconds, and a byte sent by a console that gives the clock was lost if it fell into such a stop.
- The cores take fewer of the FPGA's 308 RAM blocks, which leaves room for features; what they do is unchanged. The picture buffer takes 36 blocks instead of 60. Memories keep their format.
- The cores take less of the FPGA's logic: the search for Cheat Manager's file keeps the path in four small memories, which were built from 2,048 flip-flops and are LUT RAM now. What it does is unchanged.

### GBC Plus
- 247 RAM blocks instead of 283: the memory of the Super Game Boy border, which only GB Plus offers, is no longer built into it.

### GB Plus
- The menu no longer offers **SGB BIOS**; its place went to **Macro**, since the Pocket's menu is full. A `sgb_boot.bin` in `/Assets/gb/common` is still loaded at the start, as `gb_bios.bin` is.
- 230 RAM blocks instead of 285: of the Game Boy Color's 32 KiB of work RAM and two banks of video RAM it now has the 8 KiB and the one bank of a Game Boy. It never used the rest.

## v1.5.0

### Both cores
- Cartridge save backup: besides the eight recent copies (`..._0.sav` to `..._7.sav`, used up after about six days of play) there are now eight long lived ones (`..._L0.sav` to `..._L7.sav`), one per 24 days. If the battery of a cartridge dies, the save from before stays on the SD card for about half a year.
- An erased cartridge save (every byte the same) is no longer backed up, so it cannot replace a good copy.

### GBC Plus
- Tilt for Kirby Tilt 'n' Tumble from the sensor of an EverDrive GBA PRO in the cartridge slot, with the setting "Tilt Sensitivity %": 0 is off and the default, 100 is like the original cartridge. Switch it on only with an EverDrive GBA PRO in the slot. With a docked controller the stick and the D-pad tilt as before. Needs `pocketsensor.gba` on the EverDrive's microSD card. From GrouchoGlasses42 ([PocketSensor](https://github.com/GrouchoGlasses42/PocketSensor)).
- Fixed tilt to the left and up with the D-pad or the stick: it lost its sign and counted as a strong tilt to the right or down.

## v1.4.0

### Both cores
- Picture Brightness (100%, 50%, 25%, 10%, 5%): makes the picture darker than the Pocket's lowest backlight step. It scales the colours, so black does not get darker and dark scenes lose contrast.

## v1.3.0

### Both cores
- Link cable: the incoming clock and data lines are now synchronized to the core's clock. From RndMnkIII's pull request 101 for openfpga-GBC.
- Cheat Manager: its file in `Assets/cheats` now goes before a cheat file next to the ROM, so switching a cheat always has an effect.
- Cheat Manager: a cheat without an `_enable` line is off in its files, as Cheat Manager shows it. In a file next to the ROM or picked in the menu it stays on.

### GBC Plus
- Link cable: the fast transfer mode of the Game Boy Color (SC bit 1, 32 times the normal speed) now works. Until now games that use it transferred at the slow speed. Also from pull request 101.

## v1.2.0

### Both cores
- [Cheat Manager](https://github.com/GuardianSoul/openfpga-CheatManager) by GuardianSoul: switch cheats on and off on the Pocket. If there is no cheat file next to the ROM, the core opens the one in `Assets/cheats/common/gbc` (`gb` for GB Plus).
- Cheats that are off no longer count towards the 32 codes, so long lists work too.
- Fixed: the core discarded a cheat file next to the ROM while it was starting; only a file picked in the menu worked.
- Fixed: picking another cheat file while playing did not reliably clear the codes of the one before.
- Fixed: `_enable = "false"` in quotes counted as on.
- Margin: a border around the picture, as the screen of the original Game Boy has: White, Grey, Black, White + Grey, White + Black. The picture is then shown at 8x instead of 10x. Off by default. Made by GrouchoGlasses42 (openfpga-GBC fork), after an idea by u/blickblocks.

## v1.1.0

### Both cores
- Cheats: Game Genie and GameShark codes from libretro `.cht` files, up to 32 codes. Name the file after the ROM plus `.cht` (`Zelda.gbc.cht`) or pick it in the menu, also for a cartridge. The engine comes from kroy-the-rabbit's openfpga-GBC-cheats.
- Autofire for A, B or both.
- Tilt for Kirby Tilt 'n' Tumble (MBC7) from the SD card, with the analog stick of a docked controller or the D-pad.

### GBC Plus
- Game Boy games can use a palette file (`.gbp`): menu "GB Game Colors", then pick the file under "Palette". The file is remembered.

### GB Plus
- The palette file is remembered after a restart (budude2 issue 70).
- Super Game Boy extra buttons X, Y, L, R for games that read them through joypad 2 (Super Awakening).

## v1.0.0

First release. Based on budude2's openfpga-GBC 1.4.0 (port of the MiSTer Gameboy core).

### Speed
- Fast forward at a fixed 2x or 3x and slow motion at 0.5x, silent, on Y (hold or toggle).
- Rewind on X, also while playing a cartridge.
- Quick start: the boot ROM runs silently at full speed, the game appears after about half a second.
- A small icon in the top right corner shows fast forward, slow motion and rewind.

### Cartridges (Play Cartridge)
- The ROM is copied into memory, the save RAM stays live on the cartridge.
- Loading screen with a cartridge that fills up, the game's title and the percentage.
- Copy of the cartridge's save on the SD card.
- Memories made with a cartridge are kept over a restart: "Load Last Memory" in the menu or L+R.
- Sleep and wake work with a cartridge.
- Setting "Cartridge Mode": Direct for reproduction cartridges that save to flash.
- Setting "Protect Cartridge Save".

### Other
- No BIOS file needed: open boot ROMs built in (SameBoy, MIT). A BIOS on the SD card still replaces them.
- The cartridge slot has power also for ROMs from the SD card again: rumble cartridges and the 5 V link cable work (broken since budude2 1.4.0).
- SGB: no wrong colours while an attribute file is still being written (from the MiSTer core).
- No tear line left after fast forward, slow motion, rewind or a Memory load (from GrouchoGlasses42's fork).
- No flicker in the dock during fast forward (from nyberg333's fork).
- Audio: channels muted with an inaudible high tone no longer hiss (Final Fantasy Adventure, Card Hero; from GrouchoGlasses42's fork); no pops when a channel switches on or off.
- MBC7 (Kirby Tilt 'n' Tumble): the first EEPROM read after a write is correct, the ball no longer rolls to one side (from TomJinW's fork).
- Menu trimmed to match GBA Plus; GBA enhancements of GBC games fixed off (pale on the Pocket).
- Installs next to budude2's cores with its own core IDs.
