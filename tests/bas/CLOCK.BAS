10 ' DATE$ and TIME$, which set and read DOS's clock: DATE$ is MM-DD-YYYY
20 ' and TIME$ HH:MM:SS, with leading zeros
30 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 900
100 DATE$="12-25-2026": PRINT #1,DATE$
110 DATE$="07-04-1999": PRINT #1,DATE$
120 ' DOS keeps the time in BIOS ticks and converts both ways rounding
125 ' down (MSCLOCK.ASM, as in MS-DOS 3.3 and 4.0), so a time read back at
127 ' once may be a hundredth less, 13:44:59.99 for 13:45:00: compare in
128 ' seconds, to within one
130 TIME$="13:45:30": T$=TIME$: GOSUB 700: PRINT #1,LEN(T$);MID$(T$,3,1);MID$(T$,6,1);ABS(S-49530)<=1
140 TIME$="09:05": T$=TIME$: GOSUB 700: PRINT #1,ABS(S-32700)<=1
150 ' A month, day or hour out of range: Illegal function call (5)
160 DATE$="13-01-2026"
170 DATE$="02-30-2026"
180 TIME$="24:00:00"
190 GOTO 800
700 S=VAL(LEFT$(T$,2))*3600!+VAL(MID$(T$,4,2))*60+VAL(RIGHT$(T$,2)): RETURN
800 CLOSE: SYSTEM
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
