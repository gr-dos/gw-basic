; OEMKYB - keyboard and cursor routines of the GW-BASIC OEM layer
;
; Copyright (c) 2026 Graham Ollis. MIT License: see LICENSE.
; Written for this project from the interface in Microsoft's GIOKYB.ASM,
; SCNEDT.ASM, SCNDRV.ASM and GWSTS.ASM (docs/oem-interface.md); no OEM
; code was copied.
;
; Keys come from the BIOS (INT 16h) and are turned into BASIC's key codes:
;   - a character: AL, carry clear;
;   - an editor function: AH = 0FFh, AL = its code, carry set (cursor and
;     editing keys, Esc, and Ctrl-Break or Ctrl-C as 0FF03h);
;   - a function key F1-F10: AH = 80h, AL = 20h-29h, carry set;
;   - any other extended key: AL = 0FEh, DX = its scan code, carry clear,
;     which INKEY$ returns as CHR$(0)+CHR$(scan) as on the IBM PC.
; Keys are seen by POLLEV between statements, so Ctrl-Break stops a running
; program.

	.8086			; the assembler refuses later instructions

CSEG	SEGMENT PUBLIC 'CODESG'
	ASSUME	CS:CSEG, DS:DSEG

	PUBLIC	KEYINP, POLLEV, INKMAP, INFMAP, MAPSUP, CSRDSP
	EXTRN	OGCSR:NEAR

; KEYINP: the next key, without waiting. ZF set: none. Otherwise ZF clear
; and the key as above. Keeps SI, DI, BP and the segment registers.
KEYINP:	MOV	AH,1
	INT	16H
	JZ	KEYI9		; no key
	MOV	AH,0
	INT	16H
	OR	AX,AX
	JZ	KEYBRK		; Ctrl-Break: the BIOS stores 0000h
	OR	AL,AL
	JZ	KEYEXT		; extended key: scan code in AH
	CMP	AL,0E0H
	JNE	KEYI1
	OR	AH,AH		; 0E0h alone is a character
	JNZ	KEYEXT
KEYI1:	CMP	AL,3
	JE	KEYBRK		; Ctrl-C
	CMP	AL,1BH
	JE	KEYESC
	CMP	AL,80H
	JE	KEY80
	CMP	AL,0FEH
	JAE	KEYNO		; 0FEh, 0FFh: no way to pass them; ignore
	XOR	AH,AH
	OR	SP,SP		; one byte: ZF clear, carry clear
KEYI9:	RET
KEYNO:	CMP	SP,SP		; ZF set: no key
	RET

KEYBRK:	MOV	AX,0FF03H
	JMP	SHORT KEYTWO
KEYESC:	MOV	AX,0FF15H	; Esc erases the line, as ^U
	JMP	SHORT KEYTWO
KEY80:	MOV	AX,8080H	; a literal 80h
	JMP	SHORT KEYTWO

KEYEXT:	MOV	AL,AH		; AL = scan code
	CMP	AL,3BH
	JB	KEYE2
	CMP	AL,44H
	JA	KEYE2
	ADD	AL,20H-3BH	; F1-F10
	MOV	AH,80H
	JMP	SHORT KEYTWO
KEYE2:	PUSH	BX
	MOV	BX,OFFSET KEYTAB
KEYE3:	CMP	BYTE PTR CS:[BX],0
	JE	KEYE4		; not in the table
	CMP	AL,CS:[BX]
	JE	KEYE5
	ADD	BX,2
	JMP	KEYE3
KEYE5:	MOV	AL,CS:[BX+1]
	POP	BX
	MOV	AH,0FFH
KEYTWO:	OR	SP,SP		; two bytes: ZF clear, carry set
	STC
	RET
KEYE4:	POP	BX
	MOV	DL,AL		; three bytes: 0FEh, then DH = 0, DL = scan
	XOR	DH,DH
	MOV	AL,0FEH
	OR	SP,SP
	RET

; Extended keys that are editor functions: scan code, function code.
KEYTAB	DB	48H,1EH		; Up
	DB	50H,1FH		; Down
	DB	4BH,1DH		; Left
	DB	4DH,1CH		; Right
	DB	47H,0BH		; Home
	DB	4FH,0EH		; End: to the end of the line
	DB	52H,12H		; Ins
	DB	53H,7FH		; Del
	DB	73H,02H		; Ctrl-Left: back a word
	DB	74H,06H		; Ctrl-Right: forward a word
	DB	75H,05H		; Ctrl-End: truncate the line
	DB	77H,0CH		; Ctrl-Home: clear the window
	DB	0

; POLLEV: ZF clear if an event may need handling: a key is waiting. Keeps
; every register: CHKINT (GWSTS.ASM) saves none around it. POP keeps the
; flags INT 16h returns.
POLLEV:	PUSH	AX
	MOV	AH,1
	INT	16H
	POP	AX
	RET

; INKMAP: map a key for INKEY$; INFMAP, the same for INPUT$. ZF clear on
; entry and exit; carry set for two bytes, AH then AL. A three-byte key
; gives CHR$(0)+CHR$(scan); the Esc function gives CHR$(27). Others pass
; unchanged.
INFMAP:
INKMAP:	JC	INKM2
	CMP	AL,0FEH
	JNE	INKONE
	MOV	AX,DX		; AH = 0, AL = scan code
INKTWO:	OR	SP,SP		; two bytes: ZF clear, carry set
	STC
	RET
INKM2:	CMP	AX,0FF15H
	JNE	INKTWO
	MOV	AL,1BH
INKONE:	OR	SP,SP		; one byte: ZF clear, carry clear
	RET

; MAPSUP: the Alt-letter keyword for AL. KEYINP never makes such keys;
; CH = 0 says there is none.
MAPSUP:	XOR	CH,CH
	RET

; CSRDSP: show the cursor of type AL at the editor's cursor position:
; 0 off, 1 insert (half block), 2 overwrite (underline), 3 the LOCATE
; cursor, which is off as on the IBM PC. Keeps all but AX.
CSRDSP:	CMP	OSSCRN,0
	JE	CSRD0
	JMP	OGCSR		; a graphics mode: drawn by OEMGRP
CSRD0:	PUSH	BX
	PUSH	CX
	PUSH	DX
	OR	AL,AL
	JZ	CSRD8
	CMP	AL,3
	JAE	CSRD8
	MOV	CX,0607H	; colour: underline,
	MOV	BX,0407H	;   half block
	CMP	OSVSEG,0B000H
	JNE	CSRD2
	MOV	CX,0B0CH	; monochrome
	MOV	BX,070CH
CSRD2:	CMP	AL,1
	JNE	CSRD3
	MOV	CX,BX
CSRD3:	MOV	AH,1		; set the shape
	INT	10H
	MOV	DH,CSRY		; row and column, 1-based; the column
	MOV	DL,CSRX		;   may be one past the edge
	CMP	DL,LINLEN
	JBE	CSRD4
	MOV	DL,LINLEN
CSRD4:	DEC	DH
	DEC	DL
	MOV	AH,2		; move it
	XOR	BH,BH
	INT	10H
	JMP	SHORT CSRD9
CSRD8:	MOV	CX,2000H	; hide it
	MOV	AH,1
	INT	10H
CSRD9:	POP	DX
	POP	CX
	POP	BX
	RET

CSEG	ENDS

DSEG	SEGMENT PUBLIC 'DATASG'
	EXTRN	CSRX:BYTE, CSRY:BYTE, LINLEN:BYTE, OSVSEG:WORD, OSSCRN:BYTE
DSEG	ENDS

	END
