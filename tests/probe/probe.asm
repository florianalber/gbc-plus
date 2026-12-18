; GBC Plus cartridge probe
;
; Runs from a ROM file and looks at the cartridge in the slot through the core's probe port
; (FF7F, see src/core/core_top.sv). It reads the cartridge and tries four pin timings on it.
; The only bytes it changes on the cartridge are sixteen bytes of save RAM (BF80-BF8F of bank 0),
; and only if they and the same bytes of the other three banks all hold one value, i.e. are
; unused; they are put back afterwards. Flash memory only gets the "read ID" command.
;
; Results go to the screen and to this program's own save file (128 KiB):
;   0000-3FFF  cartridge ROM bank 0
;   4000-BFFF  cartridge RAM banks 0-3
;   C000-C7FF  info page
;
; Info page: 000 "GBCPROBE02", 010 phase reached, 011 value of the unused RAM bytes, 012 1 = they
; are unused, 020 header 0100-014F, 078 ROM 0000-0003, 080 RAM A000-A00F of banks 0-3, 0C0 RAM
; BF80-BF8F of banks 0-3 (all read before anything else), 100 results, 32 bytes for each of
; sixteen runs: 0 timing, 1 bit 0 double speed, bit 1 pins from flip-flops, 2 bank mismatches,
; 3-6 write errors (pattern 1, pattern 2, restore, other banks touched), 7 write test ran,
; 8 state lost (of ITER/4 tries), 9-12 A000-A003 read then, 13 not back after setting enable and
; bank again, 14-17 A000 with RAM off, 18-21 bank 4, 22-25 bank 8, 26-29 flash ID (AAA/555),
; 30 first bank (plus 1) of a mismatch, 31 the byte read there.

DEF rP1    EQU $FF00
DEF rIE    EQU $FFFF
DEF rLCDC  EQU $FF40
DEF rSTAT  EQU $FF41
DEF rSCY   EQU $FF42
DEF rSCX   EQU $FF43
DEF rLY    EQU $FF44
DEF rBGP   EQU $FF47
DEF rKEY1  EQU $FF4D
DEF rVBK   EQU $FF4F
DEF rBCPS  EQU $FF68
DEF rBCPD  EQU $FF69
DEF rPROBE EQU $FF7F
DEF rOPT   EQU $FF7E

DEF INFO     EQU $D000
DEF SUMS     EQU INFO + $400
DEF wBuf     EQU $D800
DEF wCur     EQU $D900
DEF wVar     EQU $D902
DEF wDstBank EQU $D903
DEF wSel     EQU $D904
DEF wCfg     EQU $D905
DEF wSum     EQU $D906
DEF wRes     EQU $D908
DEF wLiveEn  EQU $D90A
DEF wLiveRB  EQU $D90B
DEF wLeak    EQU $D910
DEF wBad     EQU $D918

; ITER: repeats of the bank test (a short run for the simulator has fewer)
IF !DEF(ITER)
DEF ITER EQU 256
ENDC

MACRO SETCUR ; row, column
    ld a, LOW($9800 + (\1) * 32 + (\2))
    ld [wCur], a
    ld a, HIGH($9800 + (\1) * 32 + (\2))
    ld [wCur + 1], a
ENDM

MACRO SAYC ; "text"
    call PrintInline
    db \1, 0
ENDM

MACRO SAY ; row, column, "text"
    SETCUR \1, \2
    SAYC \3
ENDM

MACRO FLASHID ; address 1, address 2, data 1, data 2
    ld a, \3
    ld [\1], a
    ld a, \4
    ld [\2], a
    ld a, $90
    ld [\1], a
    ld hl, $0000
    ld b, 4
    call CopyB
    ld a, $F0
    ld [$0000], a
    call Delay
ENDM

SECTION "entry", ROM0[$100]
    nop
    jp Start
    ds $150 - @, 0

SECTION "main", ROM0[$150]
Start:
    di
    ld sp, $FFFE
    ldh a, [rLCDC]
    bit 7, a
    jr z, .off
.wv
    ldh a, [rLY]
    cp 144
    jr c, .wv
.off
    xor a
    ldh [rLCDC], a
    ld a, 1
    ldh [rVBK], a
    ld hl, $9800
    ld bc, $0400
    call Fill0
    xor a
    ldh [rVBK], a
    ld hl, $9800
    ld bc, $0400
    call Fill0
    ld hl, Font
    ld de, $8000
    ld bc, 64 * 8
