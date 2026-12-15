10 ' The text screen: CLS, LOCATE, CSRLIN, POS, SCREEN(), COLOR, KEY, WIDTH,
20 ' SCREEN 0 and SCRN:, read back with SCREEN()
30 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 900: KEY OFF
100 ' CLS puts the cursor top left; after LOCATE and a PRINT ending in ;
110 ' the cursor is just after what was printed
120 CLS: PRINT #1,CSRLIN;POS(0);: LOCATE 5,10: PRINT "X";: PRINT #1,CSRLIN;POS(0);CHR$(SCREEN(5,10))
130 ' SCREEN(R,C,1) is the attribute: background * 16 + foreground
140 COLOR 14,1: LOCATE 6,1: PRINT "C";: COLOR 7,0: PRINT #1,SCREEN(6,1,1);SCREEN(5,10,1)
200 ' The key line, row 25: each key its number, 6 characters of its
210 ' label and a blank (FKYFMT, src/oem/OEMSCN.ASM, and KEYDSP); KEY OFF
220 ' clears it
230 KEY 1,"HELLO": KEY ON: GOSUB 700: KEY OFF: PRINT #1,"[";T$;"]";SCREEN(25,2)
240 ' KEY LIST: F, the number, a space and the label, a line each
250 CLS: KEY LIST: R=1: N=9: GOSUB 710: R=10: N=4: GOSUB 710
300 ' WIDTH takes only the mode's width, 80 in SCREEN 0 (docs/oem-
310 ' interface.md): 40 is Illegal function call (5)
320 WIDTH 80: WIDTH 40
330 ' SCRN: is the screen as a file; CONS: too, raw (GIOTBL.ASM)
340 CLS: OPEN "SCRN:" FOR OUTPUT AS #2: PRINT #2,"VIA SCRN";: CLOSE #2: R=1: N=9: GOSUB 710
345 CLS: OPEN "CONS:" FOR OUTPUT AS #2: PRINT #2,"VIA CONS";: CLOSE #2: R=1: N=9: GOSUB 710
350 ' SCREEN 0 is the text mode, already set; 3 is no mode here (5)
360 SCREEN 0: SCREEN 0,0,0: PRINT #1,"SCREEN 0 OK"
370 SCREEN 3
380 ' Off the screen: Illegal function call (5)
390 LOCATE 26,1
400 LOCATE 1,81
410 X=SCREEN(0,1)
420 CLOSE: SYSTEM
700 T$="": FOR C=1 TO 8: T$=T$+CHR$(SCREEN(25,C)): NEXT: RETURN
710 T$="": FOR C=1 TO N: T$=T$+CHR$(SCREEN(R,C)): NEXT: PRINT #1,"[";T$;"]": RETURN
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
