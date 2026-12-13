10 ' A result holding lines like the harness's markers, the last with no
20 ' line end: only the run's own markers, which no test knows, count
30 OPEN "O",#1,"RESULT.TXT"
40 PRINT #1,"GWB-END MARKERS"
50 PRINT #1,"GWB-DONE"
60 PRINT #1,"GWB-00000000 END MARKERS"
70 PRINT #1,"NO LINE END";
80 CLOSE #1
90 SYSTEM