.font
    ld a, [hl+]
    ld [de], a
    inc de
    ld [de], a
    inc de
    dec bc
    ld a, b
    or c
    jr nz, .font
    ld a, $80
    ldh [rBCPS], a
    ld a, $FF
    ldh [rBCPD], a
    ld a, $7F
    ldh [rBCPD], a
    xor a
REPT 6
    ldh [rBCPD], a
ENDR
    ld a, $FC
    ldh [rBGP], a
    xor a
    ldh [rSCY], a
    ldh [rSCX], a
    ld hl, $D000
    ld bc, $0A00
    call Fill0
    ld hl, RamRom
    ld de, RamStart
    ld bc, RamEnd - RamStart
.code
    ld a, [hl+]
    ld [de], a
    inc de
    dec bc
    ld a, b
    or c
    jr nz, .code
    ld a, $91
    ldh [rLCDC], a
    jp RamEntry

Fill0:
    xor a
    ld [hl+], a
    dec bc
    ld a, b
    or c
    jr nz, Fill0
    ret

Font:
INCLUDE "font.inc"

RamRom:
LOAD "ram code", WRAM0[$C000]
RamStart:
RamEntry:
    SAY 0, 0, "GBC PLUS PROBE 2"
    ld hl, Magic
    ld de, INFO
    ld b, 10
    call CopyB
    xor a
    ld [wVar], a
    ldh [rOPT], a
    call LiveOn

    ; ---- header, and the reference bytes before anything else touches the cartridge
    ld hl, $0100
    ld de, INFO + $20
    ld b, $50
    call CopyB
    ld hl, $0000
    ld de, INFO + $78
    ld b, 4
    call CopyB
    ld a, $0A
    ld [$0000], a
    ld de, INFO + $80
    ld c, 0
.ref1
    ld a, c
    ld [$4000], a
    ld hl, $A000
    ld b, 16
    call CopyB
    inc c
    ld a, c
    cp 4
    jr nz, .ref1
    ld c, 0
.ref2
    ld a, c
    ld [$4000], a
    ld hl, $BF80
    ld b, 16
    call CopyB
    inc c
    ld a, c
    cp 4
    jr nz, .ref2
    ld hl, INFO + $C0
    ld a, [hl]
    ld [INFO + $11], a
    ld d, a
    ld b, 64
    ld e, 1
.guard
    ld a, [hl+]
    cp d
    jr z, .guardn
    ld e, 0
.guardn
    dec b
    jr nz, .guard
    ld a, e
    ld [INFO + $12], a

    SAY 1, 0, "COPY RAM "
    ld a, $0A
    ld [wLiveEn], a
    ld c, 0
.ram
    ld a, c
    ld [$4000], a
    ld [wLiveRB], a
    add 2
    ld [wDstBank], a
    push bc
    ld hl, $A000
    ld de, $A000
    ld b, $20
    call CopyPages
    pop bc
    ld a, c
    add "0"
    call PutC
    inc c
    ld a, c
    cp 4
    jr nz, .ram
    xor a
    ld [wLiveEn], a
    ld [wLiveRB], a
    ld [$4000], a
    ld [$0000], a
    ld a, 1
    call SaveInfo

    SAYC " ROM"
    xor a
    ld [wDstBank], a
    ld hl, $0000
    ld de, $A000
    ld b, $20
    call CopyPages
    ld a, 1
    ld [wDstBank], a
    ld de, $A000
    ld b, $20
    call CopyPages
    ld a, 2
    call SaveInfo

    ; ---- sixteen runs: four timings, two speeds, pins from logic or from flip-flops
    SAY 1, 0, "TESTS               "
    xor a
    ld [wCfg], a
.cfg
    ld a, [wCfg]
    or a
    jr z, .nospeed
    and 3
    call z, ToggleSpeed
.nospeed
    ld a, [wCfg]
    and 3
    ld e, a
    ld d, 0
    ld hl, Timings
    add hl, de
    ld a, [hl]
    ld [wVar], a
    ld a, [wCfg]
    swap a
    rlca
    and 1
    ldh [rOPT], a
    call LiveOn
    ; result pointer = INFO + $100 + 32 * run
    ld a, [wCfg]
    ld l, a
    ld h, 0
REPT 5
    add hl, hl
