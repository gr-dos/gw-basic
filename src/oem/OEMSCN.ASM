; OEMSCN - screen routines of the GW-BASIC OEM layer: text, and text in
; the CGA's graphics modes
;
; Copyright (c) 2026 Graham Ollis. MIT License: see LICENSE.
; Written for this project from the interface in Microsoft's SCNDRV.ASM,
; SCNEDT.ASM, GIOSCN.ASM and GWSTS.ASM (docs/oem-interface.md); no OEM code
; was copied.
;
; The screen editor (SCNDRV) keeps the cursor, the window and the line
; table; these routines only read and write character cells. Positions
; are 1-based, DH = column and DL = row, and every routine keeps every
; register except its documented results and the flags.
;
; SCREEN 0 is 80x25 text, written to video memory directly, at B800h (CGA
; and later) or B000h (MDA), with one current attribute set by COLOR or
; SETFBC. SCREEN 1 (320x200, 40x25 text) and SCREEN 2 (640x200, 80x25)
; need a CGA or later; there the cells are drawn and read as pixels by
; OEMGRP's OG routines, in the colours GETFBC and SETFBC keep for them.
; WIDTH accepts only the mode's own width.

ROWS	EQU	25

	.8086			; the assembler refuses later instructions

CSEG	SEGMENT PUBLIC 'CODESG'
	ASSUME	CS:CSEG, DS:DSEG

	EXTRN	SCNSWI:NEAR, SCNCLR:NEAR
	EXTRN	OGINIT:NEAR, OGCHR:NEAR, OGRDCH:NEAR, OGSCRL:NEAR
	EXTRN	OGCLRL:NEAR, OGCLS:NEAR, OGCOFF:NEAR
	PUBLIC	SCROUT, SCRINP, SCROLL, CLRSCN, CLREOL, EDTMAP, PRTMAP
	PUBLIC	FKYADV, FKYFMT, SWIDTH, CSRATR, SCRATR, SCRSTT, SETCLR
	PUBLIC	SETFBC, GETFBC, LCPY, OSINIT, OSTERM, OSVSEG, OSSCRN, OSCOLS

COLS	EQU	80		; text columns in SCREEN 0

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
	MOV	OSBIOS,AL
	INT	10H
	XOR	AL,AL
	CALL	OGINIT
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

