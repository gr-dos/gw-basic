# GW-BASIC OEM interface

Microsoft's source calls 63 routines that no module defines (`docs/symbols.md`). An OEM (a PC maker) supplied them for its machine. This document records what each one must do, as worked out from the callers in the prepared tree (`build/src`, after `scripts/prepare-tree`). Line numbers are those of that tree. The routines in `src/oem/` are written from this document. They are our own code: no OEM implementation was copied or consulted.

Where the source says nothing and a contract is our reading of what the callers do, it is marked *(inferred)*.

## Conventions

- **Registers.** Unless stated, a routine keeps every register except its results and the flags. Many callers keep values in registers across a call without saving them, so this matters.
- **Segments.** BASIC runs with `DS = ES = SS` = its data segment (`DSEG`), and the routines may rely on it. A routine that changes `ES` or `DS` restores it.
- **Flags as results.** Several routines answer in `ZF` or `CF`. `OR SP,SP` sets ZF clear (SP is never 0) and clears CF; `CMP SP,SP` sets ZF.
- **Screen positions** are 1-based, `DH` = column and `DL` = row (SCNDRV.ASM:1171-1173).

## Start-up and link order

`BIBOOT` is the entry point. It copies the PSP into `CS:0` and jumps to `START` at `CS:100h`, which `GWDATA` defines (GWDATA.ASM:181-204). `INIT` (GWINIT.ASM:65-123) then makes the data segment `CS + BEGDSG/16`, where `BEGDSG` must be the first label of `DSEG` (GWDATA.ASM:614-626). So:

- `GWDATA` links first and `BIBOOT` last (it also defines `LSTVAR`, the last data label).
- Code linked after `ITSA86` is discarded once start-up is done: its space becomes the COM buffer and the moved data segment (ITSA86.ASM:22-26). The OEM modules, which run all the time, link before `ITSA86`.

