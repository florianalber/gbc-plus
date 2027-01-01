#!/usr/bin/env python3
"""Check the package files of both cores against each other and against core_top.sv.

The Pocket reads the menu, the picture sizes and the data slots from JSON files, the core
decodes them in Verilog, and nothing but this check ties the two together:

  interact.json  every entry has a register in core_top.sv and the other way round; names
                 fit the Pocket's menu; lists count 0, 1, 2 in menu order and fit their
                 register; entries both cores have are the same in both
  video.json     the scaler slots scaler_slot.sv names are the pictures the core draws, and
                 every one of them has its "Fill Screen" twin
  data.json      the slot "Play Time" sits where core_top.sv tells the Pocket its size, and at
                 the bridge address the play clock listens to
                 the slot "Macro" is the file the macro player takes: its bridge address, and
                 its id is the one core_top.sv does not take for a game being loaded
  info.txt       one line for each setting, within what the Pocket shows
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CORES = {
    "gbc": (1, ROOT / "pkg/gbc/Cores/florianalber.GBCPlus"),
    "gb": (0, ROOT / "pkg/gb/Cores/florianalber.GBPlus"),
}

# Limits of the Pocket (Analogue's documentation of interact.json, video.json and info.txt)
MAX_ENTRIES = 16          # menu entries from interact.json
MAX_MENU = 20             # those plus the data slots the user can load from the menu
MAX_NAME = 23             # characters of an entry or option
MAX_OPTIONS = 16
MAX_SCALER_MODES = 8
MAX_INFO_LINES = 32

errors: list[str] = []


def fail(message: str) -> None:
    errors.append(message)


def number(value) -> int:
    return int(value, 0) if isinstance(value, str) else int(value)


def ternary(text: str, isgbc: int) -> str:
    """Resolve "`isgbc ? a : b" (or the parameter ISGBC) the way the build does for one core."""
    match = re.fullmatch(r"\s*(?:`isgbc|ISGBC)\s*\?\s*(.+?)\s*:\s*(.+?)\s*", text)
    return (match.group(1) if isgbc else match.group(2)) if match else text.strip()


def sv_number(text: str) -> int:
    match = re.fullmatch(r"(?:\d+)?'([dhb])([0-9A-Fa-f_]+)|(\d+)", text.strip())
    if not match:
        raise ValueError(f"not a number: {text!r}")
    if match.group(3):
        return int(match.group(3))
    return int(match.group(2).replace("_", ""), {"d": 10, "h": 16, "b": 2}[match.group(1)])


def registers(top: str) -> dict[int, int | None]:
    """Bridge addresses core_top.sv takes settings at, with the width of the register."""
    block = top[top.index("if(bridge_wr) begin"):]
    block = block[:block.index("endcase")]
    found: dict[int, int | None] = {}
    for line in block.splitlines():
        match = re.match(r"\s*32'h([0-9A-F]{8}):\s*begin(.*)", line)
        if not match:
            continue
        width = None
        part = re.search(r"<=\s*bridge_wr_data\[(\d+)(?::(\d+))?\]", match.group(2))
        if part:
            width = int(part.group(1)) - int(part.group(2) or part.group(1)) + 1
        elif re.search(r"<=\s*bridge_wr_data\s*;", match.group(2)):
            width = 32
        found[int(match.group(1), 16)] = width
    return found


def check_interact(core: str, folder: Path, regs: dict[int, int | None]) -> tuple[list[dict], set[int]]:
    entries = json.loads((folder / "interact.json").read_text())["interact"]["variables"]
    if len(entries) > MAX_ENTRIES:
        fail(f"{core}: {len(entries)} menu entries, the Pocket shows {MAX_ENTRIES}")
    slots = json.loads((folder / "data.json").read_text())["data"]["data_slots"]
    reloadable = [s["name"] for s in slots if number(s.get("parameters", 0)) & 1]
    if len(entries) + len(reloadable) > MAX_MENU:
        fail(f"{core}: {len(entries)} menu entries and {len(reloadable)} data slots in the menu "
             f"({', '.join(reloadable)}), the Pocket shows {MAX_MENU} together")
    print(f"{core}: {len(entries)} of {MAX_ENTRIES} menu entries, "
          f"{len(entries) + len(reloadable)} of {MAX_MENU} with the data slots")

    ids, names, used = set(), set(), set()
    for entry in entries:
        name = entry["name"]
        if entry["id"] in ids:
            fail(f"{core}: id {entry['id']} is used twice")
        if name in names:
            fail(f"{core}: two entries are called {name!r}")
        ids.add(entry["id"])
        names.add(name)
        labels = [name] + [o["name"] for o in entry.get("options", [])]
        for label in labels:
            if len(label) > MAX_NAME or not label.isascii():
                fail(f"{core}: {label!r} does not fit the menu ({MAX_NAME} ASCII characters)")
        address = number(entry["address"])
        used.add(address)
        if address not in regs:
            fail(f"{core}: {name!r} writes to {address:#010x}, which core_top.sv does not take")
            continue
        if entry["type"] != "list":
            continue
        options = entry["options"]
        if len(options) > MAX_OPTIONS:
            fail(f"{core}: {name!r} has {len(options)} options, the Pocket shows {MAX_OPTIONS}")
        if number(entry.get("defaultval", 0)) >= len(options):
            fail(f"{core}: {name!r} has no option for its default")
        if "mask" in entry:
            continue        # shares a register with others: its values are bits of that register
        values = [number(o["value"]) for o in options]
        if values != list(range(len(options))):
            fail(f"{core}: the options of {name!r} must count 0, 1, 2 in menu order, found {values}")
        width = regs[address]
        if width is not None and len(options) > 1 << width:
            fail(f"{core}: {name!r} has {len(options)} options for a register of {width} bits")
    return entries, used


def check_video(core: str, isgbc: int, folder: Path, select: str) -> None:
    modes = json.loads((folder / "video.json").read_text())["video"]["scaler_modes"]
    if len(modes) > MAX_SCALER_MODES:
        fail(f"{core}: {len(modes)} scaler modes, the Pocket takes {MAX_SCALER_MODES}")
    slot = {}
    for name in ("GAME", "BORDER", "MARGIN", "FILL"):
        match = re.search(rf"localparam \[10:0\] SLOT_{name}\s*=\s*(.+?);", select)
        if not match:
            fail(f"scaler_slot.sv has no SLOT_{name}")
            return
        slot[name] = sv_number(ternary(match.group(1), isgbc))
    pictures = {"GAME": (160, 144), "MARGIN": (200, 180)}
    if not isgbc:
        pictures["BORDER"] = (256, 224)       # the GBC core has no Super Game Boy border
    if slot["FILL"] != len(pictures) or len(modes) != 2 * len(pictures):
        fail(f"{core}: {len(pictures)} pictures need {2 * len(pictures)} scaler modes with the "
             f"filled ones from {len(pictures)} on, found {len(modes)} and SLOT_FILL = {slot['FILL']}")
        return
    for name, size in pictures.items():
        plain, filled = modes[slot[name]], modes[slot[name] + slot["FILL"]]
        for mode, what in ((plain, "slot"), (filled, "filled slot")):
            if (mode["width"], mode["height"]) != size:
                fail(f"{core}: the {what} of SLOT_{name} is {mode['width']}x{mode['height']}, "
                     f"the core draws {size[0]}x{size[1]} there")
        if "dock_aspect_w" in plain or "dock_aspect_h" in plain:
            fail(f"{core}: the slot of SLOT_{name} must keep its shape in the Dock")
        # Fill Screen: the Pocket's own screen is 10:9, a TV 16:9
        shape = (filled["aspect_w"], filled["aspect_h"], filled.get("dock_aspect_w"), filled.get("dock_aspect_h"))
        if shape != (10, 9, 16, 9):
            fail(f"{core}: the filled slot of SLOT_{name} must be 10:9 and 16:9 in the Dock, found {shape}")
    print(f"{core}: scaler slots " + ", ".join(f"{n} {slot[n]}/{slot[n] + slot['FILL']}" for n in pictures))


def check_play_time(core: str, isgbc: int, folder: Path, top: str) -> None:
    slots = json.loads((folder / "data.json").read_text())["data"]["data_slots"]
    if len({s["id"] for s in slots}) != len(slots):
        fail(f"{core}: a data slot id is used twice")
    index = next((i for i, s in enumerate(slots) if s["name"] == "Play Time"), None)
    if index is None:
        fail(f"{core}: data.json has no slot 'Play Time'")
        return
    entry = slots[index]
    told = re.search(r"\.PLAYTIME_INDEX\s*\(\s*(.+?)\s*\)\s*(?://.*)?\n", top)
    region = re.search(r"play_clock #\(\s*\.REGION\s*\(\s*4'h([0-9A-F])\s*\)", top)
    if not told or not region:
        fail("core_top.sv: PLAYTIME_INDEX or the region of play_clock not found")
        return
    if sv_number(ternary(told.group(1), isgbc)) != index:
        fail(f"{core}: 'Play Time' is data slot {index}, core_top.sv writes its size for slot "
             f"{sv_number(ternary(told.group(1), isgbc))}")
    nibble = region.group(1)
    if number(entry["address"]) != int(nibble, 16) << 28:
        fail(f"{core}: 'Play Time' is at {entry['address']}, play_clock listens at 0x{nibble}0000000")
    if f"32'h{nibble}xxxxxxx: begin bridge_rd_data = playtime_rd_data;" not in top:
        fail(f"core_top.sv: reads of 0x{nibble}xxxxxxx do not reach the play clock")
    others = {number(s["address"]) >> 28 for s in slots if s is not entry}
    if int(nibble, 16) in others:
        fail(f"{core}: another data slot shares the bridge region of 'Play Time'")
    if not entry.get("nonvolatile") or not number(entry["parameters"]) & 4 or number(entry["size_maximum"]) != 16:
        fail(f"{core}: 'Play Time' must be a nonvolatile file of 16 bytes named after the game")
    print(f"{core}: Play Time is data slot {index} at {entry['address']}")


def check_macro(core: str, folder: Path, top: str) -> None:
    slots = json.loads((folder / "data.json").read_text())["data"]["data_slots"]
    entry = next((s for s in slots if s["name"] == "Macro"), None)
    if entry is None:
        fail(f"{core}: data.json has no slot 'Macro'")
        return
    region = re.search(r"macro_player #\(\s*\.REGION\s*\(\s*4'h([0-9A-F])\s*\)", top)
    if not region:
        fail("core_top.sv: the region of macro_player not found")
        return
    nibble = int(region.group(1), 16)
    if number(entry["address"]) != nibble << 28:
        fail(f"{core}: 'Macro' is at {entry['address']}, macro_player listens at {nibble << 28:#010x}")
    if nibble in {number(s["address"]) >> 28 for s in slots if s is not entry}:
        fail(f"{core}: another data slot shares the bridge region of 'Macro'")
    # loaded from the menu while a game runs: the core must not take it for a new game
    spared = re.search(r"ioctl_download <= 1;", top)
    line = top[top.rfind("if      (dataslot_requestwrite", 0, spared.start()):spared.start()] if spared else ""
    if f"dataslot_requestwrite_id != 16'd{entry['id']}" not in line:
        fail(f"{core}: loading 'Macro' (id {entry['id']}) would hold the game as a ROM download does")
    params = number(entry["parameters"])
    if not params & 1 or not params & 2 or entry.get("filename") != "macro.bin":
        fail(f"{core}: 'Macro' must be a file of the core, macro.bin, that the menu can load")
    if number(entry["size_maximum"]) != 0x400:
        fail(f"{core}: 'Macro' holds 256 steps of four bytes, not {entry['size_maximum']}")
    print(f"{core}: Macro is data slot id {entry['id']} at {entry['address']}")


def check_info(core: str, folder: Path, entries: list[dict]) -> None:
    text = (folder / "info.txt").read_text()
    lines = text.splitlines()
    if len(lines) > MAX_INFO_LINES:
        fail(f"{core}: info.txt has {len(lines)} lines, the Pocket shows {MAX_INFO_LINES}")
    if not text.isascii():
        fail(f"{core}: info.txt must be plain ASCII")
    explained = [m.group(1) for m in (re.match(r"\* ([^:]+):", line) for line in lines) if m]
    # the menu name may end in a unit, which the text leaves out
    wanted = [e["name"].removesuffix(" %") for e in entries if e["name"] != "Reset Core"]
    if explained != wanted:
        fail(f"{core}: info.txt must explain the settings in menu order.\n"
             f"    menu:     {wanted}\n    info.txt: {explained}")
    print(f"{core}: info.txt has {len(lines)} of {MAX_INFO_LINES} lines")


def main() -> int:
    top = (ROOT / "src/core/core_top.sv").read_text()
    select = (ROOT / "src/gb/scaler_slot.sv").read_text()
    regs = registers(top)
    used: set[int] = set()
    menus = {}
    for core, (isgbc, folder) in CORES.items():
        for path in sorted(folder.glob("*.json")):
            json.loads(path.read_text())
        menus[core], addresses = check_interact(core, folder, regs)
        used |= addresses
        check_video(core, isgbc, folder, select)
        check_play_time(core, isgbc, folder, top)
        check_macro(core, folder, top)
        check_info(core, folder, menus[core])
    for address in sorted(set(regs) - used):
        fail(f"core_top.sv takes a setting at {address:#010x} that no menu writes")
    by_name = {e["name"]: e for e in menus["gb"]}
    for entry in menus["gbc"]:
        if entry["name"] in by_name and entry != by_name[entry["name"]]:
            fail(f"{entry['name']!r} differs between the two cores")
    shared = [e["name"] for e in menus["gbc"] if e["name"] in by_name]
    if shared != [e["name"] for e in menus["gb"] if e["name"] in shared]:
        fail("the entries both cores have are in a different order")

    for message in errors:
        print("FAIL: " + message)
    print("PASS" if not errors else f"FAILED ({len(errors)})")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
