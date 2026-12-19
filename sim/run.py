#!/usr/bin/env python3
"""Runs a scenario in the Pocket simulator and checks what came out.

  sim/run.py sim/tests/link/scenario.json [--out DIR] [--no-build] [--update-ref]
             [--bios gbc_bios.bin] [--gap N] [--idle74 N]

A scenario is a JSON file:

  "variant"   gbc, gb or gbclink: which core is built (sim/build.sh) and whose JSON files in
              pkg/<variant> say what the Pocket loads and writes
  "make"      optional script that writes generated files (test ROMs) into the output folder
  "fetch"     optional downloads into the output folder: {file: {"url": ..., "sha256": ...}}
  "slots"     file per data slot, by the slot's name in data.json; looked for next to the
              scenario, then in the output folder. The BIOS slot is filled with the simulator's
              own boot ROM unless a file is named here or with --bios.
  "settings"  values for entries of interact.json by name (true/false for a check box, a number
              otherwise); the rest get their defaults
  "steps"     what happens after the start, in order:
                ["wait", frames]                 one frame is 16.74 ms of Game Boy time
                ["shot", name]                   name.png, name_gb1.png, name_gb2.png
                ["press", "a+start", frames, pad]   frames (default 4) and pad (default 1) optional
                ["hold", "l", pad], ["release", "l", pad]
                ["menu", 0 or 1]                 the Pocket's menu opens or closes
              Buttons: up down left right a b x y l r select start
  "expect"    checks after the run, all optional:
                "shots": [names]                 each must equal ref/<name>.png next to the scenario
                "link_bytes": n                  so many bytes went over the link (both sides counted)
                "saves": {slot name: {"offset": n, "hex": "..."}}   bytes of the save read back
After the steps the core is stopped as the Pocket does it and every save slot is read back to
<out>/<slot name>.sav. A FIFO overflow or an SDRAM access error in the log fails the run.
"""
import argparse
import hashlib
import json
import os
import shutil
import struct
import subprocess
import sys
import urllib.request
import zlib

SIM = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(SIM)
BUTTONS = {"up": 0, "down": 1, "left": 2, "right": 3, "a": 4, "b": 5, "x": 6, "y": 7,
           "l": 8, "r": 9, "select": 14, "start": 15}


def num(v):
    return int(v, 0) if isinstance(v, str) else int(v)


def mask_of(names):
    m = 0
    for n in names.lower().split("+"):
        m |= 1 << BUTTONS[n.strip()]
    return m


