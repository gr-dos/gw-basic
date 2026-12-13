10 ' The harness smoke test (M1b): a result file, then SYSTEM
20 OPEN "O",#1,"RESULT.TXT"
30 PRINT #1,2+2
40 CLOSE #1
50 SYSTEM
