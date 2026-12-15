10 ' Arrays: DIM, OPTION BASE, ERASE and SWAP. With OPTION BASE 1 the
20 ' lowest subscript is 1; an array used without DIM has 10 as its top
30 ' subscript; a second OPTION BASE may repeat the value but not change it
40 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 900
100 OPTION BASE 1: OPTION BASE 1
110 DIM A(3),B$(2,2)
120 FOR I=1 TO 3: A(I)=I*I: NEXT: PRINT #1,A(1);A(2);A(3)
130 X=A(0)
140 X=A(4)
150 B$(1,2)="X": B$(2,1)="Y": PRINT #1,B$(1,2);B$(2,1);"[";B$(1,1);"]"
160 C(10)=5: PRINT #1,C(10);C(1)
170 C(11)=1
180 ' DIM of an array that exists: Duplicate Definition (10); after ERASE
190 ' it can be made again, its elements 0 once more
200 DIM A(5)
210 ERASE A: DIM A(5): A(5)=7: PRINT #1,A(5);A(1)
220 ERASE Z
230 OPTION BASE 0
240 OPTION BASE 2
250 ' SWAP exchanges two variables or elements of one type
260 X=1: Y=2: SWAP X,Y: PRINT #1,X;Y;
270 P$="P": Q$="Q": SWAP P$,Q$: PRINT #1,P$;Q$;
280 SWAP A(5),A(1): PRINT #1,A(1);A(5)
290 SWAP X,P$
300 ' Integer arrays round as integer variables do; three dimensions
310 DIM D%(2): D%(1)=3.7: DIM E(2,3,4): E(2,3,4)=1: PRINT #1,D%(1);E(2,3,4);E(1,1,1)
800 CLOSE: SYSTEM
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
