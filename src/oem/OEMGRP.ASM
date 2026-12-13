; OEMGRP - graphics routines of the GW-BASIC OEM layer: stubs, no graphics
;
; Copyright (c) 2026 Graham Ollis. MIT License: see LICENSE.
; Written for this project from the interface in Microsoft's GENGRP.ASM,
; ADVGRP.ASM and GWSTS.ASM (docs/oem-interface.md); no OEM code was copied.
;
; This build has no graphics. PIXSIZ reports 0 bits per pixel, so PSET,
; PRESET, LINE, CIRCLE, PAINT, DRAW, GET and PUT give "Illegal function
; call" before calling any other routine here. Three are reached anyway:
; GRPSIZ and SETATR on every CLEAR, NEW and RUN (GRPRST), and SCALXY,
; FETCHC and STOREC from POINT, which then returns -1. The rest are kept
; safe in case a caller skips the check: each returns at once, keeping
; every register its callers rely on.

	.8086			; the assembler refuses later instructions

CSEG	SEGMENT PUBLIC 'CODESG'
	ASSUME	CS:CSEG, DS:DSEG

	PUBLIC	PIXSIZ, GRPSIZ, SETATR, SCALXY, MAPXYC, FETCHC, STOREC
	PUBLIC	SETC, READC, NSETCX, UPC, DOWNC, LEFTC, RIGHTC, TUPC, TDOWNC
	PUBLIC	PNTINI, SCANL, SCANR, GTASPC, PGINIT, NREAD, NWRITE

; PIXSIZ: AL = bits per pixel, 0 = no graphics. Keeps BX.
PIXSIZ:	XOR	AL,AL
	RET

; GRPSIZ: CX = largest X, DX = largest Y (those of a 640x200 screen).
GRPSIZ:	MOV	CX,639
	MOV	DX,199
	RET

; SETATR: AL = attribute; carry set if it is illegal. Any is accepted.
SETATR:	CLC
	RET

; SCALXY: CX = X, DX = Y. Carry clear: the point is off the screen.
SCALXY:	CLC
	RET

; FETCHC: AL = mask, BX = address of the current point. STOREC sets them.
FETCHC:	MOV	AL,OGMASK
	MOV	BX,OGADDR
	RET

STOREC:	MOV	OGMASK,AL
	MOV	OGADDR,BX
	RET

; READC: AL = attribute of the current point.
READC:	XOR	AL,AL
	RET

; TUPC, TDOWNC: carry set, the point is at the edge and was not moved.
TUPC:
TDOWNC:	STC
	RET

; PNTINI: AL = border attribute for PAINT; carry set if it is illegal.
PNTINI:	STC
	RET

; SCANL, SCANR: BX = points painted, CL = 0 (nothing newly painted).
SCANL:
SCANR:	XOR	BX,BX
	XOR	CL,CL
	RET

; GTASPC: BX = aspect ratio, DX = its inverse, both 8.8 fixed point.
GTASPC:	MOV	BX,256
	MOV	DX,BX
	RET

MAPXYC:
SETC:
NSETCX:
UPC:
DOWNC:
LEFTC:
RIGHTC:
PGINIT:
NREAD:
NWRITE:	RET

CSEG	ENDS

DSEG	SEGMENT PUBLIC 'DATASG'
OGADDR	DW	0		; current point: address
OGMASK	DB	0		; current point: bit mask
DSEG	ENDS

	END
