#!/usr/bin/env python3
"""Writes the two test ROMs of the link scenario: make_roms.py <dir>  ->  link_a.gbc, link_b.gbc

Each ROM checks, with the LCD off:
  1. bytes at scattered addresses of ROM banks 1 to 3 (address lines, bank switching)
  2. a general purpose DMA of 64 bytes from ROM to video RAM (the block read path)
  3. sixteen bytes over the link cable: A sends 10..1F with its own clock, B answers A0..AF
and writes to its cartridge RAM: the sixteen bytes it received, an error mask (bit 0 link,
bit 1 ROM bytes, bit 2 DMA), its letter and 5A. Then the screen goes green (no error) or red.
ROM B switches the CPU to double speed first, the hardest case for the ROM in PSRAM.

The ROMs carry no Nintendo logo: they start with the simulator's boot ROM only.
"""
import random
import sys


class Asm:
    def __init__(self, org):
        self.org = org
        self.code = bytearray()
        self.labels = {}
        self.fix = []

    def pc(self):
        return self.org + len(self.code)

    def b(self, *v):
        self.code += bytes(v)

    def label(self, name):
        self.labels[name] = self.pc()

    def jr(self, op, name):          # 0x18 jr, 0x20 jr nz, 0x28 jr z
        self.b(op, 0)
        self.fix.append((len(self.code) - 1, name))

    def finish(self):
        for pos, name in self.fix:
            d = self.labels[name] - (self.org + pos + 1)
            assert -128 <= d <= 127, name
            self.code[pos] = d & 0xFF
        return bytes(self.code)


