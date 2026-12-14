# Feature matrix

What this build of the 1983 GW-BASIC supports, word by word. The words
are those of upstream's reserved word tables (`IBMRES.ASM`: `RESLST`
and, after an `FE` or `FD` byte, `RESLSX`), and the devices those of
`GIOTBL.ASM`. M3's corpus tests every feature marked **in** or **stub**,
in the test named; M5 turns this into the user's dialect notes.

- **in**: works as on the IBM PC, as far as this build's hardware goes.
- **stub**: the device is not there yet (`src/oem/OEMDEV.ASM`, and
  `LCPY` in `OEMSCN.ASM`). The statement is accepted and answers as
  shown, so a program gets BASIC's own error and can trap it.
- **out**: not in this dialect. A later GW-BASIC's word that this one
  dispatches but cannot be typed, or one it answers with an error.

The tests are in `tests/bas/` (`NAME.BAS`), run by `make run-tests`;
`G*` tests draw and compare screens. DIRECT tests the commands typed at
`Ok`: nobody types while the tests pass, so it types for itself, putting
soft keys in the BIOS's keyboard buffer before it stops. Values in the stub column
come from running this build (error numbers as `ERR` gives them).

`make check-features` checks that each form in a row's first column
(in backticks) is used by that row's tests, outside comments, `DATA`
and strings. A row whose first column is in italics, as *Disk files*,
describes rather than names a form, and its tests show it.

## Statements

