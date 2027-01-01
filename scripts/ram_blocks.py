#!/usr/bin/env python3
"""Print how many RAM blocks (M10K) each memory of a core takes, from a Quartus fitter report.

Reads the table "Fitter RAM Summary" in ap_core.fit.rpt. RAM blocks are the scarce resource of
these cores (308 in the FPGA). Quartus cuts a memory into slices of up to 8,192 words, and at
that depth a block holds one bit of a word; at 2,048 words it holds five. The attribute
`max_depth` on a memory chooses the slice, see the picture buffer in src/gb/lcd.v.

With --expect it checks instead that memories are in that table at all, see src/gb/cheat_file.sv.
"""

from __future__ import annotations

import argparse
import re
from pathlib import Path

TITLE = "Fitter RAM Summary"


def table(report: str) -> tuple[list[str], list[list[str]]]:
    """Return the header and the rows of the RAM summary."""
    lines = report.splitlines()
    start = next((i for i, line in enumerate(lines) if line.startswith("; ") and TITLE in line), None)
    if start is None:
        return [], []
    header: list[str] = []
    rows: list[list[str]] = []
    for line in lines[start + 1:]:
        if line.startswith("+"):
            continue
        if not line.startswith(";"):
            if header:
                break
            continue
        columns = [column.strip() for column in line.split(";")[1:-1]]
        if not header:
            header = columns
        else:
            rows.append(columns)
    return header, rows


def short(name: str) -> str:
    """The instance path without the names Quartus generates below the memory."""
    parts = [part.split(":")[-1] for part in name.rstrip("|").split("|") if part]
    parts = [part for part in parts if not re.match(r"(altsyncram|dcfifo|dpram)_\w{4}$|auto_generated$|altsyncram_component$|fifo_ram$|ALTSYNCRAM$|ALTDPRAM_INSTANCE$", part)]
    return "|".join(parts[-3:])


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("report", type=Path, nargs="?", default=Path("src/output_files/ap_core.fit.rpt"))
    parser.add_argument("--expect", action="append", default=[], metavar="TEXT",
                        help="instead of the table: fail unless a memory whose path contains TEXT is in the report "
                             "(Quartus can build a small memory from flip-flops without a message)")
    args = parser.parse_args()
    header, rows = table(args.report.read_text(encoding="utf-8", errors="replace"))
    column = next((i for i, name in enumerate(header) if "M10K" in name), None)
    if column is None:
        print(f"no table '{TITLE}' with a column of M10K blocks in {args.report}")
        return 1
    if args.expect:
        missing = [text for text in args.expect if not any(text in row[0] for row in rows)]
        for text in args.expect:
            print(f"{'MISSING' if text in missing else 'ok':8}{text}")
        if missing:
            print("not in the fit's list of RAMs: built from flip-flops, or no longer in the design")
        return 1 if missing else 0
    size = header.index("Size") if "Size" in header else None
    found = []
    for row in rows:
        if len(row) <= column or not row[column].isdigit():
            continue
        found.append((int(row[column]), short(row[0]), row[size] if size is not None else ""))
    found.sort(key=lambda entry: (-entry[0], entry[1]))
    print(f"{'memory':52} {'bits':>9} {'blocks':>6}")
    for blocks, name, bits in found:
        print(f"{name:52.52} {bits:>9} {blocks:>6}")
    print(f"{'sum of the rows':52} {'':>9} {sum(entry[0] for entry in found):>6}")
    # The fit's own total ("Total RAM Blocks") can be lower than the sum: it counts places in the
    # chip, and the column "Location" shows when two memories were put into one block.
    if "Location" in header:
        location = header.index("Location")
        places = set()
        for row in rows:
            if len(row) > location:
                places.update(re.findall(r"M10K_X\d+_Y\d+_N\d+", row[location]))
        if places:
            print(f"{'blocks in the chip':52} {'':>9} {len(places):>6}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