def read_png(path):
    """Pixels of a PNG as sim_main.cpp writes them (8 bit RGB, no filter)."""
    data = open(path, "rb").read()
    pos, idat, size = 8, b"", None
    while pos < len(data):
        length, kind = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + length]
        if kind == b"IHDR":
            size = struct.unpack(">II", body[:8])
        elif kind == b"IDAT":
            idat += body
        pos += 12 + length
    raw = zlib.decompress(idat)
    w, h = size
    rows = [raw[y * (w * 3 + 1) + 1:(y + 1) * (w * 3 + 1)] for y in range(h)]
    return size, b"".join(rows)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("scenario")
    ap.add_argument("--out")
    ap.add_argument("--no-build", action="store_true")
    ap.add_argument("--update-ref", action="store_true")
    ap.add_argument("--bios")
    ap.add_argument("--gap", type=int)
    ap.add_argument("--idle74", type=int, default=16)
    args = ap.parse_args()

    sc_path = os.path.abspath(args.scenario)
    sc_dir = os.path.dirname(sc_path)
    sc = json.load(open(sc_path))
    variant = sc.get("variant", "gbclink")
    name = os.path.basename(sc_dir)
    out = os.path.abspath(args.out or os.path.join(SIM, "out", name))
    shutil.rmtree(out, ignore_errors=True)
    os.makedirs(out)

    build_dir = os.path.join(SIM, "build", variant)
    exe = os.path.join(build_dir, "Vsim_top")
    if not args.no_build or not os.path.exists(exe):
        subprocess.run([os.path.join(SIM, "build.sh"), variant], check=True,
                       stdout=open(os.path.join(out, "build.log"), "w"), stderr=subprocess.STDOUT)

    if "make" in sc:
        subprocess.run([sys.executable, os.path.join(sc_dir, sc["make"]), out], check=True)
    for fname, src in sc.get("fetch", {}).items():
        data = urllib.request.urlopen(src["url"], timeout=60).read()
        if hashlib.sha256(data).hexdigest() != src["sha256"]:
            sys.exit("%s: the download does not have the expected SHA-256" % fname)
        open(os.path.join(out, fname), "wb").write(data)
    bootrom = os.path.join(out, "sim_boot.bin")
    subprocess.run([sys.executable, os.path.join(SIM, "make_bootrom.py"), bootrom], check=True)

    core_dirs = os.path.join(REPO, "pkg", variant, "Cores")
    core_dir = os.path.join(core_dirs, sorted(os.listdir(core_dirs))[0])
    slots = json.load(open(os.path.join(core_dir, "data.json")))["data"]["data_slots"]
    interact = json.load(open(os.path.join(core_dir, "interact.json")))["interact"]["variables"]

    def find(f):
        for d in (sc_dir, out, os.getcwd()):
            p = os.path.join(d, f)
            if os.path.exists(p):
                return p
        sys.exit("file not found: " + f)

    plan = ["out " + out, "idle74 %d" % args.idle74]
    if args.gap or "gap" in sc:
        plan.append("gap %d" % (args.gap or sc["gap"]))
    plan.append("adapter %d" % (1 if sc.get("cartridge") else 0))

    files = {}
    for i, s in enumerate(slots):
        f = sc.get("slots", {}).get(s["name"])
        if f is None and "BIOS" in s["name"].upper() and s.get("required") and "GBC" in s["name"].upper():
            f = args.bios or bootrom
        if f is not None:
            files[i] = find(f) if not os.path.isabs(f) else f
        elif s.get("required") and not sc.get("cartridge"):
            sys.exit('the scenario names no file for the required slot "%s"' % s["name"])
        plan.append("table %d %d %d" % (i, num(s["id"]), os.path.getsize(files[i]) if i in files else 0))
    for i, s in enumerate(slots):
        if i in files:
            plan.append("load %d %s %s" % (num(s["id"]), s["address"], files[i]))
    plan += ["complete", "rtc %d" % sc.get("rtc", 1797552000), "ready"]

    # interact.json: the registers as the Pocket writes them for the stored settings
    regs = {}
    settings = dict(sc.get("settings", {}))
    for v in interact:
        if "address" not in v or v.get("type") == "action":
            continue
        addr = num(v["address"])
        val = num(v.get("defaultval", 0))
        if v["name"] in settings:
            want = settings.pop(v["name"])
            if v.get("type") == "check":
                val = num(v.get("value", 1)) if want else 0
            else:
                val = num(want)
        mask = num(v.get("mask", 0))
        regs[addr] = (regs.get(addr, 0) & mask) | val
        plan.append("write 0x%08X 0x%08X" % (addr, regs[addr]))
    if settings:
        sys.exit("no such entry in interact.json: " + ", ".join(settings))
    plan.append("start")

    held = {1: 0, 2: 0}
    for st in sc.get("steps", []):
        op = st[0]
        if op == "wait":
            plan.append("wait %d" % st[1])
        elif op == "shot":
            plan.append("shot " + st[1])
        elif op == "press":
            frames = st[2] if len(st) > 2 else 4
            pad = st[3] if len(st) > 3 else 1
            plan += ["keys %d 0x%X" % (pad, held[pad] | mask_of(st[1])), "wait %d" % frames,
                     "keys %d 0x%X" % (pad, held[pad])]
        elif op in ("hold", "release"):
            pad = st[2] if len(st) > 2 else 1
            held[pad] = (held[pad] | mask_of(st[1])) if op == "hold" else (held[pad] & ~mask_of(st[1]))
            plan.append("keys %d 0x%X" % (pad, held[pad]))
        elif op == "menu":
            plan.append("menu %d" % st[1])
        else:
            sys.exit("unknown step " + op)
    plan.append("stop")
    saves = {}
    for i, s in enumerate(slots):
        if s.get("nonvolatile"):
            saves[s["name"]] = os.path.join(out, s["name"].replace(" ", "_") + ".sav")
            plan.append("unload %d %d %s %s" % (num(s["id"]), i, s["address"], saves[s["name"]]))
    open(os.path.join(out, "plan.txt"), "w").write("\n".join(plan) + "\n")

    log_path = os.path.join(out, "sim.log")
    with open(log_path, "w") as log:
        p = subprocess.Popen([exe, os.path.join(out, "plan.txt"), "+mifdir=" + os.path.join(build_dir, "mif")],
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, cwd=out)
        for line in p.stdout:
            log.write(line)
            if not line.startswith(("- ", "[0] -Info")) and line.strip():
                print(line, end="", flush=True)
        p.wait()
    log_text = open(log_path).read()

    problems = []
    if p.returncode:
        problems.append("the simulator ended with code %d" % p.returncode)
    for bad in ("FIFO OVERFLOW", "SDRAM:"):
        n = log_text.count(bad)
        if n:
            problems.append('%d x "%s" in sim.log' % (n, bad))

    exp = sc.get("expect", {})
    ref_dir = os.path.join(sc_dir, "ref")
    for shot in exp.get("shots", []):
        got = os.path.join(out, shot + ".png")
        ref = os.path.join(ref_dir, shot + ".png")
        if not os.path.exists(got):
            problems.append("no picture " + shot)
        elif args.update_ref:
            os.makedirs(ref_dir, exist_ok=True)
            shutil.copy(got, ref)
        elif not os.path.exists(ref):
            problems.append("no reference picture for " + shot)
        elif read_png(got) != read_png(ref):
            problems.append("picture %s differs from its reference" % shot)
    if "link_bytes" in exp:
        n = len(open(os.path.join(out, "link.log")).read().splitlines())
        if n != exp["link_bytes"]:
            problems.append("%d bytes over the link, expected %d" % (n, exp["link_bytes"]))
    for slot, want in exp.get("saves", {}).items():
        data = open(saves[slot], "rb").read() if slot in saves and os.path.exists(saves[slot]) else b""
        off = want.get("offset", 0)
        need = bytes.fromhex(want["hex"])
        got = data[off:off + len(need)]
        if got != need:
            problems.append("%s: %s at offset %d, expected %s" % (slot, got.hex() or "nothing", off, need.hex()))

    with open(os.path.join(out, "summary.md"), "w") as f:
        f.write("### Simulator: %s (%s)\n\n" % (name, variant))
        f.write(sc.get("description", "") + "\n\n")
        f.write("**%s**\n\n" % ("FAILED" if problems else "passed"))
        for pr in problems:
            f.write("- %s\n" % pr)
        for line in log_text.splitlines():
            if line.startswith(("frame ", "ran ", "total ", "boot sequence", "unloaded", "loaded")):
                f.write("    %s\n" % line)
    if problems:
        print("FAILED:\n  " + "\n  ".join(problems))
        sys.exit(1)
    print("passed, output in " + out)


if __name__ == "__main__":
    main()
