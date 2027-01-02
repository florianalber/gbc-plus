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
Buttons: Y = Fast Forward, X = Rewind, Select + X = start or stop the macro, L + R = Load Last Memory. Buttons and the settings GBA Plus also
has (Fast Forward Mode and Speed, Picture Brightness, Fill Screen, Show Time, Protect Cartridge Save)
carry the same names and come in the same order as there.

| Setting | What it does | Options (default first) |
| --- | --- | --- |
| Reset Core | Starts the game again from the beginning. | |
| Load Last Memory | Play Cartridge (Copy ROM): loads the last Memory made for this cartridge, also after a restart. | |
| Fast Forward Mode | How the Y button works: fast forward runs while you hold Y, or Y switches it on and off. | Hold, Toggle |
| Fast Forward Speed | How fast the game runs on the Y button. 0.5x is slow motion. | 2x, 3x, 0.5x (Slow Motion) |
| Picture Brightness | Makes the picture darker than the Pocket's lowest brightness step, for playing in the dark. | 100%, 50%, 25%, 10%, 5% |
| Fill Screen | Stretches the picture over the whole TV while the Pocket sits in the Dock. Off keeps the shape of the Game Boy's screen there. | Off, On |
| Show Time | Small digits in the top left corner: the time of day, the time you have played since the core was started, or the total play time of the game. | Off, Clock, This Session, Total Play Time |
| Color Correction (GBC) | On shows softer colours, as the screen of a Game Boy Color does. Off shows the game's own colours. | Off, On |
| GB Game Colors (GBC) | Colours of Game Boy games: the ones the boot ROM picks, or the four colours of a palette file. | GBC, Palette File |
| Enable SGB (GB) | Super Game Boy: colours, borders and extra functions of the games made for it. Restarts the game. | off, on |
| Enable Border (GB) | Shows the Super Game Boy border around the picture. | on, off |
| Custom Palette (GB) | Shows the game in the four colours of a palette file instead of grey. | Auto, Off, Force |
| Margin | A smaller picture with a frame around it, as the screen of the original Game Boy has. | Off, White, Grey, Black, White + Grey, White + Black |
| Autofire | A held A or B is pressed and released again and again. | Off, A, B, A + B |
| Tilt Sensitivity % (GBC) | Tilt for Kirby Tilt 'n' Tumble from an EverDrive GBA PRO in the cartridge slot. 0 is off. | 0, up to 200 |
| Cheats | Applies the codes of a loaded cheat file, or switches them all off. | on, off |
| Cartridge Mode | Play Cartridge: Copy ROM copies the game into the Pocket first. Direct plays from the cartridge itself, for reproduction cartridges that save to flash. | Copy ROM, Direct (repro) |
| Protect Cartridge Save | Play Cartridge: the core never writes to the save of your cartridge. The game cannot save while it is on. | off, on |

The Pocket's menu cannot show explanations. The core's info text on the Pocket (`info.txt`) has the
same list with one line for each setting.

Notes:

* Fast forward and slow motion are silent.
* **Picture Brightness** scales the colours, so black stays as bright as the backlight makes it, dark
  scenes lose contrast and the battery lasts no longer.
* **Fill Screen** only changes the shape the Pocket's scaler draws the picture in; nothing is cut off.
  On the Pocket itself the picture fills the screen anyway, so the setting shows there only with a
  Super Game Boy border, which gets a little taller.
* **Show Time**: Clock is the time of day, taken from the Pocket when the core starts. This Session
  counts from the start of the core, up to 99:59. Total Play Time adds up all sessions of a game, up
  to 999 hours; it is kept in a 16-byte file next to the save, `/Saves/<gbc|gb>/common/<game>.time`.
  Play time stands still while the Pocket's menu is open. With Play Cartridge there is no such file:
  the total starts at zero with every start. With a margin or a border the digits sit in it.
* **GB Game Colors** (GBC): Palette File shows Game Boy games in the four colours of a `.gbp` file
  (data slot **Palette**, the file is remembered; without one the green of the original Game Boy).
