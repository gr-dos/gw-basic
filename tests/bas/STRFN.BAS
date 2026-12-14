10 ' String functions and MID$ as a statement, against values worked out
20 ' by hand. Strings print as they are, between brackets here to show
30 ' their spaces.
40 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 900
100 A$="GW-BASIC"
110 ' LEFT$, RIGHT$, MID$ with and without a length, past the end, and 0
120 PRINT #1,"[";LEFT$(A$,2);"][";RIGHT$(A$,5);"][";MID$(A$,4,3);"][";MID$(A$,4);"][";MID$(A$,7,10);"][";LEFT$(A$,0);"][";MID$(A$,9);"]"
130 ' LEN, + and comparison
140 B$=A$+" 1983": PRINT #1,LEN(A$);LEN(B$);LEN("");B$
150 ' ASC and CHR$: "A" is 65; CHR$(66) is B; ASC("") is Illegal function call
160 PRINT #1,ASC("A");ASC("abc");CHR$(66);CHR$(97)
170 X=ASC("")
180 ' STR$ keeps the sign's space; VAL reads up to the first character
190 ' that cannot be part of a number, skipping blanks, and is 0 for none
200 PRINT #1,"[";STR$(42);"][";STR$(-1.5);"]";VAL("12");VAL(" -3.5E1X");VAL("&H10");VAL("ABC");VAL("1 2")
210 ' HEX$ and OCT$ of 16 bits: -1 is FFFF and 177777; 255 is FF and 377
220 PRINT #1,HEX$(255);" ";HEX$(-1);" ";HEX$(0);" ";OCT$(8);" ";OCT$(-1);" ";OCT$(255)
230 ' SPACE$, STRING$ by count and character or code
240 PRINT #1,"[";SPACE$(3);"][";STRING$(4,"*");"][";STRING$(3,65);"][";STRING$(2,"XY");"]"
250 ' INSTR: from 1, or from a start; 0 if not found; an empty search
260 ' string is found at the start, unless the start is past the end
270 PRINT #1,INSTR("ABCABC","C");INSTR(3,"ABCABC","AB");INSTR("ABC","D");INSTR("ABC","");INSTR(2,"ABC","");INSTR(5,"ABC","A")
280 ' MID$ as a statement replaces in place and never changes the length:
290 ' with a length, at most that many; never past the end
300 C$="ABCDEF": MID$(C$,2)="XY": PRINT #1,C$;
310 C$="ABCDEF": MID$(C$,2,1)="XY": PRINT #1," ";C$;
320 C$="ABCDEF": MID$(C$,5)="12345": PRINT #1," ";C$
330 ' A string of 255 is the longest: one more is String too long (15)
340 D$=STRING$(255,"A"): PRINT #1,LEN(D$)
350 D$=D$+"B"
360 ' Strings against numbers: Type mismatch (13)
370 X=A$
380 ' A negative or zero position: Illegal function call (5)
390 X$=MID$(A$,0)
800 CLOSE: SYSTEM
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
