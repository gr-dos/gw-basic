10 ' Numeric functions, against values worked out by hand. Transcendental
20 ' results are checked to 4 or 5 places, rounded by INT(X*10^N+.5), far
30 ' enough from a half that single precision cannot move them.
40 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 900
100 ' INT is the floor, FIX truncates, CINT rounds halves away from 0
110 PRINT #1,INT(2.7);INT(-2.5);INT(-3);FIX(2.7);FIX(-2.5);CINT(2.5);CINT(-2.5);CINT(2.49)
120 PRINT #1,ABS(-3.5);ABS(0);SGN(-3);SGN(0);SGN(5)
130 ' CINT outside -32768..32767: Overflow (6)
140 X=CINT(40000)
150 ' CSNG rounds a double to single: 1#/3 becomes 1/3, printed .3333334
160 ' (see ARITH); CDBL of the single .1 shows its binary value,
170 ' .100000001490116119..., to 16 digits
180 PRINT #1,CSNG(1#/3);CDBL(1.5);CDBL(.1)
200 ' At 0 each is exact: SIN 0, COS 1, TAN 0, ATN 0, EXP 1, LOG(1) 0, SQR 0
210 PRINT #1,SIN(0);COS(0);TAN(0);ATN(0);EXP(0);LOG(1);SQR(0)
220 ' SQR of a square: 4, 12; then to 5 places: SQR(2) 1.41421356 -> 141421,
230 ' EXP(1) 2.71828183 -> 271828, 4*ATN(1) 3.14159265 -> 314159; LOG(10)
240 ' 2.30258509 to 4 places, 23026: to 5, 230259.009 is too near
250 PRINT #1,SQR(16);SQR(144);INT(SQR(2)*1E5+.5);INT(EXP(1)*1E5+.5);INT(4*ATN(1)*1E5+.5);INT(LOG(10)*1E4+.5)
260 ' To 4 places: SIN(.5) .47942554 -> 4794, COS(.5) .87758256 -> 8776,
270 ' TAN(.5) .54630249 -> 5463, SIN(-1) -.84147098 -> -8415 (INT of -8414.2)
280 PRINT #1,INT(SIN(.5)*1E4+.5);INT(COS(.5)*1E4+.5);INT(TAN(.5)*1E4+.5);INT(SIN(-1)*1E4+.5)
290 ' LOG(0), LOG(-1) and SQR(-1): Illegal function call (5)
300 X=LOG(0)
310 X=LOG(-1)
320 X=SQR(-1)
400 ' RND: below 1 and not below 0; RND(0) repeats the last; a negative
410 ' argument starts a sequence again, so RND(-3) twice gives the same
420 ' number, and so do the numbers after it. RANDOMIZE puts its seed in
430 ' only part of the state (RNDX+1, GWMAIN.ASM), so the same seed repeats
435 ' a sequence only from the same state: after RND(-1), 7 twice does,
437 ' and 8 does not
440 OK=-1: FOR I=1 TO 100: R=RND: IF R<0 OR R>=1 THEN OK=0
450 NEXT: PRINT #1,OK;RND(0)=R
460 A=RND(-3): B=RND: C=RND(-3): D=RND: PRINT #1,A=C;B=D;A=B
470 X=RND(-1): RANDOMIZE 7: A=RND: B=RND: X=RND(-1): RANDOMIZE 7: C=RND: D=RND: PRINT #1,A=C;B=D;A=B
480 X=RND(-1): RANDOMIZE 8: C=RND: PRINT #1,A=C
800 CLOSE: SYSTEM
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
