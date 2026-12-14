; OEMGRP - graphics routines of the GW-BASIC OEM layer: CGA 320x200 and
; 640x200
;
; Copyright (c) 2026 Graham Ollis. MIT License: see LICENSE.
; Written for this project from the interface in Microsoft's GENGRP.ASM,
; ADVGRP.ASM and GWSTS.ASM (docs/oem-interface.md); no OEM code was copied.
;
; SCREEN 1 is the CGA's 320x200 mode, 2 bits a pixel, four pixels a byte;
; SCREEN 2 is 640x200, 1 bit a pixel, eight a byte. Both keep even pixel
; rows at B800:0000 and odd ones at B800:2000, 80 bytes a row, the leftmost
; pixel in a byte's high bits. In SCREEN 0, text, PIXSIZ reports no
; graphics, and BASIC refuses graphics statements before calling the rest.
;
; The current point C is an address in video memory and a mask of the
; pixel's bits in that byte (FETCHC, STOREC). The routines here keep every
; register but their results and the flags, more than their callers need.
;
; The screen routines in OEMSCN call the OG routines at the end to show
; text in the graphics modes: characters drawn from the BIOS's 8x8 font,
; read back by matching it, scrolled and cleared as pixels, and a cursor
; drawn by exclusive-or.

VSEG	EQU	0B800H		; CGA video memory
BANK	EQU	2000H		; odd rows
BPL	EQU	80		; bytes a pixel row
LASTY	EQU	199

	.8086			; the assembler refuses later instructions

CSEG	SEGMENT PUBLIC 'CODESG'
	ASSUME	CS:CSEG, DS:DSEG

	PUBLIC	PIXSIZ, GRPSIZ, SETATR, SCALXY, MAPXYC, FETCHC, STOREC
	PUBLIC	SETC, READC, NSETCX, UPC, DOWNC, LEFTC, RIGHTC, TUPC, TDOWNC
	PUBLIC	PNTINI, SCANL, SCANR, GTASPC, PGINIT, NREAD, NWRITE
	PUBLIC	OGINIT, OGCHR, OGRDCH, OGSCRL, OGCLRL, OGCLS, OGCSR, OGCOFF
	PUBLIC	OGFG, OGBG

; OGINIT: AL = the SCREEN mode just set, 0, 1 or 2. Sets this module's
; idea of the screen, and in a graphics mode the default colours, the
; current attribute, and the font for text. Called by OEMSCN.
OGINIT:	PUSH	AX
	PUSH	BX
	PUSH	CX
	PUSH	DX
	PUSH	ES
	MOV	BYTE PTR OGCSRF,0	; the screen was cleared: no cursor drawn
	MOV	BYTE PTR OGBPP,0
	OR	AL,AL
	JNZ	OGINI0
	JMP	OGINI9		; text
OGINI0:	MOV	BYTE PTR OGBPP,2		; SCREEN 1
	MOV	OGMAXX,319
	MOV	BYTE PTR OGLMSK,0C0H
	MOV	BYTE PTR OGVMAX,3
	MOV	BYTE PTR OGBPC,2
	CMP	AL,1
	JE	OGINI1
	MOV	BYTE PTR OGBPP,1		; SCREEN 2
	MOV	OGMAXX,639
	MOV	BYTE PTR OGLMSK,80H
	MOV	BYTE PTR OGVMAX,1
	MOV	BYTE PTR OGBPC,1
OGINI1:	MOV	AL,OGVMAX
	MOV	OGFG,AL
	MOV	BYTE PTR OGBG,0
	CALL	SETATR
	; The 8x8 font: characters 0-127 at INT 43h's vector on an EGA or
	; later (INT 10h AH=12h BL=10h answers), else in the PC BIOS at
	; F000:FA6E; 128-255 at INT 1Fh's vector, or none if it is 0.
	MOV	AH,12H
	MOV	BL,10H
	INT	10H
	XOR	AX,AX
	MOV	ES,AX
	MOV	AX,0FA6EH
	MOV	DX,0F000H
	CMP	BL,10H
	JE	OGINI2		; not an EGA or later
	MOV	AX,ES:[43H*4]
	MOV	DX,ES:[43H*4+2]
OGINI2:	MOV	OGFNT0,AX
	MOV	OGFNT0+2,DX
	MOV	AX,ES:[1FH*4]
	MOV	OGFNT1,AX
	MOV	AX,ES:[1FH*4+2]
	MOV	OGFNT1+2,AX
OGINI9:	POP	ES
	POP	DX
	POP	CX
	POP	BX
	POP	AX
	RET

; PIXSIZ: AL = bits a pixel, 0 = no graphics. Keeps BX.
PIXSIZ:	MOV	AL,OGBPP
	RET

; GRPSIZ: CX = largest X, DX = largest Y. In text, those of 640x200.
GRPSIZ:	MOV	CX,639
	MOV	DX,LASTY
	CMP	OGBPP,0
	JE	GRPSZ9
	MOV	CX,OGMAXX