def build(letter):
    master = letter == "A"
    rnd = random.Random(1234 + ord(letter))
    rom = bytearray(0x10000)
    for i in range(0x4000, 0x10000):
        rom[i] = rnd.randrange(256)

    a = Asm(0x150)
    a.b(0xF3)                        # di
    a.b(0x31, 0xFE, 0xFF)            # ld sp,$FFFE
    a.b(0x16, 0x00)                  # ld d,0          error mask
    a.label("wv")                    # wait for the vertical blank, then LCD off
    a.b(0xF0, 0x44, 0xFE, 145)       # ldh a,(LY) / cp 145
    a.jr(0x20, "wv")
    a.b(0xAF, 0xE0, 0x40)            # xor a / ldh (LCDC),a
    if not master:                   # double speed
        a.b(0x3E, 0x30, 0xE0, 0x00)  # ld a,$30 / ldh (P1),a
        a.b(0x3E, 0x01, 0xE0, 0x4D)  # ld a,1 / ldh (KEY1),a
        a.b(0x10, 0x00)              # stop

    # 1. scattered ROM bytes
    n = 0
    for bank in (1, 2, 3):
        a.b(0x3E, bank, 0xEA, 0x00, 0x20)                 # ld a,bank / ld ($2000),a
        for off in [0, 1, 2, 4, 8, 0x10, 0x20, 0x40, 0x80, 0x100, 0x200, 0x400, 0x800, 0x1000, 0x2000, 0x3FFF]:
            addr = 0x4000 + off
            a.b(0xFA, addr & 0xFF, addr >> 8)             # ld a,(addr)
            a.b(0xFE, rom[bank * 0x4000 + off])           # cp expected
            a.jr(0x28, "r%d" % n)
            a.b(0xCB, 0xCA)                               # set 1,d
            a.label("r%d" % n)
            n += 1

    # 2. general purpose DMA, bank 1 $4000 -> $8800, 64 bytes
    a.b(0x3E, 0x01, 0xEA, 0x00, 0x20)
    a.b(0x3E, 0x40, 0xE0, 0x51)      # HDMA1 = $40
    a.b(0xAF, 0xE0, 0x52)            # HDMA2 = 0
    a.b(0x3E, 0x08, 0xE0, 0x53)      # HDMA3 = $08
    a.b(0xAF, 0xE0, 0x54)            # HDMA4 = 0
    a.b(0x3E, 0x03, 0xE0, 0x55)      # HDMA5 = 3: 64 bytes now
    a.b(0x21, 0x00, 0x40)            # ld hl,$4000
    a.b(0x01, 0x00, 0x88)            # ld bc,$8800
    a.b(0x1E, 64)                    # ld e,64
    a.label("cmp")
    a.b(0x0A, 0xBE)                  # ld a,(bc) / cp (hl)
    a.jr(0x28, "same")
    a.b(0xCB, 0xD2)                  # set 2,d
    a.label("same")
    a.b(0x23, 0x03, 0x1D)            # inc hl / inc bc / dec e
    a.jr(0x20, "cmp")

    # cartridge RAM on, bank 0
    a.b(0x3E, 0x0A, 0xEA, 0x00, 0x00)
    a.b(0xAF, 0xEA, 0x00, 0x40)

    if master:                       # let the other side get ready: about 80 ms
        a.b(0x01, 0x00, 0x30)        # ld bc,$3000
        a.label("pre")
        a.b(0x0B, 0x78, 0xB1)        # dec bc / ld a,b / or c
        a.jr(0x20, "pre")

    # 3. sixteen bytes over the link
    a.b(0x06, 0x00)                  # ld b,0
    a.b(0x21, 0x00, 0xA0)            # ld hl,$A000
    a.label("lk")
    a.b(0x78, 0xC6, 0x10 if master else 0xA0, 0xE0, 0x01)   # ld a,b / add a,n / ldh (SB),a
    a.b(0x3E, 0x81 if master else 0x80, 0xE0, 0x02)         # ld a,n / ldh (SC),a
    a.label("w")
    a.b(0xF0, 0x02, 0xCB, 0x7F)      # ldh a,(SC) / bit 7,a
    a.jr(0x20, "w")
    a.b(0xF0, 0x01, 0x22, 0x4F)      # ldh a,(SB) / ld (hl+),a / ld c,a
    a.b(0x78, 0xC6, 0xA0 if master else 0x10, 0xB9)         # ld a,b / add a,n / cp c
    a.jr(0x28, "g")
    a.b(0xCB, 0xC2)                  # set 0,d
    a.label("g")
    if master:                       # about 1 ms until the next byte
        a.b(0x0E, 0x00)              # ld c,0
        a.label("dl")
        a.b(0x0D)                    # dec c
        a.jr(0x20, "dl")
    a.b(0x04, 0x78, 0xFE, 16)        # inc b / ld a,b / cp 16
    a.jr(0x20, "lk")

    # results into the cartridge RAM
    a.b(0x7A, 0x22)                  # ld a,d / ld (hl+),a
    a.b(0x3E, ord(letter), 0x22)
    a.b(0x3E, 0x5A, 0x22)
    a.b(0xAF, 0xEA, 0x00, 0x00)      # RAM off

    # green or red
    a.b(0x3E, 0x80, 0xE0, 0x68)      # BCPS = $80
    a.b(0x7A, 0xB7)                  # ld a,d / or a
    a.jr(0x20, "red")
    a.b(0x3E, 0xE0, 0xE0, 0x69, 0x3E, 0x03, 0xE0, 0x69)
    a.jr(0x18, "on")
    a.label("red")
    a.b(0x3E, 0x1F, 0xE0, 0x69, 0xAF, 0xE0, 0x69)
    a.label("on")
    a.b(0x3E, 0x91, 0xE0, 0x40)      # LCD on
    a.label("end")
    a.jr(0x18, "end")

    code = a.finish()
    assert 0x150 + len(code) < 0x4000
    rom[0x150:0x150 + len(code)] = code
    rom[0x100:0x104] = bytes([0x00, 0xC3, 0x50, 0x01])    # nop / jp $0150
    title = ("LINKTEST " + letter).encode()
    rom[0x134:0x134 + len(title)] = title
    rom[0x143] = 0x80    # runs in colour mode
    rom[0x147] = 0x1B    # MBC5 + RAM + battery
    rom[0x148] = 0x01    # 64 KiB
    rom[0x149] = 0x02    # 8 KiB RAM
    chk = 0
    for i in range(0x134, 0x14D):
        chk = (chk - rom[i] - 1) & 0xFF
    rom[0x14D] = chk
    s = (sum(rom) - rom[0x14E] - rom[0x14F]) & 0xFFFF
    rom[0x14E], rom[0x14F] = s >> 8, s & 0xFF
    return bytes(rom)


if __name__ == "__main__":
    out = sys.argv[1]
    open(out + "/link_a.gbc", "wb").write(build("A"))
    open(out + "/link_b.gbc", "wb").write(build("B"))
