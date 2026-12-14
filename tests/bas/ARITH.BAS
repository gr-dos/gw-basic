10 ' Operators, constants and types, checked against values worked out by
20 ' hand from the language's rules, not from what this build prints. A
30 ' number prints with a space or - before it and a space after it.
40 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 900
100 ' Arithmetic. / is always floating: 10/4 = 2.5. \ truncates both
110 ' operands to integers and the quotient towards 0; MOD's sign is the
120 ' dividend's. ^ before unary minus: -2^2 = -4
130 PRINT #1,1+2;7-10;6*7;10/4;7\2;-7\2;7 MOD 3;-7 MOD 3;2^10;-2^2
140 ' Precedence: ^, unary -, * /, \, MOD, + -: 2+3*4 = 14, 2*3^2 = 18,
150 ' 7\2*2 = 7\4 = 1, 10 MOD 4\2 = 10 MOD 2 = 0, (2+3)*4 = 20
160 PRINT #1,2+3*4;2*3^2;7\2*2;10 MOD 4\2;(2+3)*4
170 ' LET is optional
180 LET A=5: B=A*2: PRINT #1,A;B
200 ' Relations give -1 (true) or 0, on numbers and on strings, which
210 ' compare by character code, a shorter prefix first
220 PRINT #1,1<2;2<1;3=3;3<>3;2<=2;3>=4;"ABC"<"ABD";"AB"<"ABC";"B">"AB";"a"="A"
300 ' Logic is on 16-bit integers, bit by bit. 12 = 1100, 10 = 1010:
310 ' AND 1000 = 8, OR 1110 = 14, XOR 0110 = 6, EQV = NOT XOR = -7,
320 ' IMP = (NOT 12) OR 10 = ...0011 OR 1010 = ...1011 = -5; NOT 0 = -1
330 PRINT #1,12 AND 10;12 OR 10;12 XOR 10;12 EQV 10;12 IMP 10;NOT 0;NOT -1;NOT 5
340 ' Relations below logic: 1<2 AND 3<4 = -1 AND -1 = -1
350 PRINT #1,1<2 AND 3<4;1<2 AND 4<3;1<2 OR 4<3
400 ' Constants: &H and &O (or just &) are 16-bit, so &HFFFF = -1;
410 ' E and D exponents
420 PRINT #1,&HFF;&H7FFF;&HFFFF;&O17;&17;1E3;1.5D2;2.5E-1
500 ' Types. Single precision prints at most 7 digits, double 16. A single
505 ' is scaled to 7 digits in single precision ($FOTNV), then rounded: 1/3
510 ' is .33333334327 (AAAAAB), times 1E7 is 3333333.43, which in single
515 ' (a step of .25 there) is 3333333.5, so .3333334; 1/7, .14285714924,
520 ' is 1428571.5 (step .125), .1428572; 2/3 is 6666666.87, .6666667.
525 ' 1#/3 = .3333333333333333, 2#/3 = .6666666666666667
530 PRINT #1,1/3;1/7;2/3;1#/3;2#/3
535 ' Assigning to an integer rounds, halves away from 0 (CINT, MATH.ASM:
540 ' the magnitude is rounded, then the sign put back): 3, -3, 2
550 A%=2.5: B%=-2.5: C%=2.4: PRINT #1,A%;B%;C%
560 ' Suffixes name different variables: A, A%, A#, A$ are four
570 A=1.5: A#=2.25#: A$="S": PRINT #1,A;A%;A#;A$
580 ' Integer overflow on assignment is error 6; integer + integer that
590 ' leaves the range is done again in single precision (IADD)
600 I%=32767: X=I%+1: PRINT #1,X
610 I%=32768!
620 ' Division by zero: error 11
630 X=1/0
640 ' A single prints in fixed form if that takes at most 7 digits, the
650 ' zeros after the point included ($FOFMT): 9999999 and .001 do;
660 ' 10000000 and 1E-10 do not. Doubles, 16: 123456789 does
670 PRINT #1,9999999!;10000000!;.001;1E-10;123456789#
800 CLOSE: SYSTEM
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