* **Margin** puts a border around the picture (20 pixels left and right, 18 above and below); the
  picture is shown at 8x instead of 10x. In the two-colour options a white line of one pixel runs
  next to the picture. For Game Boy games the colours are shades of the palette. A Super Game Boy
  border takes its place. The margin comes from
  [GrouchoGlasses42/openfpga-GBC](https://github.com/GrouchoGlasses42/openfpga-GBC), the idea from
  u/blickblocks.
* **Autofire** presses and releases a held button every second frame of the game (15 times a second
  at normal speed).
* **Show Time** follows GBA Plus; the idea of the three displays comes from BitBird GBA by kewalker.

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

### Macros
Select + X plays a button sequence you wrote yourself, for example a soft reset up to an encounter.
Select + X again stops it, and so do rewind and **Reset Core**. While it plays, the buttons of the
game are the macro's and your own are ignored. The macro player comes from GBA Plus.

Write the sequence as text on the converter page `tools/macro/index.html` (open it in a browser),
and copy the `macro.bin` it gives you to `/Assets/gbc/florianalber.GBCPlus/` (for GB Plus to
`/Assets/gb/florianalber.GBPlus/`). The data slot **Macro** in the menu loads another file while
the game runs. One line is one step:

```
ABSE 300   # soft reset (A+B+Start+Select), then wait 300 frames
A 120      # tap A, wait 120 frames
?63        # wait a random 0 to 63 frames, so the result is not the same every time
*^ 30      # hold up for 30 frames
```

`S` is Start, `E` Select, `^ V < >` the D-pad. Waits count frames of the game (60 are a second), so
a macro keeps its timing in fast forward and slow motion. A tap lasts 4 frames, a file holds up to
255 steps. The times in `tools/macro/encounter-crystal.txt` are estimates: adjust them to your
game. A `macro.bin` made for GBA Plus plays here too; L and R in it do nothing.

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

A Game Boy cartridge left in the slot is held in reset while a game runs from the SD card, and the
core leaves the slot's pins at rest. Only a game with rumble talks to the slot then, for a rumble
cartridge, and in a way a Game Boy cartridge does not take as a write to its mapper or its save
(after Jello's pull request 102 for openfpga-GBC). With Play Cartridge the core sends no rumble
commands of its own: a cartridge with a motor is driven by its game.

### Link cable
While the game exchanges data with another console, and for about a second after, fast forward,
slow motion and rewind are off, as in GBA Plus. Rewind stops the core for a few milliseconds four
times a second to take its snapshot, and a byte the other console sends in that time would be lost.
A game played alone never notices.

### Always on and buttons
Always on, without a setting: Rewind, rumble, the copy of a cartridge's save to the SD card, and a quick start: the boot ROM runs silently at full speed behind a black screen, so the game appears after about half a second instead of after the logo. It still sets the colours for Game Boy games on the GBC.

While Fast Forward, slow motion or rewind is on, a small icon shows in the top right corner:
two arrows for 2x and three for 3x with a running light, a hollow one for 0.5x, orange arrows back
for rewind. The rewind arrows empty as the 15 seconds run out, and the picture gets the lines of a
tape. An arrow with an M shows while a macro plays, a lock when Y or X is held off by a link
partner or a saving cartridge. A game from a ROM file starts with "GBC+" or "GB+" in the bottom
right corner for two seconds.
With Play Cartridge, a loading screen shows a pixel cartridge that fills up as the ROM is copied,
the game's title and the percentage; "SAVE > SD" while the save goes to the SD card. The cartridge
has one of six colours, chosen by the title.

## Features

### Supported
* Real-Time Clock
* Original Gameboy display modes
* Super Gameboy Emulation
* Custom Borders (SGB)
* Margin around the picture
* Picture darker than the Pocket's lowest backlight step ("Picture Brightness")
* Picture stretched over the whole TV in the Dock ("Fill Screen")
* Clock, session time and total play time in the picture ("Show Time")
* Custom Palettes (`.gbp` files, in both cores)
* Save States and Sleep
* External Cartridges (ROM copied to memory, save RAM live on the cartridge, backup on the SD card at every start: eight recent ones and eight that last about half a year)
* Fast forward 2x/3x, slow motion 0.5x, rewind
* Memories of a cartridge kept over a restart ("Load Last Memory")
* Cheats (Game Genie, GameShark), also with Cheat Manager, autofire
* Macros: Select + X plays a button sequence from a file
* Link cable, with the fast mode of the Game Boy Color (GBC)
* Tilt for MBC7 games, also from the sensor of an EverDrive GBA PRO in the slot (GBC), Super Game Boy extra buttons (GB)

### Not supported
* Infrared, Game Boy Printer
* GBA enhancements of GBC games (fixed off: they brighten the colours for the GBA screen, which looks pale on the Pocket)