ENDR
    ld a, h
    add HIGH(INFO + $100)
    ld h, a
    ld a, l
    ld [wRes], a
    ld a, h
    ld [wRes + 1], a
    ld a, [wVar]
    ld [hl+], a
    ld a, [wCfg]
    srl a
    srl a
    ld [hl+], a
    push hl
    call TestBanks
    pop hl
    ld [hl+], a
    ld b, a
    ld a, [INFO + $12]
    or a
    jr z, .nowrite
    ld a, b                 ; bank switching wrong: leave the RAM alone
    or a
    jr nz, .nowrite
    call TestWrite
.nowrite
    call TestLeak
    call TestMore
    xor a
    ld [$4000], a
    ld [$0000], a
    call PrintRun
    ld a, 5
    call SaveInfo
    ld a, [wCfg]
    inc a
    ld [wCfg], a
    cp 16
    jp nz, .cfg
    call ToggleSpeed

    xor a
    ld [wVar], a
    ldh [rOPT], a
    ld a, 6
    call SaveInfo
    SAY 1, 0, "DONE. PHOTO, THEN A "
    xor a
    ldh [rPROBE], a
    ld [wCfg], a
    call WaitA
.page
    call ShowPage
    call WaitA
    ld a, [wCfg]
    inc a
    cp 6
    jr c, .pg
    xor a
.pg
    ld [wCfg], a
    jr .page

Magic:
    db "GBCPROBE02"
Timings:
    db $0, $3, $7, $F

; The cartridge shows RAM bank 1. For a while this program works on its own save RAM only
; (pins driven, no access meant for the cartridge), then looks whether bank 1 still reads as
; at the start. Writes: how often not, the first four bytes read then, and how often setting
; RAM enable and bank again did not bring them back.
TestLeak:
    ld a, $0A
    ld [$0000], a
    ld a, 1
    ld [$4000], a
    xor a
    ld hl, wLeak
REPT 7
    ld [hl+], a
ENDR
    ld b, ITER / 4
.ep
    call LiveOff
    ld a, $0A
    ld [$0000], a
    ld a, 7
    ld [$4000], a
    ld hl, $BF80
    ld c, 16
    ld a, $FF
.w
    ld [hl+], a
    dec c
    jr nz, .w
    xor a
    ld [$0000], a
    call LiveOn
    call CmpBank1
    jr z, .ok
    ld hl, wLeak
    inc [hl]
    ld a, [wLeak + 6]
    or a
    jr nz, .again
    inc a
    ld [wLeak + 6], a
    ld hl, $A000
    ld de, wLeak + 1
    push bc
    ld b, 4
    call CopyB
    pop bc
.again
    ld a, $0A
    ld [$0000], a
    ld a, 1
    ld [$4000], a
    call CmpBank1
    jr z, .ok
    ld hl, wLeak + 5
    inc [hl]
.ok
    dec b
    jr nz, .ep
    ld a, [wRes]
    add 8
    ld e, a
    ld a, [wRes + 1]
    ld d, a
    ld hl, wLeak
    ld b, 6
    jp CopyB

; Z if A000-A00F is what bank 1 held at the start
CmpBank1:
    ld hl, INFO + $90
    ld de, $A000
    ld c, 16
.l
    ld a, [de]
    cp [hl]
    ret nz
    inc hl
    inc e
    dec c
    jr nz, .l
    ret

; four bytes of A000 each: RAM switched off (the 50 written for that is what an undriven bus
; would give back), bank 4, bank 8; then the flash ID
TestMore:
    ld a, [wRes]
    add 14
    ld e, a
    ld a, [wRes + 1]
    ld d, a
    ld a, 1
    ld [$4000], a
    ld a, $50
    ld [$0000], a
    ld hl, $A000
    ld b, 4
    call CopyB
    ld a, $0A
    ld [$0000], a
    ld a, 4
    ld [$4000], a
    ld hl, $A000
    ld b, 4
    call CopyB
    ld a, 8
    ld [$4000], a
    ld hl, $A000
    ld b, 4
    call CopyB
    xor a
    ld [$4000], a
    FLASHID $0AAA, $0555, $AA, $55
    ld a, [wBad]
    ld [de], a
    inc de
    ld a, [wBad + 1]
    ld [de], a
    ret

; waits until A is let go and pressed again
WaitA:
    ld a, $10
    ldh [rP1], a
    call Delay