GRPSZ9:	RET

; SETATR: AL = attribute; carry set if it is illegal, more than the mode's
; largest colour. Any is accepted in text, where nothing is drawn.
SETATR:	CMP	OGBPP,0
	JE	SETAT1
	CMP	AL,OGVMAX
	JA	SETAT8
SETAT1:	MOV	OGATTR,AL
	PUSH	AX
	CALL	OGPATN
	MOV	OGPAT,AL
	POP	AX
	CLC
	RET
SETAT8:	STC
	RET

; OGPATN: AL = colour AL in every pixel of a byte: 55h a step in SCREEN 1,
; 0 or 0FFh in SCREEN 2. Keeps AH.
OGPATN:	CMP	OGBPP,2
	JNE	OGPAT1
	AND	AL,3
	PUSH	DX
	MOV	DL,AL		; 55h times: four copies of the 2 bits
	SHL	AL,1
	SHL	AL,1
	OR	AL,DL
	MOV	DL,AL
	SHL	AL,1
	SHL	AL,1
	SHL	AL,1
	SHL	AL,1
	OR	AL,DL
	POP	DX
	RET
OGPAT1:	AND	AL,1
	NEG	AL		; 0 or 0FFh
	RET

; SCALXY: CX = X, DX = Y, signed. Brought onto the screen; carry set if
; they were on it already, clear if either was moved. In text, carry
; clear: POINT then returns -1.
SCALXY:	CMP	OGBPP,0
	JNE	SCALX0
	CLC
	RET
SCALX0:	PUSH	AX
	MOV	AL,1		; on the screen
	OR	CX,CX
	JNS	SCALX1
	XOR	CX,CX
	XOR	AL,AL
	JMP	SHORT SCALX2
SCALX1:	CMP	CX,OGMAXX
	JLE	SCALX2
	MOV	CX,OGMAXX
	XOR	AL,AL
SCALX2:	OR	DX,DX
	JNS	SCALX3
	XOR	DX,DX
	XOR	AL,AL
	JMP	SHORT SCALX4
SCALX3:	CMP	DX,LASTY
	JLE	SCALX4
	MOV	DX,LASTY
	XOR	AL,AL
SCALX4:	SHR	AL,1		; carry = on the screen
	POP	AX
	RET

; MAPXYC: C = the point CX, DX, which is on the screen.
MAPXYC:	PUSH	AX
	PUSH	BX
	PUSH	CX
	PUSH	DX
	PUSH	SI
	MOV	SI,CX		; X
	MOV	AX,DX
	CALL	OGLINE		; AX = the row's offset
	MOV	CL,2		; SCREEN 1: X / 4, X mod 4
	MOV	DH,3
	CMP	OGBPP,2
	JE	MAPXY2
	MOV	CL,3		; SCREEN 2: X / 8, X mod 8
	MOV	DH,7
MAPXY2:	MOV	BX,SI
	SHR	BX,CL
	ADD	AX,BX
	MOV	OGADDR,AX
	MOV	AX,SI
	AND	AL,DH		; the pixel in its byte, from the left
	MUL	OGBPP
	MOV	CL,AL
	MOV	AL,OGLMSK
	SHR	AL,CL
	MOV	OGMASK,AL
	POP	SI
	POP	DX
	POP	CX
	POP	BX
	POP	AX
	RET

; FETCHC: AL = mask, BX = address of C. STOREC sets them.
FETCHC:	MOV	AL,OGMASK
	MOV	BX,OGADDR
	RET

STOREC:	MOV	OGMASK,AL
	MOV	OGADDR,BX
	RET

; SETC: C = the current attribute.
SETC:	PUSH	AX
	MOV	AL,OGPAT
	CALL	OGSETP
	POP	AX
	RET

; OGSETP: C = the pixel of pattern AL (OGPATN).
OGSETP:	PUSH	AX
	PUSH	BX
	PUSH	ES
	MOV	BX,VSEG
	MOV	ES,BX
	MOV	BX,OGADDR
	MOV	AH,OGMASK
	AND	AL,AH
	NOT	AH
	AND	AH,ES:[BX]
	OR	AL,AH
	MOV	ES:[BX],AL
	POP	ES
	POP	BX
	POP	AX
	RET

; READC: AL = the attribute of C.
READC:	PUSH	BX
	PUSH	CX
	PUSH	ES
	MOV	BX,VSEG
	MOV	ES,BX
	MOV	BX,OGADDR
	MOV	CL,OGMASK
	MOV	AL,ES:[BX]
	AND	AL,CL
	JZ	READC9		; 0, and the loop below needs CL nonzero
READC1:	TEST	CL,1
	JNZ	READC9
	SHR	CL,1
	SHR	AL,1
	JMP	READC1
READC9:	POP	ES
	POP	CX
	POP	BX
	RET