; OSTERM: called once by GWTERM, before SYSTEM returns to DOS. From a
; graphics mode, back to 80x25 text, which clears the screen and homes
; the cursor. In text, the BIOS cursor goes where the editor's is, the
; cell BASIC would write next, so that DOS goes on from there: only
; CSRDSP moves it, when BASIC waits for a key, so a program that ends in
; SYSTEM without one (GWBASIC PROG) would leave it where OSINIT's mode
; set put it, at the top, for DOS to write over. After a full line the
; editor's column is one past the edge, and its next character starts
; the next line: so does DOS's, at column 1 below, scrolled up into
; view at the bottom (as by the BIOS's line feed), not on the line's
; last character. Not SCNPOS, which keeps the column within the line.
; CSRDSP may have hidden the cursor or changed its shape: restore the
; shape OSINIT saved, or this mode's usual underline if that one was
; hidden too.
OSTERM:	PUSH	AX
	PUSH	BX
	PUSH	CX
	PUSH	DX
	CMP	OSSCRN,0
	JE	OSTRMT
	MOV	AX,0003H
	INT	10H
	JMP	SHORT OSTRM0
OSTRMT:	MOV	DH,BYTE PTR CSRY	; row and column, 1-based; the
	MOV	DL,BYTE PTR CSRX	;   column may be one past the edge
	DEC	DH
	XOR	BH,BH
	CMP	DL,BYTE PTR LINLEN
	JA	OSTRMW
	DEC	DL
	MOV	AH,2		; move it there
	INT	10H
	JMP	SHORT OSTRM0
OSTRMW:	XOR	DL,DL		; past the edge: column 1, and a line
	MOV	AH,2		;   feed, which moves down or scrolls
	INT	10H
	MOV	AX,0E0AH
	INT	10H
OSTRM0:	MOV	CX,OSCSHP
	TEST	CH,20H
	JZ	OSTRM1
	MOV	CX,0607H	; colour
	CMP	OSVSEG,0B000H
	JNE	OSTRM1
	MOV	CX,0B0CH	; monochrome
OSTRM1:	MOV	AH,1
	INT	10H
	POP	DX
	POP	CX
	POP	BX
	POP	AX
	RET

; OSADDR: carry set if the cell at (DH,DL) is off the screen, OSCOLS by
; ROWS. Else, in text, DI = its offset in video memory.
OSADDR:	PUSH	AX
	MOV	AL,DL
	DEC	AL
	CMP	AL,ROWS
	JAE	OSADR9
	MOV	AH,DH
	DEC	AH
	CMP	AH,OSCOLS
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
	CMP	OSSCRN,0
	JE	SCRO1
	CALL	OGCOFF
	CALL	OGCHR
	JMP	SHORT SCRO9
SCRO1:	MOV	ES,OSVSEG
	MOV	AH,OSATTR
	MOV	ES:[DI],AX
SCRO9:	POP	ES
	POP	DI
	POP	AX
	CLC
	RET

; SCRINP: AX = character at (DH,DL), AH = 0. Carry clear: not the second
; half of a two-byte character. In a graphics mode, the character drawn
; there (OGRDCH); a space if none is.
SCRINP:	PUSH	DI
	PUSH	ES
	MOV	AX,' '
	CALL	OSADDR
	JC	SCRI9
	CMP	OSSCRN,0
	JE	SCRI1
	CALL	OGCOFF
	CALL	OGRDCH
	JMP	SHORT SCRI9
SCRI1:	MOV	ES,OSVSEG
	MOV	AL,ES:[DI]
SCRI9:	POP	ES
	POP	DI
	CLC
	RET

; SCRATR: BX = attribute of the cell at column AL, row BL; 0 in a
; graphics mode, where cells have none.
SCRATR:	PUSH	DX
	PUSH	DI
	PUSH	ES
	MOV	DH,AL
	MOV	DL,BL
	XOR	BX,BX
	CALL	OSADDR
	JC	SCRA9
	CMP	OSSCRN,0
	JNE	SCRA9
	MOV	ES,OSVSEG
	MOV	BL,ES:[DI+1]
SCRA9:	POP	ES
	POP	DI
	POP	DX
	RET

; OSRECT: carry clear if CH columns by CL rows from (DH,DL) is a rectangle
; on the screen: neither is 0, and it ends by column OSCOLS and row ROWS.
OSRECT:	PUSH	AX
	PUSH	BX
	MOV	AL,DH
	MOV	AH,OSCOLS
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
	MOV	DX,BX
	CALL	OSRECT
	JC	SCRL9
	CMP	OSSCRN,0
	JE	SCRL1
	CALL	OGCOFF
	CALL	OGSCRL
	JMP	SHORT SCRL9
SCRL1:	MOV	DX,AX
	CALL	OSADDR
	MOV	SI,DI
	MOV	DX,BX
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
	CMP	OSSCRN,0
	JE	CLRE1
	CALL	OGCOFF
	CALL	OGCLRL
	JMP	SHORT CLRE9
CLRE1:	MOV	CL,COLS+1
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
	CMP	OSSCRN,0
	JE	CLRS1
	CALL	OGCLS
	JMP	SHORT CLRS2
CLRS1:	MOV	ES,OSVSEG
	XOR	DI,DI
	MOV	CX,COLS*ROWS
	MOV	AH,OSATTR
	MOV	AL,' '
	CLD
	REP	STOSW
CLRS2:	POPF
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
	MOV	BYTE PTR OSFKTB+2,1
	OR	SP,SP
	RET
FKYA9:	CMP	SP,SP
	RET

; FKYFMT: BX = the function key line's layout: characters per key, number
; of keys, first key. Ten keys of six characters fill 80 columns.
FKYFMT:	MOV	BX,OFFSET OSFKTB
	RET

; SWIDTH: WIDTH; AL = width, CL = height. Only the mode's own is accepted:
; 80x25, or 40x25 in SCREEN 1.
SWIDTH:	CMP	AL,OSCOLS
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
; then two bytes a parameter: 0 if it was left out, and its value. Mode 0
; is text; 1 is 320x200 graphics, in colour if burst is 0 and without it
; if not, as on the IBM PC; 2 is 640x200. The graphics modes need a CGA or
; later, not an MDA. The pages must be 0, or left out. A left out mode
; stays as it is, and a left out burst keeps the colour SCREEN 1 last had
; (none given yet: colour); burst is ignored in SCREEN 0 and 2. A mode the
; screen is in already changes nothing, and keeps what it shows.
SCRSTT:	PUSH	AX
	PUSH	CX
	PUSH	DX
	PUSH	SI
	MOV	SI,BX
	MOV	CL,[SI]
	INC	SI
	CMP	CL,4
	JA	SCRS8
	MOV	DL,OSSCRN	; DL = mode
	MOV	DH,OSNOCL	; DH = 1: SCREEN 1 without colour
	OR	CL,CL
	JZ	SCRS5
	CMP	BYTE PTR [SI],0
	JE	SCRS1
	MOV	DL,[SI+1]
	CMP	DL,2
	JA	SCRS8
SCRS1:	DEC	CL
	JZ	SCRS5
	ADD	SI,2
	CMP	BYTE PTR [SI],0
	JE	SCRS2		; burst left out: as it was
	MOV	DH,0
	CMP	BYTE PTR [SI+1],0
	JE	SCRS2
	MOV	DH,1
SCRS2:	DEC	CL
	JZ	SCRS5
SCRS3:	ADD	SI,2		; the pages
	CMP	BYTE PTR [SI],0
	JE	SCRS4
	CMP	BYTE PTR [SI+1],0
	JNE	SCRS8
SCRS4:	DEC	CL
	JNZ	SCRS3
SCRS5:	MOV	AL,3		; AL = the BIOS's mode for it
	CMP	OSVSEG,0B000H
	JNE	SCRS6
	MOV	AL,7
	OR	DL,DL
	JNZ	SCRS8		; no graphics on an MDA
SCRS6:	OR	DL,DL
	JZ	SCRS7
	MOV	AL,6
	CMP	DL,2
	JE	SCRS7
	MOV	OSNOCL,DH
	MOV	AL,4
	ADD	AL,DH		; 5: no colour
SCRS7:	CMP	AL,OSBIOS
	JE	SCRS9		; carry clear
	CALL	OSMODE
	CLC
	JMP	SHORT SCRS9
SCRS8:	STC
SCRS9:	POP	SI
	POP	DX
	POP	CX
	POP	AX
	RET

; OSMODE: set BIOS mode AL, which is SCREEN mode DL, clearing the screen.
; Tells OEMGRP and the screen editor, whose width is 40 in SCREEN 1 and 80
; otherwise. The colour select register starts as the IBM PC BIOS sets
; it, 30h, or 3Fh at 640x200; its copy at 0040:0066, which COLOR keeps,
; shows the colours of a screen saved with its memory.
OSMODE:	PUSH	AX
	PUSH	CX
	PUSH	DX
	PUSH	ES
	MOV	OSBIOS,AL
	MOV	OSSCRN,DL
	MOV	AH,0
	INT	10H
	MOV	AL,DL
	CALL	OGINIT
	MOV	CL,COLS
	MOV	BYTE PTR OSPAL,3FH
	CMP	DL,1
	JNE	OSMOD1
	MOV	CL,40
	MOV	BYTE PTR OSPAL,30H
OSMOD1:	MOV	OSCOLS,CL
	SHR	CL,1		; a key is 8 columns
	SHR	CL,1
	SHR	CL,1
	MOV	OSFKTB+1,CL
	OR	DL,DL
	JZ	OSMOD2
	CALL	OSSPAL
OSMOD2:	MOV	AL,OSCOLS
	MOV	CL,ROWS
	CALL	SCNSWI
	CALL	SCNCLR
	POP	ES
	POP	DX
	POP	CX
	POP	AX
	RET

; OSSPAL: 0040:0066 = OSPAL.
OSSPAL:	PUSH	AX
	PUSH	ES
	MOV	AX,40H
	MOV	ES,AX
	MOV	AL,OSPAL
	MOV	ES:[66H],AL
	POP	ES
	POP	AX
	RET

; SETCLR: COLOR, as a list like SCRSTT's. In text: foreground,background,
; border: foreground 0-31 (16-31 blink), background 0-7; the border is
; checked (0-15) and ignored. In SCREEN 1: background,palette: background
; 0-15, and palette 0 (green, red, brown) if even, 1 (cyan, magenta,
; white) if odd. SCREEN 2 has none.
SETCLR:	CMP	OSSCRN,0
	JE	SETC0
	JMP	OSGCLR
SETC0:	PUSH	AX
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

; OSGCLR: SETCLR in a graphics mode. The BIOS sets the colour select
; register (INT 10h AH=0Bh); OSPAL and its copy at 0040:0066 follow it.
OSGCLR:	PUSH	AX
	PUSH	BX
	PUSH	CX
	PUSH	SI
	MOV	SI,BX
	CMP	OSSCRN,1
	JNE	OSGCL8
	MOV	CL,[SI]
	CMP	CL,2
	JA	OSGCL8
	OR	CL,CL
	JZ	OSGCL7
	CMP	BYTE PTR [SI+1],0
	JE	OSGCL1
	MOV	BL,[SI+2]	; background
	CMP	BL,15
	JA	OSGCL8
	MOV	AL,OSPAL
	AND	AL,0F0H
	OR	AL,BL
	MOV	OSPAL,AL
	MOV	AH,0BH
	XOR	BH,BH
	INT	10H
OSGCL1:	MOV	CL,[SI]
	CMP	CL,2
	JB	OSGCL7
	CMP	BYTE PTR [SI+3],0
	JE	OSGCL7
	MOV	BL,[SI+4]	; palette
	AND	BL,1
	MOV	AL,OSPAL
	AND	AL,0DFH
	MOV	CL,5
	SHL	BL,CL
	OR	AL,BL
	MOV	OSPAL,AL
	SHR	BL,CL
	MOV	AH,0BH
	MOV	BH,1
	INT	10H
OSGCL7:	CALL	OSSPAL
	CLC
	JMP	SHORT OSGCL9
OSGCL8:	STC
OSGCL9:	POP	SI
	POP	CX
	POP	BX
	POP	AX
	RET

; GETFBC: AL = foreground, BL = background; SETFBC sets them. In text, the
; text colours, which graphics statements never see. In a graphics mode,
; the colours text is drawn in, the defaults for PSET and PRESET: the
; mode's largest colour and 0.
GETFBC:	CMP	OSSCRN,0
	JNE	GETFB1
	MOV	AL,OSFG
	MOV	BL,OSBG
	RET
GETFB1:	MOV	AL,OGFG
	MOV	BL,OGBG
	RET

SETFBC:	CMP	OSSCRN,0
	JE	SETFB1
	MOV	OGFG,AL
	MOV	OGBG,BL
	RET
SETFB1:	MOV	OSFG,AL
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
OSSCRN	DB	0		; SCREEN mode: 0, 1 or 2
OSBIOS	DB	3		; the BIOS's video mode
OSCOLS	DB	COLS		; text columns
OSPAL	DB	30H		; CGA colour select register, as set
OSNOCL	DB	0		; 1: SCREEN 1 is without colour (burst)
	EXTRN	OGFG:BYTE, OGBG:BYTE
	EXTRN	CSRX:WORD, CSRY:WORD, LINLEN:WORD	; as SCNDRV has them
DSEG	ENDS

	END
