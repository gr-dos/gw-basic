10 ' ON ERROR GOTO, RESUME in its three forms, ERROR, ERR and ERL. The
20 ' handler at 500 reports the error, then resumes as M says
30 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 500
100 ' ERROR raises any code, even one BASIC does not use; RESUME NEXT
110 ' goes on with the statement after the one in error
120 M=1: ERROR 200: PRINT #1,"RESUMED NEXT"
130 ' RESUME runs the statement in error again: the handler mends D
140 M=2: D=0: X=10/D: PRINT #1,"RETRIED";X
150 ' RESUME line goes there
160 M=3: GOTO 9999
170 PRINT #1,"NOT HERE"
200 ' ERROR outside 1-255 is Illegal function call (5); RESUME outside a
210 ' handler is RESUME without error (20)
220 M=1: ERROR 256
230 RESUME
240 ' ON ERROR GOTO 0 outside a handler turns trapping off; a later ON
250 ' ERROR GOTO turns it on again
260 ON ERROR GOTO 0: ON ERROR GOTO 500: ERROR 7
270 ' An error in the handler's own line numbers: ERL is the line in error
280 GOSUB 700
290 CLOSE: SYSTEM
500 PRINT #1,"ERR";ERR;"ERL";ERL
510 IF M=1 THEN RESUME NEXT
520 IF M=2 THEN D=2: RESUME
530 IF M=3 THEN RESUME 600
540 PRINT #1,"BAD M";M: RESUME NEXT
600 PRINT #1,"AT 600": GOTO 200
700 X=SQR(-1): PRINT #1,"BACK IN SUB": RETURN
