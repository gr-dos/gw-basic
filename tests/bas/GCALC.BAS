10 ' Graphics checked against values worked out by hand from the CGA's
20 ' layout, not from what this build draws: video memory bytes after PSET,
30 ' GET's arrays byte by byte with their padding, every PUT action on every
40 ' pair of colours, pixel counts after PAINT and LINE, and CIRCLE's
50 ' symmetry and extremes. The working is in the comments; the result must
60 ' match GCALC.OUT
70 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 800: KEY OFF: DIM A%(10),B%(10),S%(10),T%(10)
100 ' Video memory. SCREEN 1: pixel X of row Y is in byte (Y AND 1)*&H2000 +
110 ' (Y\2)*80 + X\4, bits 7-6 for X MOD 4 = 0 down to 1-0 for 3
120 SCREEN 1
130 PSET (0,0),3: PSET (5,1),2: PSET (4,2),1: PSET (5,2),2: PSET (6,2),3: PSET (319,199),1
140 ' 0: C0; &H2001: 10 in bits 5-4 = 20; 81: 01 10 11 00 = 6C; &H3F3F: 01
150 DEF SEG=&HB800: PRINT #1,HEX$(PEEK(0))+" "+HEX$(PEEK(&H2001))+" "+HEX$(PEEK(81))+" "+HEX$(PEEK(&H3F3F)): DEF SEG
160 ' SCREEN 2: byte (Y AND 1)*&H2000 + (Y\2)*80 + X\8, bit 7 - X MOD 8
170 SCREEN 2
180 PSET (0,0): PSET (9,3): PSET (639,199): PSET (8,0): PSET (15,0)
190 ' 0: 80; &H2051: bit 6 = 40; &H3F3F: 01; 1: bits 7 and 0 = 81
200 DEF SEG=&HB800: PRINT #1,HEX$(PEEK(0))+" "+HEX$(PEEK(&H2051))+" "+HEX$(PEEK(&H3F3F))+" "+HEX$(PEEK(1)): DEF SEG
300 ' GET: bits a row, rows, then each row from a new byte, high bits first
310 SCREEN 1
320 PSET (0,0),1: PSET (1,0),2: PSET (2,0),3: PSET (0,1),3: PSET (2,1),1
330 GET (0,0)-(2,1),A%: V=VARPTR(A%(0))
340 ' 6 bits, 2 rows; 01 10 11 + 00 = 6C; 11 00 01 + 00 = C4
350 PRINT #1,STR$(A%(0))+STR$(A%(1))+" "+HEX$(PEEK(V+4))+" "+HEX$(PEEK(V+5))
360 SCREEN 2
370 PSET (0,0): PSET (2,0): PSET (9,0): PSET (1,1)
380 GET (0,0)-(9,1),B%: V=VARPTR(B%(0))
390 ' 10 bits, 2 rows; 1010000001 + 000000 = A0 40; 0100000000 + 0 = 40 00
400 PRINT #1,STR$(B%(0))+STR$(B%(1))+" "+HEX$(PEEK(V+4))+" "+HEX$(PEEK(V+5))+" "+HEX$(PEEK(V+6))+" "+HEX$(PEEK(V+7))
500 ' PUT: source colours 0 1 2 3 onto rows of each colour D 0 to 3:
510 ' PSET 0123; PRESET 3210; AND 0000 0101 0022 0123;
520 ' OR 0123 1133 2323 3333; XOR 0123 1032 2301 3210
530 SCREEN 1
540 FOR X=0 TO 3: PSET (X,0),X: NEXT: GET (0,0)-(3,0),S%
550 FOR K=0 TO 4: FOR D=0 TO 3: Y=10+K*5+D: LINE (20,Y)-(23,Y),D
560 IF K=0 THEN PUT (20,Y),S%,PSET
570 IF K=1 THEN PUT (20,Y),S%,PRESET
580 IF K=2 THEN PUT (20,Y),S%,AND
590 IF K=3 THEN PUT (20,Y),S%,OR
600 IF K=4 THEN PUT (20,Y),S%,XOR
610 NEXT D: NEXT K
620 FOR K=0 TO 4: R$="": FOR D=0 TO 3: Y=10+K*5+D: R$=R$+" "
630 FOR X=20 TO 23: R$=R$+CHR$(48+POINT(X,Y)): NEXT X: NEXT D: PRINT #1,MID$(R$,2): NEXT K
640 ' SCREEN 2, source 0 1 onto 0 and 1: PSET 01 01; PRESET 10 10; AND 00 01;
650 ' OR 01 11; XOR 01 10
660 SCREEN 2
670 PSET (1,0): GET (0,0)-(1,0),T%
680 FOR K=0 TO 4: R$="": FOR D=0 TO 1: Y=10+K*5+D: LINE (20,Y)-(21,Y),D
690 IF K=0 THEN PUT (20,Y),T%,PSET
700 IF K=1 THEN PUT (20,Y),T%,PRESET
710 IF K=2 THEN PUT (20,Y),T%,AND
720 IF K=3 THEN PUT (20,Y),T%,OR
730 IF K=4 THEN PUT (20,Y),T%,XOR
740 R$=R$+" "+CHR$(48+POINT(20,Y))+CHR$(48+POINT(21,Y)): NEXT D: PRINT #1,MID$(R$,2): NEXT K
750 GOTO 1000
800 PRINT #1,"ERROR"+STR$(ERR)+" IN"+STR$(ERL): RESUME NEXT
1000 ' PAINT. A box 11 by 6 with a border of 3: inside, 9 by 4 = 36 points
1010 ' of 1, 30 of border, none of 0
1020 SCREEN 1
1030 LINE (10,10)-(20,15),3,B: PAINT (15,12),1,3
1040 X0=10: Y0=10: X1=20: Y1=15: GOSUB 1500: PRINT #1,STR$(N(0))+STR$(N(1))+STR$(N(2))+STR$(N(3))
1050 ' A box 11 by 11 with a wall from its top 5 points down the middle,
1060 ' painted from the left of the wall: inside, 9 by 9 = 81, less the wall's
1070 ' 5 = 76 points of 2, reached round the bottom of the wall; 40 on the
1080 ' box, and 5 more of wall below its top, 45 of border
1090 LINE (30,10)-(40,20),3,B: LINE (35,10)-(35,15),3: PAINT (32,12),2,3
1100 X0=30: Y0=10: X1=40: Y1=20: GOSUB 1500: PRINT #1,STR$(N(0))+STR$(N(1))+STR$(N(2))+STR$(N(3))
1110 ' SCREEN 2: a box 18 by 4, across a byte boundary, painted in its own
1120 ' colour: all 72 points 1
1130 SCREEN 2
1140 LINE (100,50)-(117,53),1,B: PAINT (101,51),1
1150 X0=100: Y0=50: X1=117: Y1=53: GOSUB 1500: PRINT #1,STR$(N(0))+STR$(N(1))
1200 ' LINE: 10 points across, 10 down, 6 on a diagonal and none beside it
1210 SCREEN 1
1220 LINE (50,50)-(59,50),1: LINE (50,60)-(50,69),2: LINE (70,50)-(75,55),3
1230 X0=45: Y0=50: X1=65: Y1=50: GOSUB 1500: R$=STR$(N(1))
1240 X0=50: Y0=55: X1=50: Y1=75: GOSUB 1500: R$=R$+STR$(N(2))
1250 X0=70: Y0=50: X1=75: Y1=55: GOSUB 1500: R$=R$+STR$(N(3))+STR$(POINT(71,50))+STR$(POINT(70,51))
1260 PRINT #1,R$
1300 ' CIRCLE: radius 30 across; in SCREEN 1 a pixel is 5/6 as wide as it is
1310 ' high, so 25 up and down. The extremes, and no point but its mirror
1320 ' image across either axis
1330 CLS: CIRCLE (160,100),30,1
1340 PRINT #1,STR$(POINT(190,100))+STR$(POINT(130,100))+STR$(POINT(160,75))+STR$(POINT(160,125))+STR$(POINT(191,100))+STR$(POINT(160,74))
1350 M=0: FOR DY=0 TO 32: FOR DX=0 TO 32: P=POINT(160+DX,100+DY)
1360 IF P<>POINT(160-DX,100+DY) OR P<>POINT(160+DX,100-DY) THEN M=M+1
1370 NEXT DX: NEXT DY: PRINT #1,STR$(M)
1380 CLOSE: SYSTEM
1500 ' N(C) = the points of colour C from (X0,Y0) to (X1,Y1)
1510 FOR C=0 TO 3: N(C)=0: NEXT
1520 FOR Y=Y0 TO Y1: FOR X=X0 TO X1: C=POINT(X,Y): N(C)=N(C)+1: NEXT X: NEXT Y: RETURN