.rel
    ldh a, [rP1]
    bit 0, a
    jr z, .rel
    ld b, 40
.deb
    call Delay
    dec b
    jr nz, .deb
.prs
    ldh a, [rP1]
    bit 0, a
    jr nz, .prs
    ret

; 128 bytes of the info page, page [wCfg]
ShowPage:
    SAY 0, 0, "VALUES "
    ld a, [wCfg]
    inc a
    call PutHexDigit
    SAYC "/6 A: NEXT  "
    ld a, [wCfg]
    ld h, a
    ld l, 0
    srl h
    rr l
    ld a, h
    add HIGH(INFO)
    ld h, a
    ld b, 16
    ld c, 1
.row
    push hl
    ld l, c
    ld h, 0
REPT 5
    add hl, hl
ENDR
    ld a, h
    add $98
    ld [wCur + 1], a
    ld a, l
    ld [wCur], a
    pop hl
    ld a, h
    sub HIGH(INFO)
    call PutHexDigit
    ld a, l
    call PutHex
    ld a, ":"
    call PutC
    ld d, 8
.byte
    ld a, [hl+]
    call PutHex
    dec d
    jr nz, .byte
    inc c
    dec b
    jr nz, .row
    SAY 17, 0, "QUIT FROM THE MENU. "
    ret


; ---------------------------------------------------------------------------
LiveOn:
    ld a, [wVar]
    or $A0
    ldh [rPROBE], a
    jp Delay

LiveOff:
    ld a, [wVar]
    or $B0
    ldh [rPROBE], a
    ret

Delay:
    xor a
.l
    dec a
    jr nz, .l
    ret

; switches between normal and double speed
ToggleSpeed:
    ld a, $30
    ldh [rP1], a
    xor a
    ldh [rIE], a
    inc a
    ldh [rKEY1], a
    stop
    ret

; B bytes from HL to DE
CopyB:
    ld a, [hl+]
    ld [de], a
    inc de
    dec b
    jr nz, CopyB
    ret

