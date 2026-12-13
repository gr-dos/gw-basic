; GRPT - test text in the graphics modes (src/oem/OEMSCN.ASM, OEMGRP.ASM)
;
; Copyright (c) 2026 Graham Ollis. MIT License: see LICENSE.
;
; A DOS program, linked with OEMSCN.OBJ and OEMGRP.OBJ, that
; scripts/oem-test runs under GR-DOS in QEMU. In SCREEN 1 and then 2, set
; through SCRSTT, it runs:
;
; - SCROLL on SCROLLT's cases (tests/oem/SCROLLT.ASM), the columns
;   counted from the mode's width. Video memory is filled with a pattern
;   first; afterwards all 16 KB of it must match a reference copy made
;   here pixel row by pixel row, through a buffer, with its own
;   arithmetic for the CGA's two banks of rows. SCROLL must keep every
;   register and leave the direction flag clear.
; - The cursor, both kinds (OGCSR): it must change the screen, and after
;   the foreground changes (SETFBC), OGCOFF must restore it exactly.
; - Characters written by SCROUT in the text colours, reversed, and (in
;   SCREEN 1) in other pairs of colours: SCRINP must read each back, with
;   the text colours set back to the defaults first.
;
; Then it returns to text, prints a line for each failure and
;   GRPT: NN cases, NN failed
; and exits with the number failed.

	.8086			; the assembler refuses later instructions

BANK	EQU	2000H
BPL	EQU	80
VBYTES	EQU	4000H		; video memory: both banks and their gaps

STACK	SEGMENT STACK 'STACK'
	DW	256 DUP (?)
STACK	ENDS

DSEG	SEGMENT PUBLIC 'DATASG'
	EXTRN	OSCOLS:BYTE
	PUBLIC	CSAVEA, CSAVEM, CSRX, CSRY, LINLEN
CSAVEA	DW	?		; BASIC's, which OEMGRP uses
CSAVEM	DB	?
CSRX	DB	?
CSRY	DB	?
LINLEN	DB	?

; SCROLL's cases, as SCROLLT's: source column, row; destination column,
; row; columns, rows; 1 if SCROLL must copy, 0 if it must change nothing.
; A column or a count of columns from W-48 to W+15 is written W+n, as
; 0D0h+n, W being the mode's width.
W	EQU	0D0H
CASES	DB	1,2,   1,1,   W,24,  1	;  1 scroll up a line
	DB	1,1,   1,2,   W,24,  1	;  2 scroll down a line
	DB	1,6,   1,1,   W,20,  1	;  3 scroll up five lines
	DB	10,5,  11,5,  W-10,1,1	;  4 insert: right a cell, to the last column
	DB	11,5,  10,5,  W-10,1,1	;  5 delete: left a cell, from the last column
	DB	5,5,   7,8,   20,6,  1	;  6 overlapping, down and right
	DB	7,8,   5,5,   20,6,  1	;  7 overlapping, up and left
	DB	20,5,  15,7,  20,6,  1	;  8 overlapping, down and left
	DB	15,7,  20,5,  20,6,  1	;  9 overlapping, up and right
	DB	3,3,   3,3,   10,3,  1	; 10 onto itself
	DB	1,1,   1,1,   W,25,  1	; 11 the whole screen onto itself
	DB	W-19,20, 1,1, 20,6,  1	; 12 from the bottom right corner
	DB	1,1,   W-19,20, 20,6,1	; 13 to the bottom right corner
	DB	W,25,  1,1,   1,1,   1	; 14 the last cell
	DB	1,25,  2,25,  W-1,1, 1	; 15 insert on the last row
	DB	W-19,1, 1,1,  21,1,  0	; 16 source one column too wide
	DB	1,1,   W-19,1, 21,1, 0	; 17 destination one column too wide
	DB	1,1,   1,21,  10,6,  0	; 18 destination one row too low
	DB	1,21,  1,1,   10,6,  0	; 19 source one row too low
	DB	1,1,   2,1,   0,5,   0	; 20 no columns
	DB	1,1,   1,2,   5,0,   0	; 21 no rows
	DB	0,1,   1,1,   5,1,   0	; 22 column 0
	DB	1,1,   1,0,   5,1,   0	; 23 row 0
	DB	1,1,   W+1,1, 1,1,   0	; 24 the column after the last
	DB	1,1,   1,26,  1,1,   0	; 25 row 26
	DB	1,1,   1,1,   255,255,0	; 26 far too big
	DB	2,1,   1,1,   255,1, 0	; 27 wraps round 8 bits
