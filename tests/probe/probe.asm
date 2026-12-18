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
;   C000-C7FF  info page (below)
;   10000-1FFFF up to four ROM banks beyond bank 127 that are neither empty nor a mirror
;
; Info page: 000 "GBCPROBE01", 010 phase reached, 011 value of the unused RAM bytes, 012 1 = they
; are unused, 020 header 0100-014F, 070 numbers of the four extra banks, 078 ROM 0000-0003,
; 080 RAM A000-A00F of banks 0-3, 0C0 RAM BF80-BF8F of banks 0-3, 100 results (32 bytes for each
; of eight runs: timing, speed, bank mismatches, write errors pattern 1, pattern 2, restore,
; other banks touched, 1 = write test ran, ..., 16: four ID reads of four bytes), 400 sum of
; every ROM bank (16 bit, low byte first).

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

; BANKSTEP: only every n-th bank is summed (a short run for the simulator)
IF !DEF(BANKSTEP)
DEF BANKSTEP EQU 1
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
    SAY 0, 0, "GBC PLUS PROBE 1"
    ld hl, Magic
    ld de, INFO
    ld b, 10
    call CopyB
    ld hl, INFO + $70
    ld a, $FF
REPT 8
    ld [hl+], a
ENDR
    xor a
    ld [wVar], a
    call LiveOn

    ; ---- header
    ld hl, $0100
    ld de, INFO + $20
    ld b, $50
    call CopyB
    ld hl, $0000
    ld de, INFO + $78
    ld b, 4
    call CopyB
    SETCUR 1, 0
    ld hl, INFO + $54
    ld b, 16
.title
    ld a, [hl+]
    cp $20
    jr c, .dot
    cp $60
    jr c, .put
.dot
    ld a, "."
.put
    call PutC
    dec b
    jr nz, .title
    SAY 2, 0, "TYP "
    ld a, [INFO + $67]
    call PutHex
    SAYC " ROM "
    ld a, [INFO + $68]
    call PutHex
    SAYC " RAM "
    ld a, [INFO + $69]
    call PutHex

    ; ---- save RAM: reference bytes, then all four banks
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

    SAY 3, 0, "RAM COPY "
    ld c, 0
.ram
    ld a, c
    ld [$4000], a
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
    ld [$4000], a
    ld [$0000], a
    ld a, 1
    call SaveInfo

    ; ---- ROM bank 0
    SAY 4, 0, "ROM COPY "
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
    SAYC "0"
    ld a, 2
    call SaveInfo

    ; ---- sum of every bank
    SAY 5, 0, "SUMS "
    call ToggleSpeed
    ld bc, 0
.sums
    ld a, b
    ld [$3000], a
    ld a, c
    ld [$2100], a
    and $0F
    jr nz, .sumsnp
    SETCUR 5, 5
    ld a, b
    call PutHex
    ld a, c
    call PutHex
.sumsnp
    push bc
    call SumBank
    pop bc
    ld h, b
    ld l, c
    add hl, hl
    ld a, h
    add HIGH(SUMS)
    ld h, a
    ld [hl], e
    inc hl
    ld [hl], d
    ld hl, BANKSTEP
    add hl, bc
    ld b, h
    ld c, l
    ld a, b
    cp 2
    jr nz, .sums
    call ToggleSpeed
    ld a, 3
    call SaveInfo

    ; ---- up to four banks beyond 127 that hold something of their own
    SAY 6, 0, "EXTRA "
    xor a
    ld [wSel], a
    ld bc, 128
.extra
    ld h, b
    ld l, c
    call GetSum
    ld a, d
    or e
    jp z, .exnext           ; all zero, or never summed
    ld a, d
    cp $C0
    jr nz, .ex1
    ld a, e
    or a
    jp z, .exnext           ; all FF
.ex1
    ld a, e
    ld [wSum], a
    ld a, d
    ld [wSum + 1], a
    ld h, 0
    ld a, c
    and $7F
    ld l, a
    call GetSum
    call CmpSum
    jp z, .exnext           ; mirror of the first 2 MiB
    ld a, b
    or a
    jr z, .extake
    ld h, 0
    ld l, c
    call GetSum
    call CmpSum
    jp z, .exnext           ; mirror of the first 4 MiB
.extake
    ld a, [wSel]
    add a
    add LOW(INFO + $70)
    ld l, a
    ld h, HIGH(INFO + $70)
    ld [hl], c
    inc hl
    ld [hl], b
    ld a, b
    ld [$3000], a
    ld a, c
    ld [$2100], a
    ld a, b
    call PutHexDigit
    ld a, c
    call PutHex
    ld a, " "
    call PutC
    push bc
    ld a, [wSel]
    add a
    add 8
    ld [wDstBank], a
    ld hl, $4000
    ld de, $A000
    ld b, $20
    call CopyPages
    ld a, [wDstBank]
    inc a
    ld [wDstBank], a
    ld de, $A000
    ld b, $20
    call CopyPages
    pop bc
    ld a, [wSel]
    inc a
    ld [wSel], a
    cp 4
    jr z, .exdone
