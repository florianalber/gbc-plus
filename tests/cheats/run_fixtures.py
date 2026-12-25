#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Adversarial parser cases, checked against expected output rather than a model.

tools/sim/run.py compares the RTL against tools/cheats/chtparse.py over the
whole libretro database, which proves the two agree and nothing more. A flaw
present in both is invisible to it, and one was: the parser armed on the bare
characters `_code`, so a comment reading `# _code means "Facade"` emitted a
phantom Game Genie patch, and both sides did it, and 2456 files still matched.

These cases carry the answer with them, so agreement cannot hide a mistake.
"""
from __future__ import annotations

import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BUILD = os.path.join(ROOT, "build", "sim-cheats")
TB = os.path.join(BUILD, "tb_fixtures")
FIX = os.path.join(ROOT, "tests", "cheats", "fixtures")

sys.path.insert(0, os.path.join(ROOT, "tests", "cheats"))
from run import held  # noqa: E402

# path -> [(group, addr, value)], exactly what the core must end up holding
CASES = {
    # a comment mentioning the key, then a description that is valid hex
    "freetext.cht":      [(0, 0xC6AA, 0x40)],
    # keys whose names merely contain _code / _desc as substrings
    "substring_key.cht": [(0, 0xC6AA, 0x0C)],
    # descriptions made entirely of words that parse as Game Genie codes; the second is off
    "hexy_desc.cht":     [(0, 0xC6B0, 0x32)],
    # 40 cheats, only the 40th on: the ones that are off must not use up the 32 codes
    "late.cht":          [(0, 0xC127, 0x27)],
    # how the value may be written: true, 1, TRUE and "true" are on; a key without a
    # value, "false", tralse (a write that was cut off), 10 and tru are off
    "enable_words.cht":  [(0, 0xC001, 1), (1, 0xC002, 2), (2, 0xC003, 3), (3, 0xC004, 4),
                          (4, 0xC00B, 0x0B)],
    # cheats without an `_enable` line, also as the last one: on next to the ROM
    "no_enable.cht":     [(0, 0xC001, 1), (1, 0xC002, 2), (2, 0xC003, 3), (3, 0xC005, 5), (4, 0xC006, 6)],
    # two codes whose delimiters are adjacent, no gap for the emit handshake
    "backtoback.cht":    None,      # covered by its own testbench, shape only
}

# the same for a file of Cheat Manager, where a cheat without `_enable` is off
MANAGED = {
    "no_enable.cht":     [(0, 0xC002, 2), (1, 0xC005, 5)],
    "enable_words.cht":  CASES["enable_words.cht"],
    "late.cht":          CASES["late.cht"],
}


def compile_tb() -> None:
    os.makedirs(BUILD, exist_ok=True)
    subprocess.run(
        ["iverilog", "-g2012", "-o", TB,
         os.path.join(ROOT, "tests", "cheats", "tb_cheat_loader.sv"),
         os.path.join(ROOT, "src", "gb", "cheat_loader.sv")], check=True)


def run(path: str, need: bool) -> list[tuple[int, int, int]]:
    out = subprocess.run([TB, f"+f={path}"] + (["+need_enable"] if need else []), capture_output=True, text=True,
                         check=True).stdout
    mask = int(re.search(r"mask=([0-9a-f]+)", out).group(1), 16)
    return [(g, a, v) for g, _u, a, _c, v in held(out) if mask >> g & 1]


def main() -> int:
    compile_tb()
    bad = 0
    todo = [(n, w, False) for n, w in CASES.items()] + [(n, w, True) for n, w in MANAGED.items()]
    for name, want, need in todo:
        if want is None:
            continue
        got = run(os.path.join(FIX, name), need)
        ok = got == want
        bad += not ok
        print(f"{'ok  ' if ok else 'FAIL'} {name}{' (Cheat Manager)' if need else ''}")
        if not ok:
            print(f"       expected {[(g, hex(a), hex(v)) for g, a, v in want]}")
            print(f"       got      {[(g, hex(a), hex(v)) for g, a, v in got]}")
    n = sum(1 for _, w, _ in todo if w is not None)
    print(f"\n{n - bad}/{n} adversarial cases behave as specified")
    return 1 if bad else 0


if __name__ == "__main__":
    raise SystemExit(main())