CASEND	LABEL	BYTE

; Characters for SCROUT and SCRINP: foreground, background, character;
; the colours FFh for the mode's largest. In SCREEN 2 only the first two.
TEXTS	DB	0FFH,0,  'A'	; the text colours
	DB	0,0FFH,  'B'	; reversed, as on the function key line
	DB	1,2,     'C'	; neither the text background
	DB	2,1,     'D'
	DB	3,1,     'E'
	DB	0,2,     'F'	; the background, a colour not the text's
	DB	0FFH,0,  ' '
TEXTN	EQU	($-TEXTS)/3

SLIST	DB	1, 0FFH, ?	; SCREEN mode
MODE	DB	?
BPC	DB	?		; bytes a cell is wide
VMAX	DB	?		; the largest colour
CASENO	DB	?
NCASES	DB	0
NFAIL	DB	0
FAILS	DB	3*64 DUP (?)	; mode, case number, kind, for each failure
SCOL	DB	?		; the SCROLL case being run
SROW	DB	?
DCOL	DB	?
DROW	DB	?
NCOL	DB	?
NROW	DB	?
EXPECT	DB	?
RAX	DW	?		; registers as SCROLL got them
RBX	DW	?
RCX	DW	?
RFLAGS	DW	?		; flags as SCROLL left them

SHADOW	DB	VBYTES DUP (?)	; what video memory should hold
TEMP	DB	VBYTES DUP (?)	; the source rows, for the reference copy

MSGHD	DB	'GRPT: $'
MSGSCR	DB	'SCREEN $'
MSGCS	DB	' case $'
MSGF	DB	' failed: $'
KINDS	DB	'R'		; each kind of failure, and its message
	DW	OFFSET MSGR
	DB	'M'
	DW	OFFSET MSGM
	DB	'D'
	DW	OFFSET MSGD
	DB	'C'
	DW	OFFSET MSGC
	DB	'T'
	DW	OFFSET MSGT
	DB	'S'
	DW	OFFSET MSGS
KINDN	EQU	($-KINDS)/3
MSGR	DB	'registers or flags$'
MSGM	DB	'screen$'
MSGD	DB	'cursor not drawn$'
MSGC	DB	'cursor left marks$'
MSGT	DB	'character read back wrong$'
MSGS	DB	'SCREEN refused$'
MSGNL	DB	13,10,'$'
MSGN1	DB	' cases, $'
MSGN2	DB	' failed',13,10,'$'
DSEG	ENDS

CSEG	SEGMENT PUBLIC 'CODESG'
	ASSUME	CS:CSEG, DS:DSEG, SS:STACK

	EXTRN	SCRSTT:NEAR, SCROLL:NEAR, SCROUT:NEAR, SCRINP:NEAR, SETFBC:NEAR
	EXTRN	OGCSR:NEAR, OGCOFF:NEAR
	PUBLIC	SCNSWI, SCNCLR

; OEMSCN calls these to tell the screen editor of a new mode.
SCNSWI:
SCNCLR:	RET

START:	MOV	AX,DSEG
	MOV	DS,AX
	MOV	MODE,1
	CALL	MODET
	MOV	MODE,2
	CALL	MODET

	MOV	AX,3		; back to text and report
	INT	10H
	MOV	SI,OFFSET FAILS
	MOV	CL,NFAIL
	XOR	CH,CH
	JCXZ	REP3