; RIGHTC, LEFTC, UPC, DOWNC: move C one pixel. UPC from the top row, and
; DOWNC from the bottom one, leave C in the unseen gap after a bank of
; rows (1F40h-1FFFh); callers never set a pixel there.
RIGHTC:	PUSH	AX
	PUSH	CX
	MOV	AL,OGMASK
	MOV	CL,OGBPP
	ROR	AL,CL
	MOV	OGMASK,AL
	TEST	AL,80H		; the leftmost pixel of the next byte
	JZ	RIGHT9
	INC	OGADDR
RIGHT9:	POP	CX
	POP	AX
	RET

LEFTC:	PUSH	AX
	PUSH	CX
	MOV	AL,OGMASK
	MOV	CL,OGBPP
	ROL	AL,CL
	MOV	OGMASK,AL
	TEST	AL,1		; the rightmost pixel of the byte before
	JZ	LEFT9
	DEC	OGADDR
LEFT9:	POP	CX
	POP	AX
	RET

UPC:	CMP	OGADDR,BANK
	JB	UPC1
	SUB	OGADDR,BANK	; odd row: the even row above, same pair
	RET
UPC1:	ADD	OGADDR,BANK-BPL	; even row: the odd row of the pair above
	RET

DOWNC:	CMP	OGADDR,BANK
	JAE	DOWNC1
	ADD	OGADDR,BANK	; even row: the odd row below, same pair
	RET
DOWNC1:	SUB	OGADDR,BANK-BPL	; odd row: the even row of the next pair
	RET

; TUPC, TDOWNC: as UPC and DOWNC, but carry set, and C not moved, at the
; top or bottom row.
TUPC:	CMP	OGADDR,BPL
	JB	TMOV8		; row 0
	CALL	UPC
	CLC
	RET
TDOWNC:	CMP	OGADDR,BANK+(LASTY/2)*BPL
	JAE	TMOV8		; row 199
	CALL	DOWNC
	CLC
	RET
TMOV8:	STC
	RET

; NSETCX: set BX pixels rightwards from C, which moves. Whole bytes are
; set at once.
NSETCX:	PUSH	AX
	PUSH	BX
	PUSH	CX
	PUSH	DX
	PUSH	ES
	MOV	AX,VSEG
	MOV	ES,AX
	MOV	CL,2		; DX = pixels a byte: 4 or 8
	SUB	CL,OGBPP
	MOV	DX,4
	SHL	DX,CL
NSETC1:	OR	BX,BX
	JZ	NSETC9
	MOV	AL,OGMASK
	CMP	AL,OGLMSK
	JNE	NSETC2
	CMP	BX,DX
	JB	NSETC2
	MOV	AL,OGPAT	; a whole byte
	PUSH	BX
	MOV	BX,OGADDR
	MOV	ES:[BX],AL
	POP	BX
	INC	OGADDR
	SUB	BX,DX
	JMP	NSETC1
NSETC2:	CALL	SETC
	CALL	RIGHTC
	DEC	BX
	JMP	NSETC1
NSETC9:	POP	ES
	POP	DX
	POP	CX
	POP	BX
	POP	AX
	RET

; GTASPC: BX = the aspect ratio, a pixel's width over its height on a 4:3
; screen, and DX its inverse, both in 256ths: 5/6 in SCREEN 1, 5/12 in
; SCREEN 2.
GTASPC:	MOV	BX,256
	MOV	DX,BX
	CMP	OGBPP,0
	JE	GTASP9
	MOV	BX,213		; 256*5/6
	MOV	DX,307		; 256*6/5
	CMP	OGBPP,2
	JE	GTASP9
	MOV	BX,107		; 256*5/12
	MOV	DX,614		; 256*12/5
GTASP9:	RET

; PNTINI: AL = PAINT's border attribute; carry set if it is illegal. The
; fill is the current attribute.
PNTINI:	CMP	OGBPP,0
	JE	PNTIN8
	CMP	AL,OGVMAX
	JA	PNTIN8
	MOV	OGBORD,AL
	CLC
	RET
PNTIN8:	STC
	RET

; OGXPOS: AX = the X of C.
OGXPOS:	PUSH	BX
	PUSH	CX
	PUSH	DX
	MOV	AX,OGADDR
	AND	AX,BANK-1
	XOR	DX,DX
	MOV	BX,BPL
	DIV	BX		; DX = the byte in its row
	MOV	AX,DX
	MOV	CL,4		; times pixels a byte: 4 or 8
	SUB	CL,OGBPP
	SHL	AX,CL
	MOV	BL,OGLMSK
	MOV	BH,OGMASK
	MOV	CL,OGBPP
OGXPS1:	CMP	BL,BH		; plus the pixel in its byte
	JE	OGXPS9
	OR	BL,BL
	JZ	OGXPS9
	SHR	BL,CL
	INC	AX
	JMP	OGXPS1
