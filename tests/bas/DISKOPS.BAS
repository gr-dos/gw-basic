10 ' FILES and RESET, and KILL and NAME's errors. FILES writes each name
20 ' as 8 characters, a dot (or a space if there is no extension) and 3,
30 ' then a space while another still fits in the line (GIODSK.ASM); read
40 ' back from the screen
50 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 900: KEY OFF
100 OPEN "O",#2,"ZA.DAT": PRINT #2,"A": CLOSE #2: OPEN "O",#2,"ZB": CLOSE #2
110 CLS: FILES "Z*.*"
120 T$="": FOR C=1 TO 28: T$=T$+CHR$(SCREEN(1,C)): NEXT: PRINT #1,"[";T$;"]";CSRLIN
130 ' A drive alone lists all of it, so RESULT.TXT is there
140 CLS: FILES "C:": F=0: FOR R=1 TO 3: FOR C=1 TO 66 STEP 13: N$="": FOR I=0 TO 11: N$=N$+CHR$(SCREEN(R,C+I)): NEXT: IF N$="RESULT  .TXT" THEN F=-1
150 NEXT: NEXT: PRINT #1,"RESULT.TXT LISTED";F
160 ' No match: File not found (53)
170 FILES "NONE.*"
200 ' RESET closes every file, writing out what is buffered
210 OPEN "O",#2,"ZC.DAT": PRINT #2,"KEPT": RESET
220 OPEN "A",#1,"RESULT.TXT"
230 PRINT #2,"X"
240 OPEN "I",#2,"ZC.DAT": LINE INPUT #2,A$: CLOSE #2: PRINT #1,A$
300 ' KILL an open file: File already open (55); NAME to a name that
310 ' exists: File already exists (58); KILL of no file (53)
320 OPEN "I",#2,"ZA.DAT": KILL "ZA.DAT"
330 CLOSE #2: NAME "ZA.DAT" AS "ZB"
340 KILL "ZA.DAT": KILL "ZB": KILL "ZC.DAT": KILL "ZA.DAT"
800 CLOSE: SYSTEM
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