REP1:	MOV	DX,OFFSET MSGHD
	CALL	PRSTR
	MOV	DX,OFFSET MSGSCR
	CALL	PRSTR
	CLD
	LODSB
	CALL	PRNUM
	MOV	DX,OFFSET MSGCS
	CALL	PRSTR
	LODSB
	CALL	PRNUM
	MOV	DX,OFFSET MSGF
	CALL	PRSTR
	LODSB
	PUSH	CX
	MOV	BX,OFFSET KINDS
	MOV	CX,KINDN
REP2:	CMP	[BX],AL		; find the kind's message
	JE	REP25
	ADD	BX,3
	LOOP	REP2
	JMP	SHORT REP26
REP25:	MOV	DX,[BX+1]
	CALL	PRSTR
REP26:	POP	CX
	MOV	DX,OFFSET MSGNL
	CALL	PRSTR
	LOOP	REP1
REP3:	MOV	DX,OFFSET MSGHD
	CALL	PRSTR
	MOV	AL,NCASES
	CALL	PRNUM
	MOV	DX,OFFSET MSGN1
	CALL	PRSTR
	MOV	AL,NFAIL
	CALL	PRNUM
	MOV	DX,OFFSET MSGN2
	CALL	PRSTR
	MOV	AL,NFAIL
	MOV	AH,4CH
	INT	21H

; MODET: all the cases in SCREEN MODE.
MODET:	MOV	CASENO,0
	MOV	AL,MODE
	MOV	SLIST+2,AL
	MOV	BPC,1
	MOV	VMAX,1
	CMP	AL,1
	JNE	MODET1
	MOV	BPC,2
	MOV	VMAX,3
MODET1:	CALL	NEXTC
	MOV	BX,OFFSET SLIST
	CALL	SCRSTT
	JNC	MODET2
	MOV	AL,'S'
	JMP	FAIL		; nothing else can run

MODET2:	MOV	SI,OFFSET CASES
MODET3:	CALL	NEXTC
	CLD
	LODSB
	CALL	DECOL
	MOV	SCOL,AL
	LODSB
	MOV	SROW,AL
	LODSB
	CALL	DECOL
	MOV	DCOL,AL
	LODSB
	MOV	DROW,AL
	LODSB
	CALL	DECOL
	MOV	NCOL,AL
	LODSB
	MOV	NROW,AL
	LODSB
	MOV	EXPECT,AL
	PUSH	SI
	CALL	FILL
	CMP	EXPECT,0
	JE	MODET4
	CALL	REFCPY
MODET4:	CALL	RUN
	POP	SI
	CMP	SI,OFFSET CASEND
	JB	MODET3

	MOV	AL,2		; the cursors
	CALL	CURT
	MOV	AL,1
	CALL	CURT

	MOV	SI,OFFSET TEXTS	; the characters
	MOV	CX,TEXTN
	CMP	MODE,1
	JE	MODET5
	MOV	CX,2
MODET5:	CALL	TXTT
	ADD	SI,3
	LOOP	MODET5
	RET

; NEXTC: on to the next case.
NEXTC:	INC	CASENO
	INC	NCASES
	RET

; DECOL: AL as a column or count of columns: W+n is the width plus n.
DECOL:	CMP	AL,W-48
	JB	DECOL9
	CMP	AL,W+16
	JAE	DECOL9
	SUB	AL,W
	ADD	AL,OSCOLS
DECOL9:	RET

; FAIL: record a failure of kind AL in this case.
FAIL:	PUSH	BX
	MOV	BL,NFAIL
	CMP	BL,64
	JAE	FAIL9		; too many to list; the count is still right
	XOR	BH,BH
	ADD	BX,BX
	ADD	BL,NFAIL	; BX = 3 * NFAIL
	ADC	BH,0
	MOV	AH,MODE
	MOV	FAILS[BX],AH
	MOV	AH,CASENO
	MOV	FAILS[BX+1],AH
	MOV	FAILS[BX+2],AL
FAIL9:	INC	NFAIL
	POP	BX
	RET

; FILL: video memory and SHADOW = a pattern in which each byte of a pixel
; row differs from its neighbours, and each row from the rows around it.
FILL:	PUSH	AX
	PUSH	BX
	PUSH	CX
	PUSH	DI
	PUSH	ES
	MOV	AX,0B800H
	MOV	ES,AX
	XOR	DI,DI
	MOV	CX,VBYTES
