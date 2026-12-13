10 ' A fixture, tests/bas/FIXTURE/INPUT.TXT, is in the test's directory
20 OPEN "I",#2,"INPUT.TXT"
30 LINE INPUT #2,A$
40 CLOSE #2
50 OPEN "O",#1,"RESULT.TXT"
60 PRINT #1,A$
70 CLOSE #1
80 SYSTEM
