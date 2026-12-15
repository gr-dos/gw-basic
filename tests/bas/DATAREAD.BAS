10 ' DATA, READ and RESTORE. An unquoted item loses its leading and
20 ' trailing blanks and ends at a comma; a quoted one keeps both; an empty
30 ' item reads as 0 or ""; a number can be read as a string
40 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 900
100 READ A,B,C$,D$,E: PRINT #1,A;B;"[";C$;"][";D$;"]";E
110 READ F$,G$: PRINT #1,"[";F$;"][";G$;"]"
120 RESTORE: READ A,A$: PRINT #1,A;"[";A$;"]"
130 RESTORE 610: READ A$,X: PRINT #1,"[";A$;"]";X
140 ' A word read into a number is a Syntax error (2), in the DATA line
150 ON ERROR GOTO 950: READ Y
160 ON ERROR GOTO 900
170 ' Past the last item: Out of DATA (4), in the READ's line
180 RESTORE 630: READ A$,B$
190 PRINT #1,"[";A$;"]"
200 CLOSE: SYSTEM
600 DATA 1, 2.5,"A,B",  HELLO WORLD  ,-3
610 DATA "  SPACES  ",
620 DATA ONE
630 DATA WORD
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
950 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME 160
