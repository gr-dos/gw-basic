; SCROLLT - test SCROLL (src/oem/OEMSCN.ASM) on video memory
;
; Copyright (c) 2026 Graham Ollis. MIT License: see LICENSE.
;
; A DOS program, linked with OEMSCN.OBJ, that scripts/oem-test runs under
; GR-DOS in QEMU. For each case it fills the 80x25 screen with a pattern,
; one value a cell, and calls SCROLL. If the case is a rectangle on the
; screen, the screen must then match a reference copy: the source cells
; copied out to a buffer, then into the destination, which is right
; however the rectangles overlap. Otherwise the screen must be unchanged.
; SCROLL must also keep every register and leave the direction flag clear.
;
; Then it clears the screen and prints a line for each failure and
;   SCROLLT: NN cases, NN failed
; and exits with the number failed.

	.8086

COLS	EQU	80
ROWS	EQU	25
CELLS	EQU	COLS*ROWS

STACK	SEGMENT STACK 'STACK'
	DW	256 DUP (?)
STACK	ENDS

DSEG	SEGMENT PUBLIC 'DATASG'
	EXTRN	OSVSEG:WORD
	PUBLIC	OGFG, OGBG
OGFG	DB	?		; OEMGRP's text colours, for OEMSCN
OGBG	DB	?
	PUBLIC	CSRX, CSRY, LINLEN
CSRX	DW	?		; the editor's cursor, as SCNDRV's, for
CSRY	DW	?		;   OEMSCN's OSTERM, which SCROLLT does not
LINLEN	DW	?		;   call

; Each case: source column, row; destination column, row; columns, rows;
; 1 if SCROLL must copy, 0 if it must change nothing.
CASES	DB	1,2,   1,1,   80,24, 1	;  1 scroll up a line
	DB	1,1,   1,2,   80,24, 1	;  2 scroll down a line
	DB	1,6,   1,1,   80,20, 1	;  3 scroll up five lines
	DB	10,5,  11,5,  70,1,  1	;  4 insert: right a cell, to column 80
	DB	11,5,  10,5,  70,1,  1	;  5 delete: left a cell, from column 80
	DB	5,5,   7,8,   20,6,  1	;  6 overlapping, down and right
	DB	7,8,   5,5,   20,6,  1	;  7 overlapping, up and left
	DB	20,5,  15,7,  20,6,  1	;  8 overlapping, down and left
	DB	15,7,  20,5,  20,6,  1	;  9 overlapping, up and right
	DB	3,3,   3,3,   10,3,  1	; 10 onto itself
	DB	1,1,   1,1,   80,25, 1	; 11 the whole screen onto itself
	DB	61,20, 1,1,   20,6,  1	; 12 from the bottom right corner
	DB	1,1,   61,20, 20,6,  1	; 13 to the bottom right corner
	DB	80,25, 1,1,   1,1,   1	; 14 the last cell
	DB	1,25,  2,25,  79,1,  1	; 15 insert on the last row
	DB	61,1,  1,1,   21,1,  0	; 16 source one column too wide
	DB	1,1,   61,1,  21,1,  0	; 17 destination one column too wide
	DB	1,1,   1,21,  10,6,  0	; 18 destination one row too low
	DB	1,21,  1,1,   10,6,  0	; 19 source one row too low
	DB	1,1,   2,1,   0,5,   0	; 20 no columns
	DB	1,1,   1,2,   5,0,   0	; 21 no rows
	DB	0,1,   1,1,   5,1,   0	; 22 column 0
	DB	1,1,   1,0,   5,1,   0	; 23 row 0
	DB	1,1,   81,1,  1,1,   0	; 24 column 81
	DB	1,1,   1,26,  1,1,   0	; 25 row 26
	DB	1,1,   1,1,   255,255,0	; 26 far too big
	DB	2,1,   1,1,   255,1, 0	; 27 wraps round 8 bits
CASEND	LABEL	BYTE
NCASES	EQU	(CASEND-CASES)/7

SCOL	DB	?		; the case being run
SROW	DB	?
DCOL	DB	?
DROW	DB	?
NCOL	DB	?
NROW	DB	?
EXPECT	DB	?
CASENO	DB	?
NFAIL	DB	0
FAILS	DB	2*NCASES DUP (?)	; case number, 'R' or 'M', for each failure
RAX	DW	?		; registers as SCROLL got them
RBX	DW	?
RCX	DW	?
RFLAGS	DW	?		; flags as SCROLL left them

SHADOW	DW	CELLS DUP (?)	; what the screen should hold
TEMP	DW	CELLS DUP (?)	; the source cells, for the reference copy

