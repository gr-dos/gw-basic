10 ' The keyboard: INKEY$, INPUT, LINE INPUT, INPUT$, KYBD:, KEY(n) and
20 ' ON KEY, and RANDOMIZE's question. Nobody types, so the test puts its
30 ' keys in the BIOS's keyboard buffer, as the keyboard interrupt would
40 ' (subroutine 600): a word a key, the character then the scan code;
50 ' head at 0040:001A, tail at 001C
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
600 ' Put K$'s characters in the buffer, scan codes 0 (or F1, if K$ is
601 ' CHR$(0)+"F1"). An AT BIOS or later says where the buffer is, at
602 ' 0040:0080 and 0082; the PC and XT BIOS have no such words, and the
603 ' buffer at 001E to 003D, so that is used unless those make sense. It
604 ' holds one key fewer than its words. No room, or a head or tail not on
605 ' a key's word in the buffer: the test says so, and stops
610 DEF SEG=&H40: S=PEEK(&H80)+256*PEEK(&H81): E=PEEK(&H82)+256*PEEK(&H83)
620 IF S<&H1E OR E>&H3FE OR E<S+4 OR ((S OR E) AND 1)=1 THEN S=&H1E: E=&H3E
630 H=PEEK(&H1A)+256*PEEK(&H1B): T=PEEK(&H1C)+256*PEEK(&H1D): KN=LEN(K$): IF K$=CHR$(0)+"F1" THEN KN=1
640 IF H<S OR H>=E OR T<S OR T>=E OR ((H OR T) AND 1)=1 THEN PRINT #1,"HEAD OR TAIL NOT A KEY IN THE BUFFER": CLOSE: SYSTEM
650 IF (E-S)/2-1-((T-H+E-S) MOD (E-S))/2<KN THEN PRINT #1,"NO ROOM FOR";KN;"KEYS": CLOSE: SYSTEM
660 IF K$=CHR$(0)+"F1" THEN KA=0: KC=&H3B: GOSUB 680 ELSE FOR KI=1 TO KN: KA=ASC(MID$(K$,KI,1)): KC=0: GOSUB 680: NEXT
670 POKE &H1C,T AND 255: POKE &H1D,T\256: DEF SEG: RETURN
680 POKE T,KA: POKE T+1,KC: T=T+2: IF T>=E THEN T=S
685 RETURN
690 FOR D=1 TO 50: NEXT: RETURN
800 F=F+1: RETURN
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
