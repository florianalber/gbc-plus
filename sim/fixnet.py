#!/usr/bin/env python3
"""Repairs two things in the Verilog that "ghdl --synth --out=verilog" (4.1) writes:

1. An instance "x" with an output "q" and a signal "x_q" get the same net name. GHDL then
   declares the net twice and writes "assign x_q = x_nNN; assign x_nNN = x_q;". The second
   declaration and the first of the two assigns go.
2. Generics given by the Verilog side: "fixnet.py file.v --param module name" adds an (unused)
   parameter to a module, the value was fixed with -g when the net list was made.
"""
import re
import sys

path = sys.argv[1]
params = {}
args = sys.argv[2:]
while args:
    if args[0] == "--param":
        params[args[1]] = args[2]
        args = args[3:]
    else:
        raise SystemExit("unknown argument " + args[0])

out = []
seen = set()
dup = set()
lines = open(path).read().split("\n")
# pass 1: duplicate declarations per module
module_start = 0
for i, line in enumerate(lines):
    if line.startswith("module "):
        seen = set()
    m = re.match(r"\s*wire\s*(\[[^\]]+\])?\s*(\w+);", line)
    if m:
        name = m.group(2)
        if name in seen:
            dup.add((name, i))
        seen.add(name)
dup_lines = {i for _, i in dup}
dup_names = {n for n, _ in dup}
for i, line in enumerate(lines):
    if i in dup_lines:
        continue
    m = re.match(r"\s*assign (\w+) = (\w+); // \(signal\)", line)
    if m and m.group(1) in dup_names and re.fullmatch(r"\w+_n\d+", m.group(2)):
        continue
    m = re.match(r"module (\w+)\s*$", line)
    if m and m.group(1) in params:
        line = "module %s #(parameter %s = 0)" % (m.group(1), params[m.group(1)])
    out.append(line)
open(path, "w").write("\n".join(out))
if dup_names:
    print("fixnet: %s: merged %s" % (path, ", ".join(sorted(dup_names))))