| Statement | Status | Test | Notes |
| --- | --- | --- | --- |
| `AUTO` | in | DIRECT | `*` for a line that exists; ends before 65530 |
| `BEEP` | stub | DEVICES | accepted, silent |
| `BLOAD` | in | MEMORY | |
| `BSAVE` | in | MEMORY | |
| `CALL` | in | MEMORY | machine code `POKE`d into memory |
| `CALLS` | in | MEMORY | as `CALL`, segment and offset of each argument |
| `CHAIN` | in | PROGFILE | with `MERGE`, `ALL`, `DELETE` |
| `CIRCLE` | in | GCIRCLE | |
| `CLEAR` | in | MEMORY | |
| `CLOSE` | in | FILEIO | |
| `CLS` | in | TEXTSCR, GTEXT | |
| `COLOR` | in | TEXTSCR, GCOLOR | |
| `COM(n) ON`/`OFF`/`STOP` | stub | DEVICES | accepted; never trapped |
| `COMMON` | in | PROGFILE | |
| `CONT` | in | DIRECT | |
| `DATA` | in | DATAREAD | |
| `DATE$ =` | in | CLOCK | sets DOS's date |
| `DEF FN` | in | DEFS | |
| `DEF SEG` | in | MEMORY | |
| `DEF USR` | in | MEMORY | |
| `DEFINT` `DEFSNG` `DEFDBL` `DEFSTR` | in | DEFS | |
| `DELETE` | in | DIRECT | |
| `DIM` | in | ARRAYS | |
| `DRAW` | in | GDRAW | |
| `EDIT` | in | DIRECT | |
| `END` | in | DIRECT | returns to `Ok` (no `Break in`); `CONT` goes on after it |
| `ERASE` | in | ARRAYS | |
| `ERROR` | in | ERRORS | |
| `FIELD` | in | RANDFILE | |
| `FILES` | in | DISKOPS | |
| `FOR` … `TO` … `STEP`, `NEXT` | in | CONTROL | |
| `GET` (file) | in | RANDFILE | |
| `GET` (graphics) | in | GGETPUT | |
| `GOSUB`, `RETURN` | in | CONTROL | |
| `GOTO` | in | CONTROL | |
| `IF` … `THEN` … `ELSE` | in | CONTROL | |
| `INPUT` | in | KEYBOARD | keys put in the BIOS's buffer by the test |
| `INPUT #` | in | FILEIO | |
| `IOCTL` | out | DEVICES | Advanced Feature (73) |
| `KEY ON`/`OFF`/`LIST`, `KEY n,` | in | TEXTSCR | |
| `KEY(n) ON`/`OFF`/`STOP`, `ON KEY` | in | KEYBOARD | |
| `KILL` | in | FILEIO | |
| `LCOPY` | stub | DEVICES | Illegal function call (5) |
| `LET` | in | ARITH | |
| `LINE` | in | GLINE | |
| `LINE INPUT` | in | KEYBOARD | |
| `LINE INPUT #` | in | FILEIO | |
| `LIST` | in | DIRECT | to the screen or `LIST range,"file"`; it always returns to `Ok`, from a program too |
| `LLIST` | stub | DEVICES | Device Unavailable (68) |
| `LOAD` | in | PROGFILE, DIRECT | `,R` runs it with the files left open; without, it returns to `Ok` |
| `LOCATE` | in | TEXTSCR | |
| `LPRINT`, `LPRINT USING` | stub | DEVICES | Device Unavailable (68) |
| `LSET`, `RSET` | in | RANDFILE | |
| `MERGE` | in | DIRECT | returns to `Ok`; `CHAIN MERGE` is in PROGFILE |
| `MID$ =` | in | STRFN | |
| `MOTOR` | out | DEVICES | no cassette: Device Unavailable (68) |
| `NAME` | in | FILEIO | |
| `NEW` | in | DIRECT | |
| `ON COM` | stub | DEVICES | accepted; never trapped |
| `ON ERROR GOTO`, `RESUME` | in | ERRORS | |
| `ON` … `GOTO`/`GOSUB` | in | CONTROL | |
| `ON PEN`, `PEN ON`/`OFF`/`STOP` | stub | DEVICES | accepted; never trapped |
| `ON STRIG`, `STRIG(n) ON`/`OFF`/`STOP`, `STRIG ON`/`OFF` | stub | DEVICES | accepted; never trapped. `STRIG STOP` is a syntax error |
| `OPEN` | in | FILEIO, RANDFILE | `OPEN "O",#1,"F"` and `OPEN "F" FOR OUTPUT AS #1`; random access is `OPEN "F" AS #1 LEN=n`, without `FOR`: `FOR RANDOM` is a syntax error |
| `OPTION BASE` | in | ARRAYS | |
| `OUT` | in | MEMORY | |
| `PAINT` | in | GPAINT | |
| `PLAY` | stub | DEVICES | accepted, silent; the string is still checked |
| `POKE` | in | MEMORY | |
| `PRESET`, `PSET` | in | GPOINT | |
| `PRINT`, `?` | in | PRINTFMT | |
| `PRINT USING` | in | PRINTUSE | |
| `PRINT #`, `PRINT #n, USING` | in | FILEIO, PRINTUSE | |
| `PUT` (file) | in | RANDFILE | |
| `PUT` (graphics) | in | GGETPUT | |
| `RANDOMIZE` | in | NUMFN | with a seed; without one it asks at the keyboard |
| `READ` | in | DATAREAD | |
| `REM`, `'` | in | CONTROL | |
| `RENUM` | in | DIRECT | |
| `RESET` | in | DISKOPS | |
| `RESTORE` | in | DATAREAD | |
| `RUN` | in | PROGFILE | `RUN line` and `RUN "file",R`; without `,R` each closes the files and turns trapping off |
| `SAVE` | in | PROGFILE, DIRECT | tokenised and `,P` in a program; `,A` is `LIST` to a file, so it returns to `Ok` |
| `SCREEN` | in | GCOLOR, TEXTSCR | |
| `SOUND` | stub | DEVICES | accepted, silent |
| `STOP` | in | DIRECT | then a typed statement and `CONT` |
| `SWAP` | in | ARRAYS | |
| `SYSTEM` | in | SMOKE | every test ends with it |
| `TIME$ =` | in | CLOCK | sets DOS's time |
| `TRON`, `TROFF` | in | CONTROL | the line numbers, read back with `SCREEN()` |
| `WAIT` | in | MEMORY | |
| `WHILE`, `WEND` | in | CONTROL | |
| `WIDTH` | in | TEXTSCR | screen, and `WIDTH "LPT1:"`, `WIDTH #` |
| `WRITE`, `WRITE #` | in | PRINTFMT, FILEIO | |