OGXPS9:	POP	DX
	POP	CX
	POP	BX
	RET

; SCANR: PAINT's scan right from C, with DX = how many pixels from C may
; be border before giving up (at least 1). Skips border pixels, counting
; DX down; if it reaches 0, or the right edge, nothing is painted. Else
; CSAVEA and CSAVEM = the first pixel that is not border, and from there
; every pixel up to the next border pixel, or the edge, is set to the
; fill. Returns BX = pixels set, DX = what is left of the count, CL = 0 if
; every one already had the fill; C is the border pixel after them, or
; the last of them at the edge.
SCANR:	PUSH	AX
	PUSH	SI
	CALL	OGXPOS
	MOV	SI,AX		; SI = X of C
	XOR	BX,BX
	XOR	CL,CL
SCANR1:	CALL	READC		; skip border
	CMP	AL,OGBORD
	JNE	SCANR3
	DEC	DX
	JZ	SCANR9
	CMP	SI,OGMAXX
	JAE	SCANR9
	CALL	RIGHTC
	INC	SI
	JMP	SCANR1
SCANR3:	MOV	AX,OGADDR	; the start of the run
	MOV	CSAVEA,AX
	MOV	AL,OGMASK
	MOV	CSAVEM,AL
SCANR4:	CALL	READC
	CMP	AL,OGBORD
	JE	SCANR9
	CMP	AL,OGATTR
	JE	SCANR5
	CALL	SETC
	MOV	CL,1
SCANR5:	INC	BX
	CMP	SI,OGMAXX
	JAE	SCANR9
	CALL	RIGHTC
	INC	SI
	JMP	SCANR4
SCANR9:	POP	SI
	POP	AX
	RET

; SCANL: PAINT's scan left from C, which SCANR left as the start of a run,
; already set. Sets each pixel to the left up to the next border pixel, or
; the edge. Returns BX = pixels set, CL = 0 if every one already had the
; fill; C is the leftmost pixel set, or where it was if none.
SCANL:	PUSH	AX
	PUSH	SI
	CALL	OGXPOS
	MOV	SI,AX
	XOR	BX,BX
	XOR	CL,CL
SCANL1:	OR	SI,SI
	JZ	SCANL9		; the left edge
	CALL	LEFTC
	DEC	SI
	CALL	READC
	CMP	AL,OGBORD
	JE	SCANL8
	CMP	AL,OGATTR
	JE	SCANL2
	CALL	SETC
	MOV	CL,1
SCANL2:	INC	BX
	JMP	SCANL1
SCANL8:	CALL	RIGHTC		; back off the border
SCANL9:	POP	SI
	POP	AX
	RET

; PGINIT: GET (carry clear) or PUT (carry set, AL = 0 OR, 1 AND, 2 PRESET,
; 3 PSET, 4 XOR) of a rectangle whose top left is C. CX = bits a row, BX =
; the array's data. NREAD and NWRITE then do a row each from C, which they
; leave where it was, and move on in the array: each row's pixels packed
; from the high bit down, as on the screen, starting a new byte.
PGINIT:	MOV	OGPUTA,AL
	MOV	OGBITS,CX
	MOV	OGARR,BX
	RET

NREAD:	PUSH	AX
	PUSH	BX
	PUSH	CX
	PUSH	DX
	PUSH	SI
	PUSH	DI
	PUSH	OGADDR
	MOV	AL,OGMASK
	PUSH	AX
	MOV	SI,OGBITS
	MOV	DI,OGARR
	XOR	AH,AH		; bits gathered
	XOR	DL,DL		; how many
	XOR	CH,CH
	MOV	CL,OGBPP
NREAD1:	OR	SI,SI
	JZ	NREAD3
	CALL	READC
	SHL	AH,CL
	OR	AH,AL
	ADD	DL,CL
	CMP	DL,8
	JB	NREAD2
	MOV	[DI],AH
	INC	DI
	XOR	AH,AH
	XOR	DL,DL
NREAD2:	CALL	RIGHTC
	SUB	SI,CX
	JMP	NREAD1
NREAD3:	OR	DL,DL		; a part byte: to its high bits
	JZ	NREAD4
	MOV	CL,8
	SUB	CL,DL
	SHL	AH,CL
	MOV	[DI],AH
	INC	DI
NREAD4:	MOV	OGARR,DI
	JMP	SHORT PGEND

NWRITE:	PUSH	AX
	PUSH	BX
	PUSH	CX
	PUSH	DX
	PUSH	SI
	PUSH	DI
	PUSH	OGADDR
	MOV	AL,OGMASK
	PUSH	AX
	MOV	DI,OGBITS
	MOV	SI,OGARR
	XOR	DL,DL		; bits left in DH
	XOR	CH,CH
	MOV	CL,OGBPP
NWRIT1:	OR	DI,DI
	JZ	NWRIT8
	OR	DL,DL
	JNZ	NWRIT2
	MOV	DH,[SI]
	INC	SI
	MOV	DL,8
