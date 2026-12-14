3000 ON ERROR GOTO 3900: PRINT #1,"PART4";D
3010 ' Line 1000 went with DELETE: Undefined line number (8)
3020 GOSUB 1000
3030 ' RUN line sets every variable to 0, closes the files and turns
3040 ' trapping off (CLEARC, BIMISC.ASM), and goes on from there
3045 X=5: RUN 3500
3050 PRINT #1,"NOT HERE"
3500 OPEN "A",#1,"RESULT.TXT": PRINT #1,"RUN 3500";X;D
3510 ' RUN and LOAD with ,R leave the files open
3520 RUN "PART5",R
3900 PRINT #1,"ERROR";ERR;"IN";ERL: RESUME NEXT
