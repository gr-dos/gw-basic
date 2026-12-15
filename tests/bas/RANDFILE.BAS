10 ' Random files: OPEN in both forms, FIELD, LSET, RSET, PUT, GET, LOC,
20 ' LOF, and MKI$, MKS$, MKD$, CVI, CVS and CVD. Numbers are stored as
30 ' the bytes BASIC keeps them in: integers low byte first, singles and
40 ' doubles in Microsoft's binary format, the exponent last (1 is
50 ' 00 00 00 81, -1 00 00 80 81)
60 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 900
100 OPEN "R",#2,"RAND.DAT",16
110 FIELD #2,2 AS I$,4 AS S$,8 AS D$,2 AS T$
120 FOR R=1 TO 3: LSET I$=MKI$(R*100): LSET S$=MKS$(R/4): LSET D$=MKD$(R/3#): LSET T$=CHR$(64+R): PUT #2,R: NEXT
130 LSET I$=MKI$(-2): RSET T$="Z": PUT #2,10
140 PRINT #1,"LOC";LOC(2)
150 CLOSE #2
160 ' LOF is the file's size. Upstream writes random files in 128-byte
170 ' sectors (DATPSC, GIODSK.ASM), and record 10 of 16 bytes ends at
180 ' byte 160, in the second sector: 256
185 ' Without FOR, OPEN opens for random access: FOR RANDOM is later
187 ' GW-BASIC's, and a Syntax error here (RANDOM is no reserved word)
188 OPEN "RAND.DAT" FOR RANDOM AS #2 LEN=16
190 OPEN "RAND.DAT" AS #2 LEN=16
200 FIELD #2,2 AS I$,4 AS S$,8 AS D$,2 AS T$
210 PRINT #1,"LOF";LOF(2)
220 GET #2,2: PRINT #1,CVI(I$);CVS(S$);CVD(D$);"[";T$;"]"
230 ' GET without a number reads the next record
240 GET #2: PRINT #1,CVI(I$);LOC(2)
250 GET #2,10: PRINT #1,CVI(I$);"[";T$;"]"
260 ' The bytes
270 PRINT #1,ASC(MKI$(258));ASC(RIGHT$(MKI$(258),1));
280 A$=MKS$(1): GOSUB 700: A$=MKS$(-1): GOSUB 700: A$=MKD$(1): GOSUB 700: PRINT #1,""
290 ' LSET and RSET drop what does not fit from the right
300 LSET T$="LONG": PRINT #1,"[";T$;"]";: RSET T$="LONG": PRINT #1,"[";T$;"]"
310 ' CVI of too short a string (5), record 0 (63), more fields than the
320 ' record holds (50)
330 X=CVI("A")
340 GET #2,0
350 FIELD #2,20 AS X$
360 CLOSE #2: KILL "RAND.DAT"
370 CLOSE: SYSTEM
700 FOR I=1 TO LEN(A$): PRINT #1,HEX$(ASC(MID$(A$,I,1)));" ";: NEXT: PRINT #1,"/ ";: RETURN
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