NWRIT2:	MOV	AL,DH		; BL = the next pixel's bits
	XOR	AH,AH
	SHL	AX,CL
	MOV	DH,AL
	MOV	BL,AH
	SUB	DL,CL
	CALL	READC		; and the screen's
	MOV	BH,OGPUTA
	OR	BH,BH
	JNZ	NWRIT3
	OR	AL,BL		; OR
	JMP	SHORT NWRIT7
NWRIT3:	DEC	BH
	JNZ	NWRIT4
	AND	AL,BL		; AND
	JMP	SHORT NWRIT7
NWRIT4:	DEC	BH
	JNZ	NWRIT5
	MOV	AL,BL		; PRESET
	XOR	AL,OGVMAX
	JMP	SHORT NWRIT7
NWRIT5:	DEC	BH
	JNZ	NWRIT6
	MOV	AL,BL		; PSET
	JMP	SHORT NWRIT7
NWRIT6:	XOR	AL,BL		; XOR
NWRIT7:	PUSH	AX
	CALL	OGPATN
	CALL	OGSETP
	POP	AX
	CALL	RIGHTC
	SUB	DI,CX
	JMP	NWRIT1
NWRIT8:	MOV	OGARR,SI
PGEND:	POP	AX
	MOV	OGMASK,AL
	POP	OGADDR
	POP	DI
	POP	SI
	POP	DX
	POP	CX
	POP	BX
	POP	AX
	RET

; OGLINE: AX = the offset of pixel row AX.
OGLINE:	PUSH	DX
	PUSH	AX
	SHR	AX,1
	MOV	DX,BPL
	MUL	DX
	POP	DX
	TEST	DL,1
	JZ	OGLIN9
	ADD	AX,BANK
OGLIN9:	POP	DX
	RET

; The text routines. A character cell is 8 pixel rows by 8 pixels: 2
; bytes in SCREEN 1, 1 in SCREEN 2. Columns and rows are 1-based.

; OGCELL: AX = the offset of the top pixel row of the cell at column DH,
; row DL, and BX = its Y.
OGCELL:	PUSH	DX
	MOV	AL,DL
	DEC	AL
	MOV	AH,8
	MUL	AH
	MOV	BX,AX
	CALL	OGLINE
	PUSH	AX
	MOV	AL,DH
	DEC	AL
	MUL	OGBPC
	POP	DX
	ADD	AX,DX
	POP	DX
	RET

; OGNEXT: DI = the same byte one pixel row down. Within a cell it never
; passes the bottom of the screen.
OGNEXT:	CMP	DI,BANK
	JAE	OGNXT1
	ADD	DI,BANK
	RET
OGNXT1:	SUB	DI,BANK-BPL
	RET

; OGTXPT: AL = the pattern of the text background, AH = the foreground's.
OGTXPT:	MOV	AL,OGFG
	CALL	OGPATN
	MOV	AH,AL
	MOV	AL,OGBG
	JMP	OGPATN

; OGGLYF: OGGLY = the 8 font bytes of character AL, or blanks if the font
; has none for it.
OGGLYF:	PUSH	AX
	PUSH	CX
	PUSH	SI
	PUSH	DI
	PUSH	DS
	PUSH	ES
	PUSH	DS
	POP	ES		; ES = DSEG
	MOV	DI,OFFSET OGGLY
	MOV	SI,OGFNT0
	MOV	CX,OGFNT0+2
	TEST	AL,80H
	JZ	OGGLY1
	MOV	SI,OGFNT1
	MOV	CX,OGFNT1+2
OGGLY1:	AND	AX,7FH
	CLD
	MOV	DS,CX
	OR	CX,SI
	JNZ	OGGLY2
	MOV	CX,4		; no font: blank
	XOR	AX,AX
	REP	STOSW
	JMP	SHORT OGGLY9
OGGLY2:	MOV	CL,3
	SHL	AX,CL
	ADD	SI,AX
	MOV	CX,8
	REP	MOVSB
OGGLY9:	POP	ES
	POP	DS
	POP	DI
	POP	SI
	POP	CX
	POP	AX
	RET

; OGCHR: draw character AL at column DH, row DL in the text colours.
OGCHR:	PUSH	AX
	PUSH	BX
	PUSH	CX
	PUSH	DX
	PUSH	SI
	PUSH	DI
	PUSH	ES
	CALL	OGGLYF
	CALL	OGCELL
	MOV	DI,AX
	CALL	OGTXPT
	MOV	DX,AX		; DL = background, DH = foreground pattern
	MOV	AX,VSEG
	MOV	ES,AX
	MOV	SI,OFFSET OGGLY
	MOV	CX,8
OGCHR1:	MOV	BL,[SI]		; a row of the glyph
	INC	SI
	CMP	OGBPP,2
	JE	OGCHR2
	MOV	AL,BL		; SCREEN 2: a bit a pixel
	AND	AL,DH
	NOT	BL
	AND	BL,DL
	OR	AL,BL
	MOV	ES:[DI],AL
	JMP	SHORT OGCHR4
