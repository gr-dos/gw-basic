1 REM L
10 ' Direct mode: commands typed at Ok. Nobody types in an unattended test,
20 ' so the program types for itself: it sets soft keys (KEY n, at most 15
30 ' characters, a CR at the end entering the line), puts their keys in
40 ' the BIOS's buffer (subroutine 700), and STOPs; BASIC reads them at the
50 ' Ok prompt as if typed. The last key is GOTO the next stage, which
60 ' writes the screen to RESULT.TXT (subroutine 800). Entering or deleting
70 ' a line clears the variables and closes the files (FINI and RUNC,
80 ' GWMAIN.ASM), so each stage starts afresh. BASIC prints character 255
90 ' after Ok and an error or Break message, marking the line as not input
95 ' (REDDY, GWDATA.ASM; GWMAIN.ASM:573; CTLNDL, SCNDRV.ASM): written as ~
100 KEY OFF: OPEN "O",#1,"RESULT.TXT": CLOSE #1: C$=CHR$(13)
110 ' DELETE prints Ok itself; a line number alone deletes that line, and
115 ' one that does not exist is Undefined line number
120 KEY 1,"LIST 1000-1010"+C$: KEY 2,"DELETE 1010"+C$: KEY 3,"LIST 1000-"+C$: KEY 4,"7777"+C$: KEY 5,"GOTO 200"+C$
130 CLS: K$="12345": GOSUB 700: STOP
200 R1=1: R2=16: GOSUB 800: C$=CHR$(13)
210 ' RENUM new,old (by 10) changes GOTO 1000 too; EDIT shows the line, End
215 ' goes to its end, and CR enters it; CONT after an edit is error 17
220 KEY 1,"RENUM 2000,1000": KEY 2,"LIST 2000-"+C$: KEY 3,"EDIT 2000"+C$: KEY 4," X"+C$: KEY 5,"LIST 2000"+C$: KEY 6,"CONT"+C$: KEY 7,"GOTO 300"+C$
230 CLS: K$="1C23E4567": GOSUB 700: STOP
300 R1=1: R2=17: GOSUB 800: C$=CHR$(13)
310 ' A statement typed after STOP, then CONT, which goes on with X kept
320 X=1: KEY 1,"X=X+1"+C$: KEY 2,"CONT"+C$: CLS: K$="12": GOSUB 700: STOP
330 R1=1: R2=5: GOSUB 800: OPEN "A",#1,"RESULT.TXT": PRINT #1,"CONT";X: CLOSE #1
340 ' END returns to Ok without Break in, and CONT goes on after it too
350 X=5: KEY 1,"X=X*2"+C$: CLS: K$="12": GOSUB 700: END
360 R1=1: R2=4: GOSUB 800: OPEN "A",#1,"RESULT.TXT": PRINT #1,"END";X: CLOSE #1: C$=CHR$(13)
370 ' AUTO numbers the lines; * marks one that exists, which an empty line
375 ' keeps; it stops when the next number would be 65530 or more
380 KEY 1,"65510 REM OLD"+C$: KEY 2,"AUTO 65500,10"+C$: KEY 3,"REM A"+C$: KEY 4,"REM C"+C$: KEY 5,"LIST 65500-"+C$: KEY 6,"GOTO 400"+C$
390 CLS: K$="123C456": GOSUB 700: STOP
400 R1=1: R2=13: GOSUB 800: C$=CHR$(13): Q$=CHR$(34)
410 ' LIST to a file, SAVE ,A, NEW, LOAD and MERGE (DIRECT/M.BAS)
420 KEY 1,"LIST 1,"+Q$+"L.T"+Q$+C$: KEY 2,"SAVE "+Q$+"D1"+Q$+",A"+C$: KEY 3,"NEW"+C$: KEY 4,"LIST"+C$: KEY 5,"LOAD "+Q$+"D1"+Q$+C$: KEY 6,"MERGE "+Q$+"M"+Q$+C$
430 KEY 7,"LIST 2010-2500"+C$: KEY 8,"GOTO 500"+C$
440 CLS: K$="12345678": GOSUB 700: STOP
500 R1=1: R2=19: GOSUB 800: OPEN "A",#1,"RESULT.TXT"
510 OPEN "I",#2,"L.T": LINE INPUT #2,L$: PRINT #1,"[";L$;"]";: CLOSE #2: KILL "L.T"
520 OPEN "I",#2,"D1.BAS": LINE INPUT #2,L$: PRINT #1,"[";L$;"]": CLOSE #2: KILL "D1.BAS"
530 CLOSE: SYSTEM
700 ' Put K$'s keys in the BIOS's buffer: 1-9 and 0 are F1-F10, E is End,
705 ' C is a CR
706 ' The buffer is where 0040:0080 and 0082 say, if they make sense (an AT
707 ' BIOS or later); else 001E to 003D, as the PC and XT BIOS have it. No
708 ' room, or a head or tail not on a key's word in it: the test says so,
709 ' and stops
710 DEF SEG=&H40: S=PEEK(&H80)+256*PEEK(&H81): E=PEEK(&H82)+256*PEEK(&H83)
715 IF S<&H1E OR E>&H3FE OR E<S+4 OR ((S OR E) AND 1)=1 THEN S=&H1E: E=&H3E
720 H=PEEK(&H1A)+256*PEEK(&H1B): T=PEEK(&H1C)+256*PEEK(&H1D): R$=""
725 IF H<S OR H>=E OR T<S OR T>=E OR ((H OR T) AND 1)=1 THEN R$="HEAD OR TAIL NOT A KEY IN THE BUFFER" ELSE IF (E-S)/2-1-((T-H+E-S) MOD (E-S))/2<LEN(K$) THEN R$="NO ROOM FOR"+STR$(LEN(K$))+" KEYS"
730 IF R$<>"" THEN DEF SEG: OPEN "A",#1,"RESULT.TXT": PRINT #1,R$: CLOSE: SYSTEM
735 FOR I=1 TO LEN(K$): K=ASC(MID$(K$,I,1)): A=0: C=&H3A+K-48
740 IF K=48 THEN C=&H44
745 IF K=69 THEN C=&H4F
750 IF K=67 THEN A=13: C=&H1C
755 POKE T,A: POKE T+1,C: T=T+2: IF T>=E THEN T=S
760 NEXT: POKE &H1C,T AND 255: POKE &H1D,T\256: DEF SEG: RETURN
800 ' Write rows R1 to R2 of the screen, without trailing blanks
810 OPEN "A",#1,"RESULT.TXT": FOR R=R1 TO R2: T$="": FOR C=1 TO 40: K=SCREEN(R,C): IF K=255 THEN K=126
820 T$=T$+CHR$(K): NEXT
830 IF RIGHT$(T$,1)=" " THEN T$=LEFT$(T$,LEN(T$)-1): GOTO 830
840 PRINT #1,T$: NEXT: CLOSE #1: RETURN
1000 REM ONE
1010 REM TWO
1020 GOTO 1000
