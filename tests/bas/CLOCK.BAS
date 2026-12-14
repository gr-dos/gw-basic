10 ' DATE$ and TIME$, which set and read DOS's clock: DATE$ is MM-DD-YYYY
20 ' and TIME$ HH:MM:SS, with leading zeros
30 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 900
40 ' The date and time are put back at the end (line 800)
50 D0$=DATE$: T0$=TIME$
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
185 ' The day after a date, as line 830 needs if the test runs across
187 ' midnight: in a leap year, in 2100 (not one), in 2000, at a year's end
190 FOR I=1 TO 4: READ D$: GOSUB 750: PRINT #1,D$: NEXT: GOTO 800
195 DATA 02-28-2024,02-28-2100,02-28-2000,12-31-2026
700 S=VAL(LEFT$(T$,2))*3600!+VAL(MID$(T$,4,2))*60+VAL(RIGHT$(T$,2)): RETURN
750 MO=VAL(LEFT$(D$,2)): DA=VAL(MID$(D$,4,2)): YR=VAL(RIGHT$(D$,4)): ML=VAL(MID$("312831303130313130313031",2*MO-1,2))
755 IF MO=2 AND YR MOD 4=0 AND (YR MOD 100<>0 OR YR MOD 400=0) THEN ML=29
760 DA=DA+1: IF DA>ML THEN DA=1: MO=MO+1: IF MO>12 THEN MO=1: YR=YR+1
765 D$=RIGHT$(STR$(100+MO),2)+"-"+RIGHT$(STR$(100+DA),2)+"-"+MID$(STR$(YR),2): RETURN
800 ' Put back the date, and the time moved on by as long as has passed
810 ' since it was set to 09:05:00; what passed before that, under a
820 ' second, is lost. A run across midnight puts back the day after. Then
825 ' check them
830 T$=TIME$: GOSUB 700: E=S-32700: T$=T0$: GOSUB 700: S=S+E: IF S>=86400! THEN S=S-86400!: D$=D0$: GOSUB 750: D0$=D$
840 H=INT(S/3600): M=INT((S-H*3600)/60): S=S-H*3600-M*60: DATE$=D0$
850 T$=RIGHT$(STR$(100+H),2)+":"+RIGHT$(STR$(100+M),2)+":"+RIGHT$(STR$(100+S),2): TIME$=T$: W=S+M*60+H*3600
860 T$=TIME$: GOSUB 700: PRINT #1,"PUT BACK";DATE$=D0$;ABS(S-W)<=1
870 CLOSE: SYSTEM
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
