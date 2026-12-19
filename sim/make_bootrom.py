#!/usr/bin/env python3
"""Writes the test bench's own boot ROM for the Game Boy Color: make_bootrom.py out.bin

The Pocket loads the user's gbc_bios.bin into the core. That file is Nintendo's and cannot be
part of this repository, so the simulator starts games with these few instructions instead:
no logo, no checks. They leave the machine as a game expects it: stack, sound on, grey
palettes (for games without colour), colour or compatibility mode from the cartridge header,
LCD on, boot ROM switched off, A = 0x11. A scenario can name a real BIOS file instead.
"""
import sys

code = bytes([
    0x31, 0xFE, 0xFF,        # 00  LD SP,$FFFE
    0x3E, 0x80, 0xE0, 0x26,  # 03  NR52 = $80
    0x3E, 0x77, 0xE0, 0x24,  # 07  NR50 = $77
    0x3E, 0xF3, 0xE0, 0x25,  # 0B  NR51 = $F3
    0x3E, 0x80, 0xE0, 0x68,  # 0F  BCPS = $80 (auto increment)
    0x21, 0x80, 0x00,        # 13  LD HL,palette
    0x0E, 0x08,              # 16  LD C,8
    0x2A,                    # 18  LD A,(HL+)
    0xE0, 0x69,              # 19  BCPD = A
    0x0D,                    # 1B  DEC C
    0x20, 0xFA,              # 1C  JR NZ,$18
    0x3E, 0x80, 0xE0, 0x6A,  # 1E  OCPS = $80
    0x06, 0x02,              # 22  LD B,2
    0x21, 0x80, 0x00,        # 24  LD HL,palette
    0x0E, 0x08,              # 27  LD C,8
    0x2A,                    # 29  LD A,(HL+)
    0xE0, 0x6B,              # 2A  OCPD = A
    0x0D,                    # 2C  DEC C
    0x20, 0xFA,              # 2D  JR NZ,$29
    0x05,                    # 2F  DEC B
    0x20, 0xF2,              # 30  JR NZ,$24
    0x3E, 0xFC, 0xE0, 0x47,  # 32  BGP = $FC
    0xFA, 0x43, 0x01,        # 36  LD A,($0143)   colour flag of the cartridge
    0xCB, 0x7F,              # 39  BIT 7,A
    0x20, 0x06,              # 3B  JR NZ,$43
    0x3E, 0x01, 0xE0, 0x6C,  # 3D  OPRI = 1       no colour game: sprite priority by position
    0x3E, 0x04,              # 41  LD A,$04       and compatibility mode
    0xE0, 0x4C,              # 43  KEY0 = A
    0x3E, 0x91, 0xE0, 0x40,  # 45  LCDC = $91
    0x01, 0x00, 0x00,        # 49  LD BC,$0000
    0x11, 0x56, 0xFF,        # 4C  LD DE,$FF56
    0x21, 0x0D, 0x00,        # 4F  LD HL,$000D
    0xC3, 0xFC, 0x00,        # 52  JP $00FC
])
palette = bytes([0xFF, 0x7F, 0xB5, 0x56, 0x4A, 0x29, 0x00, 0x00])   # white, two greys, black
tail = bytes([0x3E, 0x11, 0xE0, 0x50])                               # FC  LD A,$11 / FF50 = A

rom = bytearray(2304)
rom[0:len(code)] = code
rom[0x80:0x88] = palette
rom[0xFC:0x100] = tail
open(sys.argv[1], "wb").write(rom)
