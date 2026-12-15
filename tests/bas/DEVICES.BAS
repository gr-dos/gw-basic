10 ' The devices this build does not have yet (docs/features.md, "stub"),
20 ' and what is not in this dialect ("out"). Each stub answers as
30 ' src/oem/OEMDEV.ASM says: no printer, no COM port, no pen, joystick
40 ' or cassette; sound is accepted and not played
50 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 900
100 ' Printer: LPOS is 1, nothing having been printed; WIDTH for it is
110 ' kept; output is Device Unavailable (68). LIST and LLIST set the
112 ' line to 65535, direct mode, before listing (LIST4, GWLIST.ASM), so
114 ' that is ERL for an error in LLIST
115 PRINT #1,"LPOS";LPOS(0): WIDTH "LPT1:",80: WIDTH LPRINT 132: PRINT #1,"WIDTH LPT1 OK"
120 LPRINT "X"
130 LPRINT USING "##";1
140 LLIST
150 OPEN "LPT1:" FOR OUTPUT AS #2: PRINT #2,"X": CLOSE #2
155 OPEN "LPT2:" FOR OUTPUT AS #2: PRINT #2,"X": CLOSE #2
160 OPEN "LPT3:" FOR OUTPUT AS #2: PRINT #2,"X": CLOSE #2
170 ' LCOPY: Illegal function call (5)
180 LCOPY
200 ' COM: OPEN is Device Timeout (24); trapping is accepted and never
210 ' fires
220 OPEN "COM1:" AS #2
225 OPEN "COM2:" AS #2
230 ON COM(1) GOSUB 1000: COM(1) ON: COM(1) STOP: COM(1) OFF: PRINT #1,"COM TRAPS OK"
300 ' Pen: PEN(0) is 0, never used; trapping accepted. Joystick: STICK
310 ' is Illegal function call (5), STRIG 0, never pressed
320 PRINT #1,"PEN";PEN(0);PEN(3): ON PEN GOSUB 1000: PEN ON: PEN STOP: PEN OFF
330 X=STICK(0)
340 PRINT #1,"STRIG";STRIG(0);STRIG(1): ON STRIG(0) GOSUB 1000: STRIG(0) ON: STRIG ON: STRIG(0) STOP: STRIG(0) OFF: STRIG OFF
350 ' STRIG alone takes only ON or OFF (STRIGS, GWSTS.ASM): STRIG STOP is a
355 ' Syntax error (2)
360 STRIG STOP
400 ' Sound: BEEP, SOUND and PLAY run, silently; PLAY still checks its
410 ' string, and SOUND its frequency (37 to 32767): Illegal function
420 ' call (5)
430 BEEP: SOUND 440,2: PLAY "T120 O3 L8 C D E P8 MB ML C#4": PRINT #1,"SOUND OK"
440 PLAY "Q"
450 SOUND 20,1
500 ' Cassette: MOTOR is Device Unavailable (68), CAS1: a Bad file name (64)
510 MOTOR 1
520 OPEN "CAS1:" FOR INPUT AS #2
600 ' IOCTL is an Advanced Feature (73); TIMER and later GW-BASIC's other
610 ' words are no reserved words here, so they are variables
620 IOCTL #1,"X"
630 TIMER=5: ERDEV=6: SHELL=7: PRINT #1,"TIMER";TIMER;ERDEV;SHELL
800 CLOSE: SYSTEM
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
1000 RETURN