OGCHR2:	PUSH	CX		; SCREEN 1: two bits a pixel
	MOV	CX,8
	XOR	AX,AX
OGCHR3:	SHL	AX,1
	SHL	AX,1
	SHL	BL,1
	SBB	BH,BH
	AND	BH,3
	OR	AL,BH
	LOOP	OGCHR3
	POP	CX
	MOV	BX,AX		; 11b where the glyph is set
	MOV	AH,DH
	MOV	AL,DH
	AND	AX,BX		; foreground there
	NOT	BX
	PUSH	DX
	MOV	DH,DL
	AND	BX,DX		; background elsewhere
	POP	DX
	OR	AX,BX
	XCHG	AH,AL		; the left four pixels are the first byte
	MOV	ES:[DI],AX
OGCHR4:	CALL	OGNEXT
	LOOP	OGCHR1
	POP	ES
	POP	DI
	POP	SI
	POP	DX
	POP	CX
	POP	BX
	POP	AX
	RET

; OGRDCH: AX = the character at column DH, row DL (AH = 0): the one whose
; glyph is set where the cell's pixels are not of one colour, or are
; (reverse video); a space if the cell is blank or none matches. The
; colour is the text background if the cell has it, else, if the cell is
; not all one colour, its first pixel's: so text in any two colours is
; read, whatever the text colours are now. A cell all of a colour not the
; background is read as the block character, if the font has one.
OGRDCH:	PUSH	BX
	PUSH	CX
	PUSH	DX
	PUSH	SI
	PUSH	DI
	CALL	OGCELL
	MOV	OGRDCS,AX
	MOV	AL,OGBG
	CALL	OGREL
	CMP	BH,0FFH
	JNE	OGRDC2		; the background is there
	PUSH	ES
	MOV	AX,VSEG		; else its first pixel's colour
	MOV	ES,AX
	MOV	SI,OGRDCS
	MOV	AL,ES:[SI]
	POP	ES
	MOV	CL,8
	SUB	CL,OGBPP
	SHR	AL,CL
	CALL	OGREL
	OR	BL,BL
	JNZ	OGRDC2
	MOV	AL,OGBG		; all one colour: against the background
	CALL	OGREL
OGRDC2:	CALL	OGMTCH
	JNC	OGRDC9
	MOV	SI,OFFSET OGPATB	; reverse video
	MOV	CX,8
OGRDC3:	NOT	BYTE PTR [SI]
	INC	SI
	LOOP	OGRDC3
	NOT	BX
	XCHG	BH,BL
	CALL	OGMTCH
	JNC	OGRDC9
	MOV	AL,' '		; none
OGRDC9:	XOR	AH,AH		; SCRINP's result is AX
	POP	DI
	POP	SI
	POP	DX
	POP	CX
	POP	BX
	RET

; OGREL: OGPATB = the cell at OGRDCS as a glyph, a bit set for each pixel
; not of colour AL. BL = its rows ORed, BH = ANDed.
OGREL:	PUSH	AX
	PUSH	CX
	PUSH	DX
	PUSH	SI
	PUSH	DI
	PUSH	ES
	CALL	OGPATN
	MOV	DL,AL		; the colour's pattern
	MOV	AX,VSEG
	MOV	ES,AX
	MOV	SI,OGRDCS
	MOV	DI,OFFSET OGPATB
	MOV	CX,8
	XOR	BL,BL
	MOV	BH,0FFH
OGREL1:	MOV	AL,ES:[SI]
	MOV	AH,ES:[SI+1]
	XCHG	SI,DI
	CALL	OGNEXT
	XCHG	SI,DI
	XOR	AL,DL
	MOV	DH,AL		; SCREEN 2: as it is
	CMP	OGBPP,2
	JNE	OGREL4
	XOR	AH,DL		; SCREEN 1: a bit for each pixel not 0
	XCHG	AH,AL		; AX = the eight pixels, left in the high bits
	PUSH	CX
	MOV	CX,8
OGREL2:	SHL	DH,1
	TEST	AH,0C0H
	JZ	OGREL3
	OR	DH,1
OGREL3:	SHL	AX,1
	SHL	AX,1
	LOOP	OGREL2
	POP	CX
OGREL4:	MOV	[DI],DH
	INC	DI
	OR	BL,DH
	AND	BH,DH
	LOOP	OGREL1
	POP	ES
	POP	DI
	POP	SI
	POP	DX
	POP	CX
	POP	AX
	RET

