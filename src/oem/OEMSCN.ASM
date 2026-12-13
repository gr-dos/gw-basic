; OEMSCN - screen routines of the GW-BASIC OEM layer: 80x25 text mode
;
; Copyright (c) 2026 Graham Ollis. MIT License: see LICENSE.
; Written for this project from the interface in Microsoft's SCNDRV.ASM,
; SCNEDT.ASM, GIOSCN.ASM and GWSTS.ASM (docs/oem-interface.md); no OEM code
; was copied.
;
; The screen editor (SCNDRV) keeps the cursor, the window and the line
; table; these routines only read and write character cells. They write
; to video memory directly, at B800h (CGA and later) or B000h (MDA), with
; one current attribute set by COLOR or SETFBC. Positions are 1-based,
; DH = column and DL = row, and every routine keeps every register except
; its documented results and the flags. Only 80x25 is supported: WIDTH,
; SCREEN and COLOR accept what fits that and give "Illegal function call"
; for the rest.

COLS	EQU	80
ROWS	EQU	25

	.8086			; the assembler refuses later instructions

CSEG	SEGMENT PUBLIC 'CODESG'
	ASSUME	CS:CSEG, DS:DSEG

	EXTRN	SCNSWI:NEAR, SCNCLR:NEAR
	PUBLIC	SCROUT, SCRINP, SCROLL, CLRSCN, CLREOL, EDTMAP, PRTMAP
	PUBLIC	FKYADV, FKYFMT, SWIDTH, CSRATR, SCRATR, SCRSTT, SETCLR
	PUBLIC	SETFBC, GETFBC, LCPY, OSINIT, OSTERM, OSVSEG

; OSINIT: called once by GWINI. Saves the cursor shape for OSTERM, sets
; 80x25 text mode, which also clears the screen, tells the screen editor
; the size and homes the cursor.
OSINIT:	PUSH	AX
	PUSH	BX
	PUSH	CX
	PUSH	DX
	MOV	AH,3		; get the cursor shape
	XOR	BH,BH
	INT	10H
	MOV	OSCSHP,CX
	MOV	AH,0FH		; get video mode
	INT	10H
	MOV	BX,0B800H
	MOV	AH,0		; set mode:
	CMP	AL,7
	MOV	AL,3		;   colour 80x25
	JNE	OSINI1
	MOV	BX,0B000H
	MOV	AL,7		;   monochrome 80x25
OSINI1:	MOV	OSVSEG,BX
	INT	10H
	CALL	OSMKAT
	MOV	AL,COLS
	MOV	CL,ROWS
	CALL	SCNSWI
	CALL	SCNCLR
	POP	DX
	POP	CX
	POP	BX
	POP	AX
	RET

; OSTERM: called once by GWTERM, before SYSTEM returns to DOS. CSRDSP may
; have hidden the cursor or changed its shape: restore the shape OSINIT
; saved, or this mode's usual underline if that one was hidden too.
OSTERM:	PUSH	AX
	PUSH	CX
	MOV	CX,OSCSHP
	TEST	CH,20H
	JZ	OSTRM1
	MOV	CX,0607H	; colour
	CMP	OSVSEG,0B000H
	JNE	OSTRM1
	MOV	CX,0B0CH	; monochrome
OSTRM1:	MOV	AH,1
	INT	10H
	POP	CX
	POP	AX
	RET

; OSADDR: DI = video offset of the cell at (DH,DL); carry set if it is off
; the screen.
OSADDR:	PUSH	AX
	MOV	AL,DL
	DEC	AL
	CMP	AL,ROWS
	JAE	OSADR9
	MOV	AH,DH
	DEC	AH
	CMP	AH,COLS
	JAE	OSADR9
	PUSH	BX
	MOV	BL,AH
	XOR	BH,BH
	MOV	AH,COLS
	MUL	AH
	ADD	AX,BX
	SHL	AX,1
	MOV	DI,AX
	POP	BX
	POP	AX
	CLC
	RET
OSADR9:	POP	AX
	STC
	RET

