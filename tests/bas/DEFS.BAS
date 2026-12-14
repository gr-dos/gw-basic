10 ' DEFINT, DEFSNG, DEFDBL, DEFSTR and DEF FN. A DEFtype sets the type of
20 ' names by their first letter, unless a suffix says otherwise; I, I%
30 ' and I! are different variables, so after DEFSNG I, I is I! again
40 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 900
100 DEFINT I-K: I=2.6: J=-1.5: PRINT #1,I;J;
110 DEFSTR S: S="TEXT": S!=1.5: PRINT #1,S;S!;
120 ' An expression of integers and singles is single, even into a double:
130 ' 1/3 gives the single .33333334327..., to 16 digits; 1#/3 does not
140 DEFDBL D: D=1/3: E=1#/3: D2=1#/3: PRINT #1,D;D2
150 DEFSNG I: I=2.5: PRINT #1,I;I%
200 ' DEF FN: its arguments are its own, other names are the program's
210 DEF FNA(X)=X*X+Y: Y=1: PRINT #1,FNA(3);X;
220 DEF FNB$(A$,N)=LEFT$(A$,N)+"!": PRINT #1,FNB$("HELLO",2);
230 DEF FNC=Y*2: PRINT #1,FNC;
240 ' It can be defined again; it is evaluated when called
250 Y=5: DEF FNC=Y*3: PRINT #1,FNC
260 ' An undefined function (18); a string for a number (13)
270 PRINT #1,FNZ(1)
280 X=FNA("S")
800 CLOSE: SYSTEM
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