Start-up calls, in order (GWINIT.ASM, ITSA86.ASM): `GWINI`, `DONOTE` (reset), `CSRDSP` (via the keyboard's init), `SETCBF`, `GETHED` and the banner, `FKYADV` and the key line, then `SEGINI`, `GRPSIZ`, `GETFBC` and `SETATR` (via `CLEARC`), and the "Bytes free" line. An error before start-up is complete prints "Error detected in command line" and exits to DOS (GWINIT.ASM:432-449).

`SCNSWI` (screen size) and `SCNCLR` (clear, home, key line) are PUBLIC in SCNDRV but called by no Microsoft module. They are for the OEM: `GWINI` must call both, because the screen editor's size and line table are otherwise uninitialised (GWRAM.ASM:286-304).

## Screen (OEMSCN)

| Routine | Entry | Exit | Notes |
| --- | --- | --- | --- |
| `SCROUT` | AX = character (AH = 0), DH, DL = position | CF = 0 | Writes in the current attribute; does not move the cursor (SCNDRV.ASM:341). CF = 1 would start an escape sequence (SCNDRV.ASM:1114-1116), which this build does not use (`ESCCTL=0`, OEM.H) |
| `SCRINP` | DH, DL = position; CF = 1 if from `SCREEN()` | AX = character (AH = 0), CF = 0 | The editor reads typed lines back from the screen with it (SCNDRV.ASM:979) |
| `SCROLL` | AH, AL = source column, row; BH, BL = destination; CH = columns, CL = rows | — | Copies a rectangle. Source and destination overlap in every direction (scrolling, inserting and deleting characters), so it must copy like `memmove` *(inferred)*. Callers clear what is uncovered |
| `CLREOL` | DH, DL = position | — | Blanks to the end of the row (SCNDRV.ASM:799, GWSTS.ASM:1477) |
| `CLRSCN` | CF = 1: AL = `CLS` argument | — | `CLS` and `^L`. Neither caller resets the editor, so it calls `SCNCLR` *(inferred)* |
| `PRTMAP`, `EDTMAP` | AX = character; CF = 1 if AH ≠ 0 | ZF = 1: ignore. Otherwise AH = 0FFh: editor function AL; else print AX | Every character printed passes through one of them: `EDTMAP` while a line is edited, `PRTMAP` otherwise (SCNDRV.ASM:1061-1072). A control character is only acted on if the map makes it a function (`FUNTAB`, SCNDRV.ASM:1005-1037) |
| `FKYADV` | ZF = 1: first set of keys; ZF = 0: next set | ZF = 1: past the last set | Function key line (SCNDRV.ASM:822-827, GWSTS.ASM:1396-1401) |
| `FKYFMT` | — | BX → 3 bytes in DSEG: characters per key, keys, first key | GWSTS.ASM:1554-1566. 6 characters × 10 keys fills 80 columns |
| `SWIDTH` | AL = width, CL = height | CF = 1: illegal | `WIDTH` |
| `CSRATR` | AL, BL, CL = `LOCATE` cursor, start, stop | CF = 1: illegal | |
| `SCRATR` | AL = column, BL = row | BX = attribute | `SCREEN(r,c,1)` |
| `SCRSTT`, `SETCLR` | BX → count byte, then 2 bytes a parameter: 0 if omitted, value | CF = 1: illegal | `SCREEN`, `COLOR` (GWSTS.ASM:238-250, 339-385) |
| `GETFBC` | CF = 1: graphics colours | AL = foreground, BL = background | Keeps CX, DX, SI: the key line keeps counts and a pointer in them (GWSTS.ASM:1495-1522) |
| `SETFBC` | AL = foreground, BL = background | — | The key line swaps them for reverse video (GWSTS.ASM:1615-1621) |
| `LCPY` | DL = argument | CF = 1: illegal | `LCOPY` |

## Keyboard (OEMKYB)

`KEYINP` returns keys in BASIC's own encoding (GIOKYB.ASM:352-419):

| Flags | Registers | Meaning |
| --- | --- | --- |
| ZF = 1 | | No key; must not wait |
| ZF = 0, CF = 0 | AL | A character. Not 00h, 80h, FEh or FFh, which have other meanings |
| ZF = 0, CF = 0, AL = FEh | DX | A three-byte key: FEh, DH, DL |
| ZF = 0, CF = 1 | AX | A two-byte key: AH = FFh for an editor function (AL as in `FUNTAB`; FF03h is Ctrl-Break, FF13h pause), AH = 80h for a function key (AL = 20h + n) |

A one-byte CR ends the input line (SCNEDT.ASM:180-181). ESC is never passed as a character, because the screen editor would start an escape sequence with it (SCNDRV.ASM:1055-1056).

| Routine | Entry | Exit | Notes |
| --- | --- | --- | --- |
| `KEYINP` | — | as above | Keeps SI, DI, BP, DS, ES (GIOKYB.ASM:317, 346-351) |
| `POLLEV` | — | ZF = 0: poll keys, pen, joystick, COM | Called before every statement (GWSTS.ASM:996-1016), by `CHKINT`, which saves no register around it, so it must keep them all. Returning ZF = 0 when a key is waiting lets Ctrl-Break stop a program |
| `INKMAP`, `INFMAP` | a key as from `KEYINP`, with its flags | ZF = 1: drop; CF = 1: two bytes AH, AL; else AL | What `INKEY$` and `INPUT$` return (GIOKYB.ASM:238, 821) |
| `MAPSUP` | AL = letter of an Alt-letter key (80h, letter) | CH = keyword number; 0: none | Only reached if `KEYINP` makes such keys (GIOKYB.ASM:642) |
| `CSRDSP` | AL = cursor: 0 off, 1 insert, 2 overwrite, 3 `LOCATE`'s | — | Keeps all but AX (GIOKYB.ASM:874). DX is not reliable on every path, so the position is read from `CSRY`, `CSRX` *(inferred)* |

## Start-up, exit, memory (OEMINI)

| Routine | Entry | Exit | Notes |
| --- | --- | --- | --- |
| `GWINI` | start-up, ~128-byte stack | — | Sets up the screen: `SCNSWI`, `SCNCLR` |
| `GETHED` | — | BX = CS offset of a 0-terminated string; ZF = 0: always show the banner | Microsoft's line follows it after CR LF (GWINIT.ASM:394-415) |
| `SETCBF` | CX = COM buffer paragraph, DX = `/C:` size, ZF = 0 if given | DX = buffer size, CF = 1: out of memory | Keeps CX (ITSA86.ASM:218-232) |
| `SEGINI` | DS = the moved data segment, interrupts off | — | For interrupt handlers that keep a copy of DS |
| `GWTERM` | — | — | `SYSTEM`, before returning to DOS. Undo anything `GWINI` hooked, and give DOS back a visible cursor: `CSRDSP` may have hidden it or changed its shape |
| `PEKFLT`, `POKFLT` | ES:BX (PEEK); ES:DX, AL (POKE) | ZF = 0: as normal; ZF = 1: PEEK value in AL, or skip the POKE | GWMAIN.ASM:3042-3074 |

## Devices (OEMDEV)

| Routine | Exit on failure | Notes |
| --- | --- | --- |
| `INICOM`, `STACOM`, `RECCOM`, `SNDCOM`, `TRMCOM` | AH = 3, "Device Timeout" | AH is the error code (GIOCOM.ASM:175-193): 1 overflow, 2 parity, 3-5 timeout, 6+ I/O error. If `INICOM` fails, no COM file opens |
| `SNDLPT` | AH = 1, "Device Unavailable" | AL = byte, AH = printer; 2 timeout, 3 out of paper (GIOLPT.ASM:253-281) |
| `DONOTE` | CF = 1: illegal | AL = voice (255 = reset), CX = Hz, DX = length in 2.5 ms units (GWSTS.ASM:548-550, 728-730) |
| `RDPEN` | | AL = 0: BX ≠ 0 if the pen was used; 1-9: `PEN(n)`; 254, 255: on, off. Keeps DX |
| `RDSTIK` | CF = 1: illegal | BX = `STICK(AL)` |
| `RDTRIG` | | AL = 1 if trigger AL is (AH = 1: was) pressed |

## Graphics (OEMGRP)

The graphics routines work on one "current point" C, kept by the OEM in 3 bytes: an address and a bit mask (`FETCHC` returns them in BX, AL). `PIXSIZ` returning 0 ("no graphics") makes `PSET`, `PRESET`, `LINE`, `CIRCLE`, `PAINT`, `DRAW`, `GET` and `PUT` give "Illegal function call" before any other graphics routine is called (GENGRP.ASM:255, ADVGRP.ASM:869, 1104). Three are reached anyway: `GRPSIZ` and `SETATR` on every `CLEAR`, `NEW` and `RUN` (GENGRP.ASM:541-565), and `SCALXY`, `FETCHC`, `STOREC` from `POINT` (GENGRP.ASM:191-227).

| Routine | Entry | Exit |
| --- | --- | --- |
| `PIXSIZ` | — | AL = bits per pixel, 0: none. Keeps BX |
| `GRPSIZ` | — | CX = largest X, DX = largest Y |
| `SETATR` | AL = attribute | CF = 1: illegal |
| `SCALXY` | CX = X, DX = Y | clipped; CF = 0: the point was off the screen |
| `MAPXYC` | CX, DX = point | C = that point |
| `FETCHC`, `STOREC` | (STOREC) AL = mask, BX = address | (FETCHC) the same. Keep CX, DX |
| `SETC`, `READC` | — | set C to the attribute; (READC) AL = its attribute. `SETC` keeps CX, DX (the line loop, GWSTS.ASM:484-494) |
| `NSETCX` | BX = count | set that many points rightwards from C |
| `UPC`, `DOWNC`, `LEFTC`, `RIGHTC` | — | move C one point. Keep CX, DX |
| `TUPC`, `TDOWNC` | — | CF = 1: at the edge, not moved |
| `PNTINI` | AL = border attribute | CF = 1: illegal |
| `SCANL`, `SCANR` | (SCANR) DX = border points to skip | BX = points painted, CL = 0 if none were newly painted (ADVGRP.ASM:147-298) |
| `GTASPC` | — | BX = aspect ratio, DX = its inverse, 8.8 fixed point |
| `PGINIT`, `NREAD`, `NWRITE` | `GET` / `PUT` set-up and one row each | ADVGRP.ASM:1030-1048 |

## This build

`src/oem/` implements an 80×25 text screen through video memory (CGA at B800h, MDA at B000h), the BIOS keyboard, and stubs for the rest: no graphics, COM ports, printers, sound, light pen or joystick yet. The stubs answer as described above, so programs that use those features get BASIC's own error messages.
