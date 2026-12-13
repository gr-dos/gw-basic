10 ' SYSTEM must close, and so flush, a file left open: 100 lines, 992
20 ' bytes, more than GW-BASIC's file buffer and more than one sector
30 OPEN "O",#1,"RESULT.TXT"
40 FOR I=1 TO 100
50 PRINT #1,"LINE";I
60 NEXT I
70 SYSTEM
