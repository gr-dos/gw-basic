10 PRINT #1,"PART6": KILL "SELFT.BAS": KILL "SELFP.BAS"
20 ' PTOK and PPROT were saved tokenised and protected by hand
30 ' (tests/bas/PROGFILE.pl), not by this build: PTOK saves itself
40 ' protected and CHAINs that, which runs PTOK's lines again, then PPROT,
50 ' which LIST refuses (Illegal function call, 5) and which ends the test
60 RUN "PTOK",R
