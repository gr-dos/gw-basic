10 ' Run by CHAIN from PROGFILE: A and B$ are passed, C is not
20 PRINT #1,"PART2";A;B$;C
30 ' CHAIN MERGE adds PART3's lines to these and goes on at 1000; ALL
40 ' passes every variable
50 D=4: CHAIN MERGE "PART3",1000,ALL
60 PRINT #1,"NOT HERE"
2000 PRINT #1,"KEPT FROM PART2": RETURN