## Functions and variables

| Function | Status | Test | Notes |
| --- | --- | --- | --- |
| `ABS` `ATN` `COS` `EXP` `FIX` `INT` `LOG` `SGN` `SIN` `SQR` `TAN` | in | NUMFN | |
| `ASC` `CHR$` `HEX$` `INSTR` `LEFT$` `LEN` `MID$` `OCT$` `RIGHT$` `SPACE$` `STR$` `STRING$` `VAL` | in | STRFN | |
| `CDBL` `CINT` `CSNG` | in | NUMFN | |
| `CSRLIN`, `POS` | in | TEXTSCR | |
| `CVI` `CVS` `CVD`, `MKI$` `MKS$` `MKD$` | in | RANDFILE | |
| `DATE$`, `TIME$` | in | CLOCK | |
| `EOF` `LOC` `LOF` | in | FILEIO, RANDFILE | `LOF` in whole 128-byte records |
| `ERL`, `ERR` | in | ERRORS | |
| `FN` | in | DEFS | |
| `FRE` | in | MEMORY | |
| `INKEY$` | in | KEYBOARD | |
| `INP` | in | MEMORY | |
| `INPUT$` | in | KEYBOARD, FILEIO | |
| `LPOS` | stub | DEVICES | 1 |
| `PEEK` | in | MEMORY | |
| `PEN` | stub | DEVICES | 0 |
| `POINT` | in | GPOINT | |
| `RND` | in | NUMFN | |
| `SCREEN()` | in | TEXTSCR | |
| `SPC`, `TAB` | in | PRINTFMT | |
| `STICK` | stub | DEVICES | Illegal function call (5) |
| `STRIG` | stub | DEVICES | 0 |
| `USR` | in | MEMORY | |
| `VARPTR` | in | MEMORY | |

## Operators

| Operator | Status | Test |
| --- | --- | --- |
| `+` `-` `*` `/` `\` `^` `MOD`, unary `-` | in | ARITH |
| `=` `<>` `<` `>` `<=` `>=`, on numbers and strings | in | ARITH |
| `NOT` `AND` `OR` `XOR` `EQV` `IMP` | in | ARITH |
| `+` on strings | in | STRFN |
| `&H`, `&O`, `&`, and the `%` `!` `#` `$` suffixes; `D` and `E` exponents | in | ARITH |

## Devices

| Device | Status | Test | Notes |
| --- | --- | --- | --- |
| *Disk files* | in | FILEIO, RANDFILE, DISKOPS | through FCBs: `d:NAME.EXT`, no paths |
| `KYBD:` | in | KEYBOARD | |
| `CONS:` | in | TEXTSCR | the screen, raw |
| `SCRN:` | in | TEXTSCR | |
| `LPT1:`, `LPT2:`, `LPT3:` | stub | DEVICES | output: Device Unavailable (68) |
| `COM1:`, `COM2:` | stub | DEVICES | `OPEN`: Device Timeout (24) |
| `CAS1:` | out | DEVICES | Bad file name (64) |

## Not in this dialect

Upstream dispatches these later GW-BASIC words (`STMDSX`, `GWSTS.ASM`)
but has no reserved word for them, so they cannot be typed: `TIMER`,
`ERDEV`, `CHDIR`, `MKDIR`, `RMDIR`, `SHELL`, `ENVIRON`, `VIEW`,
`WINDOW`, `PMAP`, `PALETTE`, and the Japanese `KTN`, `JIS`, `KPOS` and
`KLEN`. Each reads as a variable's name, or is a syntax error. Nor are
the event traps `ON TIMER` and `ON PLAY`, or `VARPTR$`, `ERDEV$`,
`IOCTL$`, `ENVIRON$`, `LOCK`/`UNLOCK` or `OPEN` … `SHARED`, and file
names are DOS 1's: no paths.
DEVICES checks that `TIMER` is a variable.