; B pages of 256 bytes from HL (cartridge, or this program's RAM) to DE in bank [wDstBank]
; of this program's save RAM
CopyPages:
    push de
    ld de, wBuf
    ld c, 0
.rd
    ld a, [hl+]
    ld [de], a
    inc e
    dec c
    jr nz, .rd
    pop de
    push hl
    call LiveOff
    ld a, $0A
    ld [$0000], a
    ld a, [wDstBank]
    ld [$4000], a
    ld hl, wBuf
    ld c, 0
.wr
    ld a, [hl+]
    ld [de], a
    inc de
    dec c
    jr nz, .wr
    xor a
    ld [$0000], a
    call LiveOn
    ld a, [wLiveEn]
    ld [$0000], a
    ld a, [wLiveRB]
    ld [$4000], a
    pop hl
    dec b
    jr nz, CopyPages
    ret

; A = phase. Info page to bank 6 of this program's save RAM
SaveInfo:
    ld [INFO + $10], a
    ld a, 6
    ld [wDstBank], a
    ld hl, INFO
    ld de, $A000
    ld b, 8
    jp CopyPages

; A = how often (of 1024 bank switches) the first sixteen bytes of a RAM bank were not the
; ones read at the start
TestBanks:
    ld a, $0A
    ld [$0000], a
    xor a
    ld [wBad], a
    ld [wBad + 1], a
    ld d, 0
    ld e, LOW(ITER)
.it
    ld c, 0
.bk
    ld a, c
    ld [$4000], a
    swap a
    add LOW(INFO + $80)
    ld l, a
    ld h, HIGH(INFO + $80)
    push de
    ld de, $A000
    ld b, 16
.cm
    ld a, [de]
    cp [hl]
    jr nz, .bad
    inc hl
    inc e
    dec b
    jr nz, .cm
    pop de
    jr .next
.bad
    ld b, a
    ld a, [wBad]
    or a
    jr nz, .badn
    ld a, c
    inc a
    ld [wBad], a            ; first bank (plus 1) that read differently, and the byte read
    ld a, b
    ld [wBad + 1], a
.badn
    pop de
    inc d
    jr nz, .next
    dec d
.next
    inc c
    ld a, c
    cp 4
    jr nz, .bk
    dec e
    jr nz, .it
    ld a, d
    ret

; HL = result pointer (four bytes and a flag are written). RAM is enabled.
TestWrite:
    xor a
    ld [$4000], a
    push hl
    ld b, 0
    ld c, $5A
    ld e, 17
    push bc
    call WrPat
    pop bc
    call RdPat
    pop hl
    ld [hl+], a
    push hl
    ld b, 0
    ld c, $A5
    ld e, 17
    push bc
    call WrPat
    pop bc
    call RdPat
    pop hl
    ld [hl+], a
    push hl
    ld a, [INFO + $11]
    ld b, a
    ld c, 0
    ld e, 0
    push bc
    call WrPat
    pop bc
    call RdPat
    pop hl
    ld [hl+], a
    push hl
    ld a, 1
    ld [wSel], a
    xor a
    ld [wSum], a
.other
    ld a, [wSel]
    ld [$4000], a
    ld a, [INFO + $11]
    ld b, a
    ld c, 0
    ld e, 0
    call RdPat
    ld hl, wSum
    add [hl]
    ld [hl], a
    ld a, [wSel]
    inc a
    ld [wSel], a
    cp 4
    jr nz, .other
    xor a
    ld [$4000], a
    pop hl
    ld a, [wSum]
    ld [hl+], a
    ld a, 1
    ld [hl+], a
    ret

; BF80-BF8F: byte i = (B + i * E) xor C
WrPat:
    ld hl, $BF80
.l
    ld a, b
    xor c
    ld [hl+], a
    ld a, b
    add e
    ld b, a
    ld a, l
    cp $90
    jr nz, .l
    ret

; A = number of bytes of BF80-BF8F that are not the pattern
RdPat:
    ld hl, $BF80
    ld d, 0
.l
    ld a, b
    xor c
    cp [hl]
    jr z, .ok
    inc d
.ok
    inc hl
    ld a, b
    add e
    ld b, a
    ld a, l
    cp $90
    jr nz, .l
    ld a, d
    ret

; one line for the run [wCfg]: timing, speed, pins (C logic, R flip-flops), R: bank mismatches,
; W: write errors, L: how often the cartridge lost its state
PrintRun:
    ld a, [wCfg]
    add 2
    ld l, a
    ld h, 0
REPT 5
    add hl, hl
ENDR
    ld a, h
    add $98
    ld [wCur + 1], a
    ld a, l
    ld [wCur], a
    ld a, [wRes]
    ld l, a
    ld a, [wRes + 1]
    ld h, a
    ld a, [hl+]
    call PutHexDigit
    ld a, [hl]
    bit 0, a
    ld a, "N"
    jr z, .sp
    ld a, "D"
.sp
    call PutC
    ld a, [hl+]
    bit 1, a
    ld a, "C"
    jr z, .pin
    ld a, "R"
.pin
    call PutC
    SAYC " R:"
    ld a, [hl+]
    call PutHex
    SAYC " W:"
    ld a, [hl+]
    add [hl]
    inc hl
    add [hl]
    inc hl
    add [hl]
    inc hl
    ld b, a
    ld a, [hl+]
    or a
    jr nz, .ran
    SAYC "--"
    jr .leak
.ran
    ld a, b
    call PutHex
.leak
    SAYC " L:"
    ld a, [hl]
    jp PutHex

; prints the text that follows the call. Keeps BC, DE, HL.
PrintInline:
    push hl
    ld hl, sp + 2
    ld a, [hl+]
    ld h, [hl]
    ld l, a
.l
    ld a, [hl+]
    or a
    jr z, .e
    call PutC
    jr .l
.e
    push de
    ld d, h
    ld e, l
    ld hl, sp + 4
    ld [hl], e
    inc hl
    ld [hl], d
    pop de
    pop hl
    ret

PutHex:
    push af
    swap a
    call PutHexDigit
    pop af
PutHexDigit:
    and $0F
    cp 10
    jr c, .n
    add 7
.n
    add "0"
; A = character. Keeps BC, DE, HL.
PutC:
    push hl
    push af
    ld hl, wCur
    ld a, [hl+]
    ld h, [hl]
    ld l, a
.w
    ldh a, [rSTAT]
    and 2
    jr nz, .w
    pop af
    sub $20
    ld [hl+], a
    ld a, l
    ld [wCur], a
    ld a, h
    ld [wCur + 1], a
    pop hl
    ret
RamEnd:
ENDL