; SCROUT: write AL at (DH,DL) in the current attribute. The cursor does
; not move. Carry clear: no escape sequence follows.
SCROUT:	PUSH	AX
	PUSH	DI
	PUSH	ES
	CALL	OSADDR
	JC	SCRO9
	MOV	ES,OSVSEG
	MOV	AH,OSATTR
	MOV	ES:[DI],AX
SCRO9:	POP	ES
	POP	DI
	POP	AX
	CLC
	RET

; SCRINP: AX = character at (DH,DL), AH = 0. Carry clear: not the second
; half of a two-byte character.
SCRINP:	PUSH	DI
	PUSH	ES
	MOV	AX,' '
	CALL	OSADDR
	JC	SCRI9
	MOV	ES,OSVSEG
	MOV	AL,ES:[DI]
SCRI9:	POP	ES
	POP	DI
	CLC
	RET

; SCRATR: BX = attribute of the cell at column AL, row BL.
SCRATR:	PUSH	DX
	PUSH	DI
	PUSH	ES
	MOV	DH,AL
	MOV	DL,BL
	XOR	BX,BX
	CALL	OSADDR
	JC	SCRA9
	MOV	ES,OSVSEG
	MOV	BL,ES:[DI+1]
SCRA9:	POP	ES
	POP	DI
	POP	DX
	RET

; OSRECT: carry clear if CH columns by CL rows from (DH,DL) is a rectangle
; on the screen: neither is 0, and it ends by column COLS and row ROWS.
OSRECT:	PUSH	AX
	PUSH	BX
	MOV	AL,DH
	MOV	AH,COLS
	MOV	BL,CH
	CALL	OSSPAN
	JC	OSREC9
	MOV	AL,DL
	MOV	AH,ROWS
	MOV	BL,CL
	CALL	OSSPAN
OSREC9:	POP	BX
	POP	AX
	RET

; OSSPAN: carry clear if BL cells from 1-based AL fit in 1..AH, BL > 0.
; Counts in 16 bits, so a large BL cannot wrap round.
OSSPAN:	PUSH	AX
	PUSH	BX
	XOR	BH,BH
	OR	BL,BL
	JZ	OSSPN8
	OR	AL,AL
	JZ	OSSPN8
	DEC	AL
	ADD	BL,AL		; BX = the last cell, 1-based
	ADC	BH,0
	MOV	AL,AH
	XOR	AH,AH
	CMP	AX,BX		; carry set if it is past the limit
	JMP	SHORT OSSPN9
OSSPN8:	STC
OSSPN9:	POP	BX
	POP	AX
	RET

; SCROLL: copy CL rows of CH cells from (AH,AL) to (BH,BL). The areas may
; overlap, so it copies away from the destination's side. Does nothing
; unless both rectangles are on the screen (OSRECT): a part copy would
; run from one row into the next, or off the page.
SCROLL:	PUSH	AX
	PUSH	BX
	PUSH	CX
	PUSH	DX
	PUSH	SI
	PUSH	DI
	PUSH	DS
	PUSH	ES
	PUSHF
	MOV	DX,AX
	CALL	OSRECT
	JC	SCRL9
	CALL	OSADDR
	MOV	SI,DI
	MOV	DX,BX
	CALL	OSRECT
	JC	SCRL9
	CALL	OSADDR
	MOV	BL,CH		; BX = cells per row
	XOR	BH,BH
	XOR	CH,CH		; CX = rows, not 0
	MOV	AX,OSVSEG
	MOV	DS,AX		; DS is now video memory, not DSEG
	MOV	ES,AX
	CMP	DI,SI
	JE	SCRL9
	JB	SCRL5
	MOV	AX,CX		; destination after source: from the last cell
	DEC	AX
	MOV	DX,COLS*2
	MUL	DX
	ADD	AX,BX
	ADD	AX,BX
	SUB	AX,2
	ADD	SI,AX
	ADD	DI,AX
	STD
SCRL2:	PUSH	CX
	PUSH	SI
	PUSH	DI
	MOV	CX,BX
	REP	MOVSW
	POP	DI
	POP	SI
	POP	CX
	SUB	SI,COLS*2
	SUB	DI,COLS*2
	LOOP	SCRL2
	JMP	SHORT SCRL9
