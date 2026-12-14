10 ' The keyboard: INKEY$, INPUT, LINE INPUT, INPUT$, KYBD:, KEY(n) and
20 ' ON KEY, and RANDOMIZE's question. Nobody types, so the test puts its
30 ' keys in the BIOS's buffer (0040:001E, a word a key: the character,
40 ' then the scan code; head at 001A, tail at 001C; 15 at most), as the
50 ' keyboard interrupt would (subroutine 600)
60 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 900: KEY OFF: CR$=CHR$(13): CLS
100 ' INKEY$: a key each time, then "" when there is none
110 K$="AB": GOSUB 600: X$=INKEY$: Y$=INKEY$: Z$=INKEY$: PRINT #1,X$;Y$;"[";Z$;"]"
120 ' INPUT: a number; two strings, a comma between them
130 K$="42"+CR$: GOSUB 600: INPUT N: PRINT #1,N;
140 K$="X,Y Z"+CR$: GOSUB 600: INPUT A$,B$: PRINT #1,"[";A$;"][";B$;"]"
150 ' Not a number: ?Redo from start, and it asks again
160 K$="ABC"+CR$+"7"+CR$: GOSUB 600: INPUT N: PRINT #1,N
170 ' LINE INPUT keeps the commas; INPUT$ takes that many keys and shows
180 ' none; KYBD: is the keyboard as a file
190 K$="A, B"+CR$: GOSUB 600: LINE INPUT L$: PRINT #1,"[";L$;"]";
200 K$="PQR": GOSUB 600: X$=INPUT$(3): PRINT #1,"[";X$;"]";
210 OPEN "KYBD:" FOR INPUT AS #2: K$="KB": GOSUB 600: X$=INPUT$(2,#2): CLOSE #2: PRINT #1,"[";X$;"]"
300 ' ON KEY(1): F1 (scan code 3Bh, character 0) runs line 800 between
310 ' statements, while KEY(1) is ON; with KEY(1) STOP it is kept until
320 ' KEY(1) ON; with KEY(1) OFF it is lost
330 F=0: ON KEY(1) GOSUB 800: KEY(1) ON: K$=CHR$(0)+"F1": GOSUB 610: GOSUB 690: PRINT #1,"ON";F;
340 KEY(1) STOP: GOSUB 610: GOSUB 690: PRINT #1,"STOP";F;: KEY(1) ON: GOSUB 690: PRINT #1,"ON AGAIN";F;
350 KEY(1) OFF: GOSUB 610: GOSUB 690: WHILE INKEY$<>"": WEND: KEY(1) ON: GOSUB 690: PRINT #1,"OFF";F
400 ' RANDOMIZE alone asks for the seed; 5 gives what RANDOMIZE 5 does
410 X=RND(-1): RANDOMIZE 5: A=RND: X=RND(-1): K$="5"+CR$: GOSUB 600: RANDOMIZE: B=RND: PRINT #1,"SEED";A=B
500 CLOSE: SYSTEM
600 ' Put K$'s characters in the buffer, scan codes 0
610 DEF SEG=&H40: S=PEEK(&H80): E=PEEK(&H82): T=PEEK(&H1C)
620 IF K$=CHR$(0)+"F1" THEN POKE T,0: POKE T+1,&H3B: T=T+2: IF T>=E THEN T=S
630 IF K$=CHR$(0)+"F1" THEN 660
640 FOR I=1 TO LEN(K$): POKE T,ASC(MID$(K$,I,1)): POKE T+1,0: T=T+2: IF T>=E THEN T=S
650 NEXT
660 POKE &H1C,T: DEF SEG: RETURN
690 FOR D=1 TO 50: NEXT: RETURN
800 F=F+1: RETURN
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