; OGMTCH: carry clear and AL = the character whose glyph is OGPATB, or a
; space if it is blank (BL = 0, OGPATB's rows ORed); carry set if none.
OGMTCH:	MOV	AL,' '
	OR	BL,BL
	JZ	OGMTC9		; carry clear
	PUSH	CX
	PUSH	SI
	PUSH	DI
	PUSH	ES
	PUSH	DS
	POP	ES		; ES = DSEG
	XOR	AL,AL
OGMTC1:	CALL	OGGLYF
	MOV	SI,OFFSET OGGLY
	MOV	DI,OFFSET OGPATB
	MOV	CX,8
	CLD
	REPE	CMPSB
	JE	OGMTC8		; carry clear
	INC	AL
	JNZ	OGMTC1
	STC
OGMTC8:	POP	ES
	POP	DI
	POP	SI
	POP	CX
OGMTC9:	RET

; OGSCRL: copy CL rows of CH character cells from column AH, row AL to
; column BH, row BL, both on the screen. Like memmove: pixel rows are
; copied bottom up if the destination is lower, and a row's bytes from
; the right if it is to the right.
OGSCRL:	PUSH	AX
	PUSH	BX
	PUSH	CX
	PUSH	DX
	PUSH	SI
	PUSH	DI
	PUSH	BP
	MOV	OGDSTC,BX
	MOV	DX,AX
	CALL	OGCELL
	MOV	SI,AX		; SI, OGSRCY = source cell
	MOV	OGSRCY,BX
	MOV	DX,OGDSTC
	CALL	OGCELL
	MOV	DI,AX		; DI, BX = destination cell
	AND	SI,BANK-1	; the byte in the row: Y is apart
	MOV	AX,SI
	CALL	OGBYTE
	MOV	SI,AX
	MOV	AX,DI
	AND	AX,BANK-1
	CALL	OGBYTE
	MOV	DI,AX
	MOV	AL,CH		; DX = bytes a pixel row
	MUL	OGBPC
	MOV	DX,AX
	MOV	AL,CL		; CX = pixel rows
	MOV	AH,8
	MUL	AH
	MOV	CX,AX
	MOV	AX,OGSRCY
	MOV	BP,1		; BP = the step from row to row
	CMP	BX,AX
	JBE	OGSCR1
	ADD	AX,CX		; lower: from the bottom row up
	DEC	AX
	ADD	BX,CX
	DEC	BX
	NEG	BP
OGSCR1:	PUSH	CX
	PUSH	AX
	PUSH	BX
	PUSH	SI
	PUSH	DI
	CALL	OGLINE
	ADD	SI,AX
	MOV	AX,BX
	CALL	OGLINE
	ADD	DI,AX
	MOV	CX,DX
	CALL	OGMOVE
	POP	DI
	POP	SI
	POP	BX
	POP	AX
	POP	CX
	ADD	AX,BP
	ADD	BX,BP
	LOOP	OGSCR1
	POP	BP
	POP	DI
	POP	SI
	POP	DX
	POP	CX
	POP	BX
	POP	AX
	RET

; OGBYTE: AX = the byte in its pixel row of offset AX (less than BANK).
OGBYTE:	PUSH	BX
	PUSH	DX
	XOR	DX,DX
	MOV	BX,BPL
	DIV	BX
	MOV	AX,DX
	POP	DX
	POP	BX
	RET

; OGMOVE: copy CX bytes of video memory from SI to DI, like memmove.
OGMOVE:	PUSH	AX
	PUSH	CX
	PUSH	SI
	PUSH	DI
	PUSH	DS
	PUSH	ES
	MOV	AX,VSEG
	MOV	DS,AX
	MOV	ES,AX
	CLD
	CMP	DI,SI
	JBE	OGMOV1
	ADD	SI,CX		; destination after source: from the end
	DEC	SI
	ADD	DI,CX
	DEC	DI
	STD
OGMOV1:	REP	MOVSB
	CLD
	POP	ES
	POP	DS
	POP	DI
	POP	SI
	POP	CX
	POP	AX
	RET

; OGCLRL: blank from column DH, row DL to the end of the row.
OGCLRL:	PUSH	AX
	PUSH	BX
	PUSH	CX
	PUSH	DX
	PUSH	DI
	PUSH	ES
	CALL	OGCELL
	MOV	DI,AX
	MOV	AL,OSCOLS	; BX = bytes a pixel row
	SUB	AL,DH
	INC	AL
	MUL	OGBPC
	MOV	BX,AX
	CALL	OGTXPT
	MOV	DX,VSEG
	MOV	ES,DX
	MOV	DX,8
	CLD
OGCLR1:	PUSH	DI
	MOV	CX,BX
	REP	STOSB
	POP	DI
	CALL	OGNEXT
	DEC	DX
	JNZ	OGCLR1
	POP	ES
	POP	DI
	POP	DX
	POP	CX
	POP	BX
	POP	AX
	RET

; OGCLS: the whole screen the text background, both banks and the gaps.
OGCLS:	PUSH	AX
	PUSH	CX
	PUSH	DI
	PUSH	ES
	CALL	OGTXPT
	MOV	CX,VSEG
	MOV	ES,CX
	XOR	DI,DI
	MOV	CX,2*BANK
	CLD
	REP	STOSB
	MOV	BYTE PTR OGCSRF,0
	POP	ES
	POP	DI
	POP	CX
	POP	AX
	RET

; OGCSR: CSRDSP in a graphics mode. AL = 1: insert, the lower half of the
; cell; 2: overwrite, an underline, the bottom pixel row; anything else,
; as 0 and LOCATE's 3 in text, none. It is drawn at CSRY, CSRX (no further
; right than LINLEN) by exclusive-or with the text foreground as it is
; now, kept so that drawing it again with the same takes it away
; (OGCOFF). As in text, the BIOS's cursor position follows it, though the
; BIOS draws no cursor in these modes.
OGCSR:	CALL	OGCOFF
	OR	AL,AL
	JZ	OGCSR9
	CMP	AL,2
	JA	OGCSR9
	PUSH	BX
	PUSH	DX
	MOV	OGCSRT,AL
	MOV	DH,CSRX
	MOV	DL,CSRY
	CMP	DH,LINLEN
	JBE	OGCSR1
	MOV	DH,LINLEN
