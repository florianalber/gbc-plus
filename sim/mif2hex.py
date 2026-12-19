#!/usr/bin/env python3
"""Turns a Quartus .mif memory file into a $readmemh file: mif2hex.py in.mif out.hex"""
import re
import sys

text = open(sys.argv[1]).read()
text = re.sub(r"--.*", "", text)
text = re.sub(r"%.*?%", "", text, flags=re.S)
depth = int(re.search(r"DEPTH\s*=\s*(\d+)", text).group(1))
arad = re.search(r"ADDRESS_RADIX\s*=\s*(\w+)", text).group(1).upper()
drad = re.search(r"DATA_RADIX\s*=\s*(\w+)", text).group(1).upper()
base = {"HEX": 16, "DEC": 10, "UNS": 10, "BIN": 2, "OCT": 8}
body = re.search(r"CONTENT\s+BEGIN(.*?)END", text, flags=re.S).group(1)
mem = [0] * depth
for entry in body.split(";"):
    if ":" not in entry:
        continue
    addr, data = [s.strip() for s in entry.split(":")]
    values = [int(v, base[drad]) for v in data.split()]
    m = re.match(r"\[(\w+)\.\.(\w+)\]", addr)
    if m:
        lo, hi = int(m.group(1), base[arad]), int(m.group(2), base[arad])
        for i in range(lo, hi + 1):
            mem[i] = values[(i - lo) % len(values)]
    else:
        a = int(addr, base[arad])
        for i, v in enumerate(values):
            mem[a + i] = v
with open(sys.argv[2], "w") as f:
    for v in mem:
        f.write("%x\n" % v)
