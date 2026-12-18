#!/usr/bin/env python3
"""Bit-reverse a Quartus .rbf into the Pocket's .rbf_r and zip one core's SD card folder.

usage: package.py <ap_core.rbf> <pkg/gb|pkg/gbc> <out.zip>
"""
import json, pathlib, sys, zipfile

rbf, pkg, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3])
table = bytes(int(f"{i:08b}"[::-1], 2) for i in range(256))
(core_json,) = pkg.glob("Cores/*/core.json")
name = json.loads(core_json.read_text())["core"]["cores"][0]["filename"]
(core_json.parent / name).write_bytes(rbf.read_bytes().translate(table))
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for f in sorted(pkg.rglob("*")):
        if f.is_file() and f.name != ".gitkeep":
            z.write(f, f.relative_to(pkg))
print(f"{out}: {out.stat().st_size} bytes, bitstream {name}")
