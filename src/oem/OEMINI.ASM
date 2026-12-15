; OEMINI - start-up, exit and PEEK/POKE routines of the GW-BASIC OEM layer
;
; Copyright (c) 2026 Graham Ollis. MIT License: see LICENSE.
; Written for this project from the interface in Microsoft's GWINIT.ASM,
; ITSA86.ASM, GWMAIN.ASM and GIODSK.ASM (docs/oem-interface.md); no OEM
; code was copied.

	.8086			; the assembler refuses later instructions

CSEG	SEGMENT PUBLIC 'CODESG'
	ASSUME	CS:CSEG

	EXTRN	OSINIT:NEAR, OSTERM:NEAR
	PUBLIC	GWINI, GETHED, SETCBF, SEGINI, GWTERM, PEKFLT, POKFLT

; GWINI: start-up, before any output. Sets up the screen.
GWINI:	JMP	OSINIT

; GETHED: BX = the first line of the banner, in CSEG, ended by a 0 byte;
; Microsoft's copyright line follows it. ZF clear: always show it.
GETHED:	MOV	BX,OFFSET OIHEAD
	OR	SP,SP
	RET

OIHEAD	DB	'GW-BASIC for GR-DOS',0

; SETCBF: CX = the paragraph of the COM buffer, DX = the /C: size (ZF clear
; if it was given). There are no COM ports, so the buffer is empty: DX = 0,
; carry clear (enough memory).
SETCBF:	XOR	DX,DX
	RET

; SEGINI: the data segment has moved to DS; interrupts are off. No
; interrupt handler here needs to know.
SEGINI:	RET

; GWTERM: SYSTEM, just before returning to DOS. Gives DOS back a visible
; cursor, below what BASIC wrote.
GWTERM:	JMP	OSTERM

; PEKFLT, POKFLT: PEEK and POKE ES:BX (POKE: ES:DX = AL) as normal: ZF
; clear.
PEKFLT:
POKFLT:	OR	SP,SP
	RET

CSEG	ENDS
	END
