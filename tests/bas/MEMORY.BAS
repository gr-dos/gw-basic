10 ' Memory and machine code: DEF SEG, PEEK, POKE, VARPTR, CALL, CALLS,
20 ' DEF USR and USR, BSAVE, BLOAD, FRE, INP, OUT, WAIT and CLEAR. Arrays
30 ' move when a new simple variable is made, so every one is made first
40 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 900: KEY OFF
50 P=0: Q=0: I=0: X=0: Y=0: M=0: A%=0: B$="": S$="": H$="": DIM C%(20),D%(20),E%(2),F%(9)
100 ' DEF SEG then POKE and PEEK, in the screen's memory, read back with
110 ' SCREEN(); DEF SEG alone is BASIC's own segment again
120 CLS: DEF SEG=&HB800: POKE 0,ASC("Z"): POKE 2,ASC("Y"): X=PEEK(0): DEF SEG: PRINT #1,CHR$(SCREEN(1,1));CHR$(SCREEN(1,2));X
130 ' VARPTR: an integer is low byte first; a string's descriptor is its
140 ' length, then its address
150 A%=258: P=VARPTR(A%): PRINT #1,PEEK(P);PEEK(P+1);
160 S$="HELLO": P=VARPTR(S$): Q=PEEK(P+1)+256*PEEK(P+2): PRINT #1,PEEK(P);CHR$(PEEK(Q))
200 ' CALL pushes each argument's offset and calls far into the DEF SEG
210 ' segment; the routine pops them. This one doubles its argument:
220 ' PUSH BP / MOV BP,SP / MOV BX,[BP+6] / MOV AX,[BX] / ADD AX,AX /
230 ' MOV [BX],AX / POP BP / RETF 2
240 RESTORE 2000: P=VARPTR(C%(0)): FOR I=0 TO 15: READ B$: POKE P+I,VAL("&H"+B$): NEXT
250 A%=21: CALL P(A%): PRINT #1,"CALL";A%
260 ' CALLS pushes the segment then the offset: LES BX,[BP+6], ES: and
270 ' RETF 4
280 RESTORE 2010: P=VARPTR(D%(0)): FOR I=0 TO 17: READ B$: POKE P+I,VAL("&H"+B$): NEXT
290 A%=50: CALLS P(A%): PRINT #1,"CALLS";A%
300 ' DEF USR sets where USR calls; this routine is a RETF, so USR gives
310 ' back its argument
320 P=VARPTR(E%(0)): POKE P,&HCB: DEF USR0=P: X=USR0(7): DEF USR=P: Y=USR(8): PRINT #1,"USR";X;Y
400 ' BSAVE writes a 7-byte header, FD then the segment, offset and length,
410 ' and the bytes; BLOAD puts them back, here at the same offset
420 FOR I=0 TO 9: F%(I)=I*111: NEXT: P=VARPTR(F%(0)): BSAVE "MEM.BIN",P,20
430 FOR I=0 TO 9: F%(I)=0: NEXT: BLOAD "MEM.BIN",P: PRINT #1,"BLOAD";F%(1);F%(9)
440 OPEN "MEM.BIN" AS #2 LEN=7: FIELD #2,7 AS H$: GET #2,1: PRINT #1,"HEADER";ASC(H$);CVI(MID$(H$,6,2)): CLOSE #2: KILL "MEM.BIN"
500 ' FRE(0) falls by at least the 404 bytes of 101 singles when they are
510 ' made, and by no more than a few more for the array's header
520 X=FRE(0): DIM Z(100): Y=FRE(0): PRINT #1,"FRE";X-Y>=404 AND X-Y<=420;FRE("")>0
600 ' OUT, INP and WAIT on the 8259's interrupt mask, port 21h, as every PC
610 ' has it: mask the timer (bit 0) for a moment, read it back, WAIT for
615 ' the bit (at once, and only if it was read back), and put the mask
616 ' back as it was. A tick meanwhile is latched by the 8259, and comes
617 ' when the mask is back
620 M=INP(&H21): OUT &H21,M OR 1: X=INP(&H21): IF X AND 1 THEN WAIT &H21,1
625 OUT &H21,M: PRINT #1,"PORTS";(X AND 1)=1;INP(&H21)=M
700 ' CLEAR sets variables to 0 or "" and closes every file
710 A%=5: CLEAR: OPEN "A",#1,"RESULT.TXT": PRINT #1,"CLEAR";A%
800 CLOSE: SYSTEM
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
2000 DATA 55,8B,EC,8B,5E,06,8B,07,01,C0,89,07,5D,CA,02,00
2010 DATA 55,8B,EC,C4,5E,06,26,8B,07,01,C0,26,89,07,5D,CA,04,00
