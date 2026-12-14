10 ' Control flow, against what the language defines. REM and ' are
20 ' comments, to the end of the line, ' after a statement too
30 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 900: KEY OFF ' a comment
40 REM PRINT #1,"NOT RUN": the rest of a REM line is not run
100 ' FOR: the variable passes the limit once, so it ends at 4; STEP of
110 ' .5 and -2; a loop whose limit is already passed is not run at all
120 FOR I=1 TO 3: PRINT #1,I;: NEXT: PRINT #1,I
130 FOR X=1 TO 2 STEP .5: PRINT #1,X;: NEXT X: FOR I=10 TO 5 STEP -2: PRINT #1,I;: NEXT I: PRINT #1,""
140 N=0: FOR I=1 TO 0: N=N+1: NEXT: PRINT #1,"EMPTY";N;I
150 ' Nested, ended by one NEXT naming both
160 FOR I=1 TO 2: FOR J=1 TO 2: PRINT #1,I*10+J;: NEXT J,I: PRINT #1,""
200 ' IF: THEN statements, THEN a line, GOTO a line, ELSE; nested IFs pair
210 ' each ELSE with the nearest IF
220 X=5: IF X>3 THEN PRINT #1,"BIG"; ELSE PRINT #1,"SMALL";
230 IF X<3 THEN PRINT #1," BIG" ELSE PRINT #1," SMALL"
240 IF X=5 THEN 260
250 PRINT #1,"NOT HERE"
260 IF X=5 GOTO 280
270 PRINT #1,"NOR HERE"
280 IF X>0 THEN IF X>10 THEN PRINT #1,"HUGE" ELSE PRINT #1,"MEDIUM" ELSE PRINT #1,"NEGATIVE"
290 IF 0 THEN PRINT #1,"FALSE IS 0" ELSE IF 7 THEN PRINT #1,"ANY OTHER IS TRUE"
300 ' GOSUB and RETURN, nested two deep; GOTO
310 GOSUB 1000: PRINT #1," BACK": GOTO 330
320 PRINT #1,"SKIPPED"
330 ' ON ... GOTO and GOSUB pick the Nth line; 0 or past the list falls
340 ' through to the next statement; a negative index is error 5
350 FOR K=0 TO 3: ON K GOSUB 1100,1110: PRINT #1,K;: NEXT: PRINT #1,""
360 K=2: ON K GOTO 370,380
370 PRINT #1,"ONE"
380 PRINT #1,"TWO"
390 K=-1: ON K GOTO 370
400 ' WHILE and WEND, nested; a WHILE whose condition is false at once
410 ' skips to after its WEND
420 I=0: WHILE I<3: I=I+1: J=0: WHILE J<I: J=J+1: PRINT #1,J;: WEND: WEND: PRINT #1,""
430 WHILE 0: PRINT #1,"NEVER": WEND: PRINT #1,"AFTER WEND"
440 ' Errors: NEXT without FOR (1), RETURN without GOSUB (3), WEND without
450 ' WHILE (30), GOTO a missing line, Undefined line number (8)
460 NEXT Q
470 RETURN
480 WEND
490 GOTO 9999
500 ' TRON shows each line's number in brackets as it starts; TROFF stops
510 ' it. They go to the screen, so read them back from row 1
520 CLS: TRON
530 X=1
540 TROFF
550 T$="": FOR C=1 TO 12: T$=T$+CHR$(SCREEN(1,C)): NEXT: PRINT #1,"[";T$;"]"
800 CLOSE: SYSTEM
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
1000 PRINT #1,"SUB";: GOSUB 1050: PRINT #1," SUB AGAIN";: RETURN
1050 PRINT #1," INNER";: RETURN
1100 PRINT #1,"A";: RETURN
1110 PRINT #1,"B";: RETURN
