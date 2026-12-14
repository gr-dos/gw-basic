10 ' PRINT USING and PRINT # USING, field by field. A # field is right
20 ' aligned and rounded, halves up; a minus sign takes a digit position;
30 ' a number too wide for its field prints whole, after a %
40 OPEN "O",#1,"RESULT.TXT": ON ERROR GOTO 900
100 PRINT #1,USING "##.##";3.14159;-3.14159;123.456
110 ' + prints the sign, either one; a - at the end prints a minus after a
120 ' negative number and a space after any other
130 PRINT #1,USING "+##.##";3.1;-3.1
140 PRINT #1,USING "##.##-";-3.1;3.1
150 ' ** fills with asterisks, $$ floats a dollar, **$ does both; each of
160 ' them is two or three of the field's positions
170 PRINT #1,USING "**##.##";3.1: PRINT #1,USING "$$##.##";3.1: PRINT #1,USING "**$##.##";3.1
180 ' A comma before the point puts one between each three digits
190 PRINT #1,USING "#,###.##";1234.5
200 ' ^^^^ is an exponent; one position stays for the sign
210 PRINT #1,USING "##.##^^^^";1234.5
220 ' Strings: ! the first character, \ \ as many as the backslashes and
230 ' the spaces between them, & all of it; _ makes the next character
240 ' literal; other characters print as they are
250 PRINT #1,USING "!:\  \:&";"HELLO";"HELLO";"HI"
260 PRINT #1,USING "_#_##";5
270 ' The format is used again for each further value
280 PRINT #1,USING "##";1;2;3
290 PRINT #1,USING "X=##.#";2.25
300 ' No field for the value: Illegal function call (5), once the format's
305 ' text has been printed in looking for one; a string for a number
310 ' field: Type mismatch (13)
320 PRINT #1,USING "ABC";1
330 PRINT #1,USING "##";"S"
340 ' PRINT USING to the screen, read back with SCREEN()
350 CLS: PRINT USING "##.##";3.14159;: T$="": FOR C=1 TO 5: T$=T$+CHR$(SCREEN(1,C)): NEXT: PRINT #1,"[";T$;"]"
800 CLOSE: SYSTEM
900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