FILL1:	MOV	AX,DI
	MOV	BL,37
	MUL	BL		; low byte of the offset times 37
	MOV	BX,DI
	XOR	AL,BH
	ADD	AL,BH
	MOV	ES:[DI],AL
	MOV	SHADOW[DI],AL
	INC	DI
	LOOP	FILL1
	POP	ES
	POP	DI
	POP	CX
	POP	BX
	POP	AX
	RET

; PXADDR: AX = the offset of byte BX of pixel row AX: even rows from 0,
; odd rows from BANK, BPL bytes a row.
PXADDR:	PUSH	DX
	PUSH	CX
	MOV	CX,AX
	SHR	AX,1
	MOV	DX,BPL
	MUL	DX
	TEST	CL,1
	JZ	PXADR1
	ADD	AX,BANK
PXADR1:	ADD	AX,BX
	POP	CX
	POP	DX
	RET

; REFCPY: the case's copy, done on SHADOW through TEMP, a pixel row at a
; time: every source row into TEMP first, then every one out.
REFCPY:	PUSH	DS
	POP	ES
	MOV	AL,NCOL		; DX = bytes a pixel row
	MUL	BPC
	MOV	DX,AX
	MOV	DI,OFFSET TEMP
	MOV	AL,SROW
	MOV	AH,SCOL
	CALL	ROWPOS		; BP = the first pixel row, BX = its byte
	MOV	AL,NROW
	MOV	AH,8
	MUL	AH
	MOV	CX,AX		; pixel rows
REFC1:	PUSH	CX
	MOV	AX,BP
	CALL	PXADDR
	MOV	SI,OFFSET SHADOW
	ADD	SI,AX
	MOV	CX,DX
	CLD
	REP	MOVSB
	INC	BP
	POP	CX
	LOOP	REFC1
	MOV	SI,OFFSET TEMP
	MOV	AL,DROW
	MOV	AH,DCOL
	CALL	ROWPOS
	MOV	AL,NROW
	MOV	AH,8
	MUL	AH
	MOV	CX,AX
REFC2:	PUSH	CX
	MOV	AX,BP
	CALL	PXADDR
	MOV	DI,OFFSET SHADOW
	ADD	DI,AX
	MOV	CX,DX
	REP	MOVSB
	INC	BP
	POP	CX
	LOOP	REFC2
	RET

; ROWPOS: BP = the top pixel row of character row AL, BX = the byte of
; character column AH in a pixel row (both 1-based).
ROWPOS:	PUSH	AX
	PUSH	DX
	MOV	DL,AH
	DEC	AL
	MOV	AH,8
	MUL	AH
	MOV	BP,AX
	MOV	AL,DL
	DEC	AL
	MUL	BPC
	MOV	BX,AX
	POP	DX
	POP	AX
	RET

; RUN: call SCROLL for the case, with known values in the other
; registers, then check the registers, the flags and the screen.
RUN:	MOV	AH,SCOL
	MOV	AL,SROW
	MOV	BH,DCOL
	MOV	BL,DROW
	MOV	CH,NCOL
	MOV	CL,NROW
	MOV	RAX,AX
	MOV	RBX,BX
	MOV	RCX,CX
	MOV	DX,1234H
	MOV	ES,DX
	MOV	DX,0D1D1H
	MOV	SI,05151H
	MOV	DI,0D1D1H+1
	PUSH	BP
	MOV	BP,0BBBBH
	CLD
	CALL	SCROLL
	PUSHF
	POP	RFLAGS
	CMP	BP,0BBBBH
	POP	BP
	JNE	RUNREG
	PUSH	AX
	MOV	AX,DS
	CMP	AX,DSEG
	POP	AX
	JNE	RUNREG
	CMP	AX,RAX
	JNE	RUNREG
	CMP	BX,RBX
	JNE	RUNREG
	CMP	CX,RCX
	JNE	RUNREG
	CMP	DX,0D1D1H
	JNE	RUNREG
	CMP	SI,05151H
	JNE	RUNREG
	CMP	DI,0D1D1H+1
	JNE	RUNREG
	MOV	AX,ES
	CMP	AX,1234H
	JNE	RUNREG
	TEST	RFLAGS,400H	; direction flag
	JNZ	RUNREG
	CALL	SAME
	JE	RUN9
	MOV	AL,'M'
	JMP	FAIL