.exnext
    inc bc
    ld a, b
    cp 2
    jp nz, .extra
.exdone
    xor a
    ld [$3000], a
    inc a
    ld [$2100], a
    ld a, 4
    call SaveInfo

    ; ---- four timings at both speeds
    xor a
    ld [wCfg], a
.cfg
    ld a, [wCfg]
    cp 4
    call z, ToggleSpeed
    ld a, [wCfg]
    and 3
    ld e, a
    ld d, 0
    ld hl, Timings
    add hl, de
    ld a, [hl]
    ld [wVar], a
    call LiveOn
    ; result pointer = INFO + $100 + 32 * run
    ld a, [wCfg]
    swap a
    add a
    ld l, a
    ld h, HIGH(INFO + $100)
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
    ld a, [INFO + $12]
    or a
    jr z, .nowrite
    ld a, [hl-]             ; bank switching wrong: leave the RAM alone
    ld a, [hl+]
    or a
    jr nz, .nowrite
    call TestWrite
.nowrite
    call TestFlash
    xor a
    ld [$4000], a
    ld [$0000], a
    call PrintRun
    ld a, 5
    call SaveInfo
    ld a, [wCfg]
    inc a
    ld [wCfg], a
    cp 8
    jp nz, .cfg
    call ToggleSpeed

    xor a
    ld [wVar], a
    ld a, 6
    call SaveInfo
    SAY 16, 0, "DONE. PHOTO, THEN A"
    SAY 17, 0, "FOR VALUES (4 PAGES)"
    xor a
    ldh [rPROBE], a
    ld [wCfg], a
    call WaitA
.page
    call ShowPage
    call WaitA
    ld a, [wCfg]
    inc a
    and 3
    ld [wCfg], a
    jr .page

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
    SAYC "/4 A: NEXT  "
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

Magic:
    db "GBCPROBE01"
Timings:
    db $0, $3, $7, $F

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

; DE = 16 bit sum of 4000-7FFF
SumBank:
    ld hl, $4000
    ld de, 0
.l
REPT 4
    ld a, [hl+]
    add e
    ld e, a
    jr nc, .n\@
    inc d
.n\@
ENDR
    bit 7, h
    jr z, .l
    ret

; DE = sum of bank HL
GetSum:
    add hl, hl
    ld a, h
    add HIGH(SUMS)
    ld h, a
    ld e, [hl]
    inc hl
    ld d, [hl]
    ret

; Z if DE = [wSum]
CmpSum:
    ld a, [wSum]
    cp e
    ret nz
    ld a, [wSum + 1]
    cp d
    ret

; A = how often (of 1024 bank switches) the first sixteen bytes of a RAM bank were not the
; ones read at the start
TestBanks:
    ld a, $0A
    ld [$0000], a
    ld d, 0
    ld e, 0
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

; flash "read ID" in four common spellings; four bytes of ROM 0000-0003 after each
TestFlash:
    ld a, [wRes]
    add 16
    ld e, a
    ld a, [wRes + 1]
    ld d, a
    FLASHID $0555, $02AA, $AA, $55
    FLASHID $0AAA, $0555, $AA, $55
    FLASHID $0555, $02AA, $A9, $56
    FLASHID $0AAA, $0555, $A9, $56
    ret

; one line for the run [wCfg]: timing, speed, R: bank mismatches, W: write errors, I: flash ID
PrintRun:
    ld a, [wCfg]
    add 7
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
    ld a, [hl+]
    or a
    ld a, "N"
    jr z, .sp
    ld a, "D"
.sp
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
    ld a, [hl]
    or a
    jr nz, .ran
    SAYC "--"
    jr .id
.ran
    ld a, b
    call PutHex
.id
    SAYC " I:"
    ld a, [wRes]
    add 16
    ld l, a
    ld a, [wRes + 1]
    ld h, a
    ld b, 4
.find
    ld a, [INFO + $78]
    cp [hl]
    jr nz, .found
    inc hl
    ld a, [INFO + $79]
    cp [hl]
    dec hl
    jr nz, .found
    inc hl
    inc hl
    inc hl
    inc hl
    dec b
    jr nz, .find
    SAYC "----"
    ret
.found
    ld a, [hl+]
    call PutHex
    ld a, [hl]
    jp PutHex

; ---------------------------------------------------------------------------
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