OGCSR1:	MOV	OGCSRP,DX
	CALL	OGTXPT
	MOV	OGCSRM,AH	; the foreground now, kept to take it away
	CALL	OGCXOR
	MOV	BYTE PTR OGCSRF,1
	XCHG	DH,DL		; DH = row, DL = column, from 0
	SUB	DX,0101H
	MOV	AH,2
	XOR	BH,BH
	INT	10H
	POP	DX
	POP	BX
OGCSR9:	RET

; OGCOFF: take the cursor away if it is drawn. The screen routines call it
; before they change the screen.
OGCOFF:	CMP	OGCSRF,0
	JE	OGCOF9
	CALL	OGCXOR
	MOV	BYTE PTR OGCSRF,0
OGCOF9:	RET

; OGCXOR: exclusive-or the cursor of type OGCSRT at OGCSRP, with OGCSRM:
; the same pattern both ways, whatever SETFBC did between.
OGCXOR:	PUSH	AX
	PUSH	BX
	PUSH	CX
	PUSH	DX
	PUSH	DI
	PUSH	ES
	MOV	DX,OGCSRP
	CALL	OGCELL
	MOV	DI,AX
	MOV	CX,7		; the rows above the cursor's
	CMP	OGCSRT,1
	JNE	OGCXR1
	MOV	CX,4
OGCXR1:	CALL	OGNEXT
	LOOP	OGCXR1
	MOV	CX,1
	CMP	OGCSRT,1
	JNE	OGCXR2
	MOV	CX,4
OGCXR2:	MOV	AL,OGCSRM	; the pattern it was drawn with
	MOV	BX,VSEG
	MOV	ES,BX
OGCXR3:	XOR	ES:[DI],AL
	CMP	OGBPC,2
	JNE	OGCXR4
	XOR	ES:[DI+1],AL
OGCXR4:	CALL	OGNEXT
	LOOP	OGCXR3
	POP	ES
	POP	DI
	POP	DX
	POP	CX
	POP	BX
	POP	AX
	RET

CSEG	ENDS

DSEG	SEGMENT PUBLIC 'DATASG'
	EXTRN	CSAVEA:WORD, CSAVEM:BYTE
	EXTRN	CSRX:BYTE, CSRY:BYTE, LINLEN:BYTE, OSCOLS:BYTE
OGADDR	DW	0		; C: address
OGMASK	DB	0		; C: the pixel's bits
OGBPP	DB	0		; bits a pixel; 0: text
OGMAXX	DW	639		; largest X
OGLMSK	DB	80H		; the mask of a byte's leftmost pixel
OGVMAX	DB	1		; largest colour
OGBPC	DB	1		; bytes a character cell is wide
OGATTR	DB	0		; current attribute
OGPAT	DB	0		; and in every pixel of a byte
OGBORD	DB	0		; PAINT's border
OGFG	DB	1		; text foreground in a graphics mode
OGBG	DB	0		; text background
OGFNT0	DW	0,0		; 8x8 font, characters 0-127
OGFNT1	DW	0,0		; and 128-255, or 0:0
OGGLY	DB	8 DUP (0)	; a glyph
OGPATB	DB	8 DUP (0)	; a cell's pixels, as a glyph
OGRDCS	DW	0		; OGRDCH: the cell's offset
OGSRCY	DW	0		; OGSCRL: the source's Y
OGDSTC	DW	0		; and the destination cell
OGPUTA	DB	0		; PUT's action
OGBITS	DW	0		; GET, PUT: bits a row
OGARR	DW	0		; and where in the array
OGCSRF	DB	0		; cursor drawn
OGCSRT	DB	0		; its type
OGCSRP	DW	0		; its column, row
OGCSRM	DB	0		; the pattern it was drawn with
DSEG	ENDS

	END
