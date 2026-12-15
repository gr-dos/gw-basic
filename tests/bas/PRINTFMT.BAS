10 ' PRINT, ?, WRITE, TAB, SPC and WIDTH #, to a file and to the screen.
20 ' ; joins, , moves to the next zone of 14 columns; a number is its
30 ' sign or a space, its digits and a space
40 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 900: KEY OFF
100 PRINT #1,"A","B";: PRINT #1,"C"
110 PRINT #1,1,-2,"X"
120 PRINT #1,"AB" "CD";"EF"
130 ? #1,"QUESTION MARK"
140 PRINT #1,
150 ' TAB(N) goes to column N, counting from 1, or to it on the next line
160 ' if the line is already past it; SPC(N) prints N spaces
170 PRINT #1,"AB";TAB(5);"C";TAB(2);"D"
180 PRINT #1,"AB";SPC(3);"C";SPC(0);"D"
200 ' WRITE: commas between items, strings in quotes, numbers without
210 ' the spaces
220 WRITE #1,1,"A B",-2.5,"",1E+20
230 WRITE #1,
240 ' WIDTH # on a disk file only tells PRINT where lines end (PTRWID): a
250 ' number that does not fit starts a new line; the disk driver, unlike
255 ' the screen's and printer's, never breaks a string
260 WIDTH #1,10
270 PRINT #1,"ABCDEFGHIJKLMNO"
280 PRINT #1,"ABCDEFG";12345
290 WIDTH #1,255
300 ' On the screen, read back with SCREEN(): row 1 from PRINT, row 2
310 ' from WRITE
320 CLS: PRINT "S";TAB(4);-7;: PRINT: WRITE "W",3
330 FOR R=1 TO 2: T$="": FOR C=1 TO 10: T$=T$+CHR$(SCREEN(R,C)): NEXT: PRINT #1,"[";T$;"]": NEXT
800 CLOSE: SYSTEM
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