SCRL5:	CLD			; destination before source: from the first
SCRL6:	PUSH	CX
	PUSH	SI
	PUSH	DI
	MOV	CX,BX
	REP	MOVSW
	POP	DI
	POP	SI
	POP	CX
	ADD	SI,COLS*2
	ADD	DI,COLS*2
	LOOP	SCRL6
SCRL9:	POPF
	POP	ES
	POP	DS
	POP	DI
	POP	SI
	POP	DX
	POP	CX
	POP	BX
	POP	AX
	RET

; CLREOL: blank from (DH,DL) to the end of the row.
CLREOL:	PUSH	AX
	PUSH	CX
	PUSH	DI
	PUSH	ES
	PUSHF
	CALL	OSADDR
	JC	CLRE9
	MOV	CL,COLS+1
	SUB	CL,DH
	XOR	CH,CH
	MOV	ES,OSVSEG
	MOV	AH,OSATTR
	MOV	AL,' '
	CLD
	REP	STOSW
CLRE9:	POPF
	POP	ES
	POP	DI
	POP	CX
	POP	AX
	RET

; CLRSCN: CLS (carry set: AL = its argument) and ^L. Blanks the whole
; screen, then has the screen editor reset its line table, home the
; cursor and redraw the function key line.
CLRSCN:	PUSH	AX
	PUSH	CX
	PUSH	DX
	PUSH	SI
	PUSH	DI
	PUSH	ES
	PUSHF
	MOV	ES,OSVSEG
	XOR	DI,DI
	MOV	CX,COLS*ROWS
	MOV	AH,OSATTR
	MOV	AL,' '
	CLD
	REP	STOSW
	POPF
	CALL	SCNCLR
	POP	ES
	POP	DI
	POP	SI
	POP	DX
	POP	CX
	POP	AX
	RET

; PRTMAP, EDTMAP: map the character in AX for printing (PRTMAP) or while a
; line is being edited (EDTMAP). Return with ZF set to ignore it, or with
; ZF clear and AH = 0FFh for an editor function code in AL, otherwise AX
; to print. PRTMAP makes the IBM PC's printing control codes functions and
; prints the other codes as characters; EDTMAP makes every control code
; and DEL a function. Both make 0FFh the function that marks the line as
; not input: BASIC prints it after "Ok". Anything with AH nonzero passes
; unchanged.
PRTMAP:	OR	AH,AH
	JNZ	MAPNZ
	CMP	AL,0FFH
	JE	MAPFUN
	PUSH	BX
	MOV	BL,AL
	CMP	BL,' '
	JAE	MAPPRT
	XOR	BH,BH
	CMP	BYTE PTR CS:OSPFUN[BX],0
	JE	MAPPRT
	POP	BX
MAPFUN:	MOV	AH,0FFH
MAPNZ:	OR	SP,SP		; ZF clear (SP is never 0)
	RET
MAPPRT:	POP	BX
	JMP	MAPNZ

EDTMAP:	OR	AH,AH
	JNZ	MAPNZ
	CMP	AL,' '
	JB	MAPFUN
	CMP	AL,7FH
	JE	MAPFUN
	CMP	AL,0FFH
	JE	MAPFUN
	JMP	MAPNZ

; Control codes that PRTMAP makes functions: 1 = function, 0 = character.
OSPFUN	DB	0,0,0,0,0,0,0,1		; ^G beep
	DB	0,1,1,1,1,1,0,0		; ^I tab, ^J LF, ^K home, ^L clear, ^M CR
	DB	0,0,0,0,0,0,0,0
	DB	0,0,0,0,1,1,1,1		; ^\ ^] ^^ ^_ cursor moves

; FKYADV: ZF set: show the first set of function keys, return ZF clear.
; ZF clear: advance to the next set; there is only one, so return ZF set.
FKYADV:	JNZ	FKYA9
	MOV	OSFKTB+2,1
	OR	SP,SP
	RET
FKYA9:	CMP	SP,SP
	RET

; FKYFMT: BX = the function key line's layout: characters per key, number
; of keys, first key. Ten keys of six characters fill 80 columns.
FKYFMT:	MOV	BX,OFFSET OSFKTB
	RET