RUNREG:	MOV	AL,'R'
	JMP	FAIL
RUN9:	RET

; SAME: ZF set if video memory is SHADOW.
SAME:	PUSH	CX
	PUSH	SI
	PUSH	DI
	PUSH	ES
	MOV	CX,0B800H
	MOV	ES,CX
	MOV	SI,OFFSET SHADOW
	XOR	DI,DI
	MOV	CX,VBYTES/2
	CLD
	REPE	CMPSW
	POP	ES
	POP	DI
	POP	SI
	POP	CX
	RET

; CURT: the cursor of type AL, drawn at column 5, row 3 in the largest
; colour, must change the screen; drawn in colour 1 or 0 instead, then
; taken away, it must leave the screen as it was.
CURT:	PUSH	AX
	CALL	NEXTC
	CALL	FILL
	MOV	CSRX,5
	MOV	CSRY,3
	MOV	AL,OSCOLS
	MOV	LINLEN,AL
	MOV	AL,VMAX		; the text colours: largest on 0
	XOR	BL,BL
	CALL	SETFBC
	POP	AX
	CALL	OGCSR
	CALL	SAME
	JNE	CURT1
	MOV	AL,'D'
	CALL	FAIL
CURT1:	MOV	AL,VMAX		; another foreground
	SHR	AL,1
	XOR	BL,BL
	CALL	SETFBC
	CALL	OGCOFF
	MOV	AL,VMAX
	XOR	BL,BL
	CALL	SETFBC
	CALL	SAME
	JE	CURT9
	MOV	AL,'C'
	CALL	FAIL
CURT9:	RET

; TXTT: the character at SI+2, written by SCROUT in the colours at SI
; and SI+1, at column CASENO, row 12, must be read back by SCRINP in the
; text colours.
TXTT:	PUSH	CX
	PUSH	SI
	CALL	NEXTC
	MOV	AL,[SI]
	CALL	DEVMAX
	MOV	BL,AL
	MOV	AL,[SI+1]
	CALL	DEVMAX
	XCHG	AL,BL		; AL = foreground, BL = background
	CALL	SETFBC
	MOV	AL,[SI+2]
	XOR	AH,AH
	MOV	DH,CASENO
	MOV	DL,12
	CALL	SCROUT
	MOV	AL,VMAX
	XOR	BL,BL
	CALL	SETFBC
	MOV	AX,0FFFFH
	CALL	SCRINP
	CMP	AH,0
	JNE	TXTT8
	CMP	AL,[SI+2]
	JE	TXTT9
TXTT8:	MOV	AL,'T'
	CALL	FAIL
TXTT9:	POP	SI
	POP	CX
	RET

; DEVMAX: AL = the largest colour if AL is FFh.
DEVMAX:	CMP	AL,0FFH
	JNE	DEVMX9
	MOV	AL,VMAX
DEVMX9:	RET

; PRSTR: print the $-ended string at DX.
PRSTR:	PUSH	AX
	MOV	AH,9
	INT	21H
	POP	AX
	RET

; PRNUM: print AL, 0-99, in decimal.
PRNUM:	PUSH	AX
	PUSH	DX
	AAM			; AH = tens, AL = units
	PUSH	AX
	OR	AH,AH
	JZ	PRNUM1
	MOV	DL,AH
	ADD	DL,'0'
	MOV	AH,2
	INT	21H
PRNUM1:	POP	AX
	MOV	DL,AL
	ADD	DL,'0'
	MOV	AH,2
	INT	21H
	POP	DX
	POP	AX
	RET

CSEG	ENDS
	END	START