MSGHD	DB	'SCROLLT: $'
MSGCS	DB	'case $'
MSGREG	DB	' failed: registers or flags',13,10,'$'
MSGMEM	DB	' failed: screen',13,10,'$'
MSGN1	DB	' cases, $'
MSGN2	DB	' failed',13,10,'$'
DSEG	ENDS

CSEG	SEGMENT PUBLIC 'CODESG'
	ASSUME	CS:CSEG, DS:DSEG, SS:STACK

	EXTRN	SCROLL:NEAR
	PUBLIC	SCNSWI, SCNCLR
	PUBLIC	OGINIT, OGCHR, OGRDCH, OGSCRL, OGCLRL, OGCLS, OGCOFF

; OEMSCN calls these from OSINIT and CLRSCN, which this test does not call,
; and OEMGRP's in graphics modes, which it never sets.
SCNSWI:
SCNCLR:
OGINIT:
OGCHR:
OGRDCH:
OGSCRL:
OGCLRL:
OGCLS:
OGCOFF:	RET

START:	MOV	AX,DSEG
	MOV	DS,AX
	MOV	AX,3		; 80x25 colour text
	INT	10H
	MOV	SI,OFFSET CASES
	MOV	CASENO,1
CASE:	CLD
	LODSB
	MOV	SCOL,AL
	LODSB
	MOV	SROW,AL
	LODSB
	MOV	DCOL,AL
	LODSB
	MOV	DROW,AL
	LODSB
	MOV	NCOL,AL
	LODSB
	MOV	NROW,AL
	LODSB
	MOV	EXPECT,AL
	PUSH	SI
	CALL	FILL
	CMP	EXPECT,0
	JE	CASE1
	CALL	REFCPY
CASE1:	CALL	RUN
	POP	SI
	INC	CASENO
	CMP	SI,OFFSET CASEND
	JB	CASE

	MOV	AX,3		; clear the screen and report
	INT	10H
	MOV	SI,OFFSET FAILS
	MOV	CL,NFAIL
	XOR	CH,CH
	JCXZ	REP3
REP1:	MOV	DX,OFFSET MSGHD
	CALL	PRSTR
	MOV	DX,OFFSET MSGCS
	CALL	PRSTR
	LODSB
	CALL	PRNUM
	LODSB
	MOV	DX,OFFSET MSGREG
	CMP	AL,'R'
	JE	REP2
	MOV	DX,OFFSET MSGMEM
REP2:	CALL	PRSTR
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

; FILL: screen and SHADOW = the pattern: cell N holds N.
FILL:	MOV	ES,OSVSEG
	XOR	DI,DI
	XOR	AX,AX
	MOV	CX,CELLS
FILL1:	STOSW
	MOV	SHADOW[DI-2],AX
	INC	AX
	LOOP	FILL1
	RET

; OFFS: AX = byte offset of column BH, row BL (1-based) in a screen.
OFFS:	PUSH	DX
	MOV	AL,BL
	DEC	AL
	MOV	AH,COLS
	MUL	AH
	MOV	DL,BH
	XOR	DH,DH
	DEC	DX
	ADD	AX,DX
	SHL	AX,1
	POP	DX
	RET

; REFCPY: the case's copy, done on SHADOW through TEMP.
REFCPY:	PUSH	DS
	POP	ES
	MOV	DI,OFFSET TEMP
	MOV	BH,SCOL
	MOV	BL,SROW
	MOV	DL,NROW
REFC1:	CALL	OFFS
	MOV	SI,OFFSET SHADOW
	ADD	SI,AX
	MOV	CL,NCOL
	XOR	CH,CH
	REP	MOVSW
	INC	BL
	DEC	DL
	JNZ	REFC1
	MOV	SI,OFFSET TEMP
	MOV	BH,DCOL
	MOV	BL,DROW
	MOV	DL,NROW
REFC2:	CALL	OFFS
	MOV	DI,OFFSET SHADOW
	ADD	DI,AX
	MOV	CL,NCOL
	XOR	CH,CH
	REP	MOVSW
	INC	BL
	DEC	DL
	JNZ	REFC2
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
	MOV	ES,OSVSEG
	MOV	SI,OFFSET SHADOW
	XOR	DI,DI
	MOV	CX,CELLS
	CLD
	REPE	CMPSW
	JE	RUN9
	MOV	AL,'M'
	JMP	SHORT RUNF
RUNREG:	MOV	AL,'R'
RUNF:	MOV	BL,NFAIL
	XOR	BH,BH
	SHL	BX,1
	MOV	AH,CASENO
	MOV	FAILS[BX],AH
	MOV	FAILS[BX+1],AL
	INC	NFAIL
RUN9:	RET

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
