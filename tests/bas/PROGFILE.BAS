10 ' SAVE, CHAIN, COMMON, CHAIN MERGE with ALL and DELETE, RUN line, and
20 ' RUN and LOAD with R, and running tokenised and protected programs,
25 ' through the programs in PROGFILE/: PART2 to PART6, PTOK and PPROT, each
30 ' run by the one before. Files stay open throughout
40 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 900
100 ' A tokenised SAVE begins with FF; a protected one, ,P, with FE. SAVE
110 ' ,A is LIST to a file (DSKCOM.ASM), which ends the program, so the
120 ' typed test has it. The tokenised and protected programs PART6 runs
125 ' were made by hand (PROGFILE.pl), not saved by this build
130 SAVE "SELFT": SAVE "SELFP",P: F$="SELFT.BAS": GOSUB 700: F$="SELFP.BAS": GOSUB 700: PRINT #1,""
140 ' COMMON passes A and B$ to the program CHAIN runs; C is not passed
150 COMMON A,B$: A=7: B$="X": C=9: CHAIN "PART2"
160 PRINT #1,"NOT HERE"
700 OPEN F$ AS #2 LEN=1: FIELD #2,1 AS B1$: GET #2,1: PRINT #1,HEX$(ASC(B1$));" ";: CLOSE #2: RETURN
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