; SWIDTH: WIDTH; AL = width, CL = height. Only 80x25 is accepted.
SWIDTH:	CMP	AL,COLS
	JNE	OSFAIL
	CMP	CL,ROWS
	JNE	OSFAIL
	CLC
	RET
OSFAIL:	STC
	RET

; CSRATR: LOCATE's cursor visibility and shape: accepted and ignored.
CSRATR:	CLC
	RET

; LCPY: LCOPY. There is no printer.
LCPY:	STC
	RET

; SCRSTT: SCREEN mode,burst,apage,vpage, as the list at BX: a count byte,
; then two bytes a parameter: 0 if it was left out, and its value. Burst
; may be anything; the others must be 0, or left out.
SCRSTT:	PUSH	CX
	PUSH	SI
	MOV	SI,BX
	MOV	CL,[SI]
	INC	SI
	XOR	CH,CH		; CH = parameter number
	CMP	CL,4
	JA	SCRS8
SCRS1:	OR	CL,CL
	JZ	SCRS9		; carry clear from OR
	CMP	CH,1
	JE	SCRS2
	CMP	BYTE PTR [SI],0
	JE	SCRS2
	CMP	BYTE PTR [SI+1],0
	JNE	SCRS8
SCRS2:	ADD	SI,2
	INC	CH
	DEC	CL
	JMP	SCRS1
SCRS8:	STC
SCRS9:	POP	SI
	POP	CX
	RET

; SETCLR: COLOR foreground,background,border, as a list like SCRSTT's.
; Foreground 0-31 (16-31 blink), background 0-7; the border is checked
; (0-15) and ignored.
SETCLR:	PUSH	AX
	PUSH	CX
	PUSH	SI
	MOV	SI,BX
	MOV	CL,[SI]
	INC	SI
	MOV	AL,OSFG
	MOV	AH,OSBG
	CMP	CL,3
	JA	SETC8
	OR	CL,CL
	JZ	SETC7
	CMP	BYTE PTR [SI],0
	JE	SETC1
	MOV	AL,[SI+1]
	CMP	AL,31
	JA	SETC8
SETC1:	DEC	CL
	JZ	SETC7
	ADD	SI,2
	CMP	BYTE PTR [SI],0
	JE	SETC2
	MOV	AH,[SI+1]
	CMP	AH,7
	JA	SETC8
SETC2:	DEC	CL
	JZ	SETC7
	ADD	SI,2
	CMP	BYTE PTR [SI],0
	JE	SETC7
	CMP	BYTE PTR [SI+1],15
	JA	SETC8
SETC7:	MOV	OSFG,AL
	MOV	OSBG,AH
	CALL	OSMKAT
	CLC
	JMP	SHORT SETC9
SETC8:	STC
SETC9:	POP	SI
	POP	CX
	POP	AX
	RET

; GETFBC: AL = foreground, BL = background. SETFBC sets them. The same
; colours serve text and (absent) graphics.
GETFBC:	MOV	AL,OSFG
	MOV	BL,OSBG
	RET

SETFBC:	MOV	OSFG,AL
	MOV	OSBG,BL
	; fall through

; OSMKAT: OSATTR = the attribute for OSFG and OSBG.
OSMKAT:	PUSH	AX
	PUSH	CX
	MOV	AL,OSBG
	AND	AL,7
	MOV	CL,4
	SHL	AL,CL
	MOV	AH,OSFG
	TEST	AH,10H
	JZ	OSMKA1
	OR	AL,80H		; blink
OSMKA1:	AND	AH,0FH
	OR	AL,AH
	MOV	OSATTR,AL
	POP	CX
	POP	AX
	RET

CSEG	ENDS

DSEG	SEGMENT PUBLIC 'DATASG'
OSVSEG	DW	0B800H		; video memory segment
OSATTR	DB	07H		; current attribute
OSFG	DB	7		; foreground colour
OSBG	DB	0		; background colour
OSFKTB	DB	6,10,1		; function key line: chars a key, keys, first
OSCSHP	DW	0607H		; the cursor shape before GW-BASIC started
DSEG	ENDS

	END
