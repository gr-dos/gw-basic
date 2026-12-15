# GW-BASIC Initial Implementation — Design

2026-11-18 · Draft for review ([tracking issue #1](https://github.com/gr-dos/gw-basic/issues/1))

## Background

We are not writing a new interpreter. [Issue #1](https://github.com/gr-dos/gw-basic/issues/1) asks us to build Microsoft's 1983 GW-BASIC assembly source into a reproducible, license-compliant 8086 `GWBASIC.EXE`. That executable ships in GR-DOS's full hard-disk/CF distribution, not the frozen 360 KB boot floppy.

- **This repo** (`gr-dos/gw-basic`) holds the vendored source, provenance and the M0 analysis tools.
- **Upstream source:** [microsoft/GW-BASIC](https://github.com/microsoft/GW-BASIC) is MIT, archived, and read-only. It has 35 `.ASM` files (34 modules), 3 `.H` files and 2 extensionless include files (`GIO86U`, `MSDOSU`) but, in its own words, "no build scripts, makefiles, or tools". Some OEM-specific routines are also missing.
- **Prior art:** [TK Chia's restoration](https://codeberg.org/tkchia/GW-BASIC) builds with JWasm, JWlink, AWK and GNU Make, producing `GWBASIC.EXE` and `GWBASICA.EXE`. It rewrote the missing OEM layer (`OEM.ASM`, `OEMEV.ASM`, `OEMSND.ASM`) "mainly from scratch". Its latest release is 20261005, described as "mostly working". Serial I/O is still stubbed, and light pen, joystick and printer are untested.
- **GR-DOS precedent:** [gr-dos/gr-dos](https://github.com/gr-dos/gr-dos) already proved the approach we want to reuse. Its M1 milestone was a MASM 5.10 reference build under DOSBox-X. M2 was a Linux build with pinned, patched JWasm v2.20 and `wlink` that matches M1 byte for byte ([m2-jwasm.md](https://github.com/gr-dos/gr-dos/blob/main/docs/m2-jwasm.md)).

## Goals and non-goals

Success is one MIT-clean `GWBASIC.EXE` that anyone can rebuild bit for bit on Linux and that runs under GR-DOS on an 8088.

**Goals**

1. Vendor Microsoft's source unmodified, pinned to upstream commit `edf82c2`, as a plain copy with its commit and tree hashes, its MIT notice and a provenance record in the style of GR-DOS `docs/provenance.md`.
2. Supply the missing OEM layer (IBM PC screen, keyboard, sound, graphics and device glue) as independently written, separately licensed, clearly attributed files.
3. Build with GR-DOS's pinned JWasm v2.20 plus its patches and Open Watcom `wlink`. The build must be deterministic, checked by a committed sha256 manifest.
4. Use 8086/8088 instructions only: checked statically at build time, then confirmed by a run on a real 8088.
5. Run under GR-DOS in QEMU, in the disk layout the full distribution uses.
6. Document how this 1983 dialect differs from later GW-BASIC releases (3.2x).
7. Hand GR-DOS a release zip with the binary, `LICENSE`, `NOTICE` and the source, for its full distribution and HELP inventory.

**Non-goals**

- Feature parity with GW-BASIC 3.23. Subdirectory paths, `TIMER`, `CHDIR` and similar features are a later milestone, if we do them at all.
- A spot on the 360 KB boot floppy.
- Changing the BASIC language or adding features beyond what is needed to run.
- Rebranding the interpreter. The original GW-BASIC banner stays; GR-DOS identification goes in package metadata (see Decisions).
- Byte-identity with a historical IBM or Microsoft binary. No 1983 build exists to compare against, so our own MASM build is the reference.

## Build architecture

We copy GR-DOS's approach. One build uses the period tools as a reference, and a second build with open tools must match it byte for byte.

```mermaid
flowchart TD
    upstream["<b>upstream/</b> (vendored, never edited)<br/>Microsoft 1983 source, MIT, commit edf82c2"]
    oem["<b>src/oem/</b> (written in this repo)<br/>Screen, keyboard, sound and device routines"]
    prepare["<b>Prepare build tree</b><br/>CRLF endings, MATH1 + MATH2 joined as MATH.ASM"]
    m1["<b>Reference build</b> (local)<br/>DOSBox-X running MASM 5.10 and LINK"]
    m2["<b>Linux build</b> (CI)<br/>Pinned JWasm v2.20 + GR-DOS patches, wlink"]
    gate{"Cross-toolchain<br/>sha256 identical?"}
    fail["make check fails:<br/>investigate, never weaken"]
    cpu["<b>8086 static check</b><br/>.8086 assembly + opcode scan"]
    tests["<b>QEMU tests under GR-DOS</b><br/>Boot floppy + HD image, harness reports on COM1"]
    release["<b>Release zip</b><br/>GWBASIC.EXE, LICENSE, NOTICE, source"]
    grdos["<b>GR-DOS full HD/CF distribution</b><br/>Integrated in gr-dos/gr-dos, not the boot floppy"]

    upstream --> prepare
    oem --> prepare
    prepare --> m1
    prepare --> m2
    m1 --> gate
    m2 --> gate
    gate -- no --> fail
    gate -- yes --> cpu
    cpu --> tests
    tests -- pass --> release
    release --> grdos
```

The MASM build exists only to prove the JWasm build correct. CI runs only the Linux build, the 8086 check and the QEMU tests.

| Path | Holds |
| --- | --- |
| `upstream/` | Microsoft source at `edf82c2`, byte for byte, with its `LICENSE`; commit and tree hashes in `docs/provenance.md` |
| `src/oem/` | Our OEM modules, MIT, with per-file headers |
| `scripts/` | `prepare-tree`, `fetch-grdos`, `fetch-jwasm`, `fetch-watcom`, `tools-env`, `check-upstream`, `symbol-report`, `trial-link` (M0); `reference-build`, `link-compare`, `link-gwbasic`, `smoke-test`, `oem-test`, `fetch-grdos-image` (M1a); `run-tests`, `harness-test` (M1b); `check-8086`, `check-determinism` (M2); `check-features` (M3) |
| `tests/` | `oem/`: DOS programs that test one OEM module (M1a); `bas/`: `.BAS` tests with golden output, run by the harness (M1b), growing into the corpus (M3); `harness/`: tests that fail on purpose, to test the harness (M1b) |
| `docs/` | `provenance.md`, `symbols.md` (M0); `oem-interface.md` (M1a); `reference-build.sha256`, `8086-allowlist.txt` (M2); `features.md`, the feature matrix (M3); dialect notes (later) |
| `Makefile` | `make` builds `build/GWBASIC.EXE`, `make check` runs both reproducibility checks, `make test` runs everything under QEMU (`smoke`, `oem-test`, `run-tests`, `harness-test`), `make unit` the Perl tests in `t/` (part of `make check`), `make dist` makes the zip |

### Reproducibility checks

These are two separate checks, reported separately by `make check`:

1. **Determinism.** Two clean builds with the same toolchain give identical bytes. This applies to both the MASM build and the Linux build.
2. **Cross-toolchain identity.** The JWasm/wlink `GWBASIC.EXE` is byte-identical to the MASM/LINK reference. This is the initial and preferred acceptance gate, as it was in GR-DOS.

If toolchain metadata or segment layout makes check 2 impossible, we do not quietly weaken it. We investigate first, as GR-DOS did with its JWasm patches. If a difference cannot be removed, we write an explicit equivalence policy (for example an OMF- or map-level comparison listing every allowed difference) and get it reviewed before `make check` changes.

## Source gaps and the OEM layer

The main engineering work is filling the OEM gap. M0 measured it: after macro expansion, upstream `edf82c2` leaves **63 routines** undefined, and no data. [`docs/symbols.md`](symbols.md) lists them, generated by `make symbols` and checked against a trial link by `make check`.

| Subsystem | Routines | Examples |
| --- | --- | --- |
| Graphics | 24 | `MAPXYC` `SETC` `READC` `STOREC` `SCALXY` `SCANL` |
| IBM PC statements in `GWSTS` | 11 | `SETCLR` `DONOTE` `RDPEN` `RDSTIK` `POLLEV` |
| Screen and text editor | 10 | `SCROUT` `SCRINP` `SCROLL` `CLRSCN` `SWIDTH` |
| Initialisation and core | 6 | `GWINI` `SEGINI` `GETHED` `PEKFLT` |
| Keyboard | 5 | `KEYINP` `INKMAP` `CSRDSP` |
| Serial (COM) | 5 | `INICOM` `SNDCOM` `RECCOM` |
| Printer and device I/O | 2 | `SNDLPT` `GWTERM` |

The first draft of this design counted 219 symbols from a text scan. The other 156 turned out to be generated by macros: the token values (`$PRINT`), the error entry points (`DERBFM`) and the RAM variables (`CSRX`). [`docs/provenance.md`](provenance.md) has the details.

To make upstream assemble and link at all, `scripts/prepare-tree` applies named, logged rewrite rules (listed in `docs/provenance.md`) to a copy in `build/src`, chiefly renaming symbols that later assemblers reserve. `upstream/` is never edited. The rules are meant to change only spelling, never generated code. The same prepared tree assembles with MASM 5.10 and with JWasm, and the two sets of objects, with the OEM layer, link to identical executables (M1a, `make check-reference`). Since M2, the Linux build's `GWBASIC.EXE` is byte-identical to the one Microsoft's LINK makes.

**Licensing decision.** We write our own OEM modules from the upstream interface, guided by the hooks in `OEM.H`, `GIO86U` and `MSDOSU`. They target IBM PC BIOS calls (`INT 10h`, `16h`, `17h`, `14h`) on CGA and MDA.

TK Chia's `OEM.ASM`, `OEMEV.ASM` and `OEMSND.ASM` are an obvious shortcut. The fork's README says all files are MIT, but its `LICENSE` names only Microsoft, and its vendored JWasm and JWlink carry their own licenses. We will ask the maintainer to clarify, but the project does not wait for an answer. Until rights are established, the fork is a technical reference only: we read it to understand the interface and do not copy its code. If the maintainer later confirms MIT terms, reusing parts of it becomes a separate, reviewed change.

The OEM files go in `src/oem/`, separate from the untouched `upstream/` tree, so `NOTICE` can say exactly who wrote what.

## Testing strategy

Every test runs headless in CI except real-hardware runs. A test passes when an expected marker arrives on COM1, the same way GR-DOS's `reference-boot` works. **The markers never depend on GW-BASIC's own serial support,** which may stay stubbed for a long time.

### Harness

1. Each `.BAS` test writes its results to a file with `OPEN "O",#1,"RESULT.TXT"` and ends with `SYSTEM`.
2. A DOS batch harness (`RUN.BAT`) runs each test in turn, then sends `RESULT.TXT` and begin/end markers to COM1 using DOS itself (for example `TYPE RESULT.TXT > AUX`).
3. On the host, `scripts/run-tests` reads the COM1 log and diffs each result against its golden file.

GW-BASIC writes to the screen through BIOS, so DOS `>` redirection of the interpreter's own output probably captures nothing. The harness therefore relies on result files. M1b checked that `SYSTEM` returns cleanly to the batch file and that files written by the interpreter are fully flushed, a file left open included (`tests/bas/FLUSH.BAS`).

As built in M1b (`scripts/run-tests`, `scripts/lib/Harness.pm`):

- **Markers.** Every marker holds the run's own id, `GWB-` and eight random hex digits. `RUN.BAT` sends `ID START NAME` before each test, then `ID RESULT NAME`, the file and `ID END NAME`; or `ID NO-RESULT NAME`; and `ID DONE` at the end. A test cannot know the id, so a result holding marker-like lines cannot end its own report or the run (`tests/bas/MARKERS.BAS`).
- **Order.** The host reads the COM1 log in order: `START`, then a report, for each test in turn, then `DONE` and nothing after. A log cut off partway is still coming. Anything else is malformed, and the run fails.
- **Isolation.** Each test runs in its own directory, `C:\T\NAME`, with `NAME.BAS` and its fixtures (the files in `tests/bas/NAME/`, read-only), so no test sees another's files (`ISO_A`, `ISO_B`). If an old `RESULT.TXT` cannot be removed, `RUN.BAT` sends `ID STALE NAME` and does not run the test.
- **Hung tests.** A test that has not reported 20 seconds after its `START` fails as hung. The host stops it so the other tests still run, but only while it is still running: it types Ctrl-C, waits for BASIC's `Break in` and `Ok`, and only then types `SYSTEM`. The prompt must be new: the screen or cursor must have changed since Ctrl-C was typed, and the cursor must be at the start of the line under `Ok`, so an old prompt, or one a program printed, does not count. If the test reports meanwhile, nothing is typed. If COM1 moves on after Ctrl-C, up to the moment before `SYSTEM`, or `Ok` does not come, the keys may have gone elsewhere, and the run stops there and fails. Nothing is typed while tests pass. In a graphics mode the screen is read as GW-BASIC drew it, by matching each 8×8 cell against the BIOS's font (`DosVM::screen`, `Snap::screen_text`), so a hung graphics test is stopped the same way (`tests/harness/GHANG.BAS`).
- **Screens.** A test saves a screen by `BSAVE`: video memory (`SNAP.SCR`, B800:0000, 16 KB) and the BIOS's video state (`SNAP.VID`, 0040:0049, 30 bytes, which hold the mode and the CGA's colour select register). After the run the host copies them out of the C: image, draws the screen as the CGA shows it, 640×400 (`scripts/lib/Snap.pm`), and compares that pixel for pixel with a golden PNG, `tests/bas/NAME-SNAP.png`; if they differ it writes a picture of where. A screen without a golden fails, and so does a golden without a screen.
- **Failure tests.** `make harness-test` runs `tests/harness/`, tests that fail on purpose: a wrong result, no result, a stale read-only result that would otherwise pass, two that never end, then one that passes. It checks each is reported as it should be. `t/harness.t` covers the races and other failures against a stand-in VM: a test that reports during recovery, QEMU exiting, malformed logs.

The transport is text. `TYPE` stops at the first Ctrl-Z, and results are compared as text with CR LF made LF. A result cannot show a file's exact bytes or length; a test that needs those prints them, in hex say, or the host reads the file from the image.

This 1983 GW-BASIC writes sequential files as whole 128-byte FCB records, with a Ctrl-Z after the text (`GIODSK.ASM`, `DSKCLS` and `$WRITS`). `TYPE` stops at the Ctrl-Z, so results are unaffected, but `LOF` gives the size in whole records: 128 for a short file.

### Disk layout

Tests use the layout the full distribution ships with. QEMU boots the frozen 360 KB GR-DOS floppy as `A:`, unchanged but for `AUTOEXEC.BAT` (below). A separate HD/CF image is attached as `C:`, holding `GWBASIC.EXE`, the `.BAS` tests and `RUN.BAT`. Nothing assumes the boot floppy can start GW-BASIC by itself. How `RUN.BAT` gets started was decided in M1b: a test-only copy of the floppy whose `AUTOEXEC.BAT` sets the path and calls `C:\RUN`. The copy is made for each run and never distributed. Booting the full distribution's HD image can replace it later.

`scripts/lib/GrDos.pm` makes the C: image: about 20 MB, 40 cylinders × 16 heads × 63 sectors, with one FAT16 partition, formatted by mtools, which QEMU presents with that geometry untranslated. Its boot sector's OEM name is set to `MSDOS4.0`. GR-DOS's IO.SYS, like MS-DOS 4.0's (`MSINIT.ASM`), trusts the BPB only under an MS-DOS, PC DOS or OS/2 name of version 3.1 or later. Under mtools' own name, it works out the layout for itself and finds the root directory empty.

### 8086/8088 validation

- **Static gate (CI).** JWasm assembles every module for the 8086, its default, so it rejects 186+ instructions at source level. Upstream also writes instructions as data (`INS86`, the 8080 "skip" bytes), and code and data are mixed in its code segment, so a disassembly of `GWBASIC.EXE` cannot tell which bytes run. `scripts/check-8086` therefore starts from the source. It assembles every module again with line numbers and checks that these are the objects linked, one for each module in the map. Then, from each line's first byte and from the entry point, it decodes the executable as an 8086 would, following calls and jumps, near and far. A jump or call through a register or memory can only reach an address the program took, and in code loaded anywhere every such address is a fixup, in a table or an instruction. So the check also follows every fixup that takes the address of something in the code segment: decoding starts there unless the place is listed as data. Every instruction it reaches must be a documented 8086 one. Wherever that runs more than a line's own instruction (bytes written with `DB`, a skip into the middle of the next instruction, a macro whose expansion is several instructions), the place must be listed in `docs/8086-allowlist.txt`, with the source it comes from and its reason, reviewed against its disassembly. So must every run of data whose address the program takes, and every module with no code. A macro's entry records a hash of its definitions, and a routine that returns past its caller's next byte records its bytes, so that a change to either is reviewed again. A listed place that no longer occurs fails the check too. What the check cannot see is an address made by arithmetic at run time beyond indexing a table, or a return address changed other than by the listed routine.
- **Real 8088 gate (M5).** A real 8088 PC/XT, or a clone with a true 8088, runs the smoke test and the corpus.
- QEMU provides functional coverage only. We do not rely on QEMU or any optional 8086-limited CPU model to catch bad opcodes.

### Test layers

| Layer | What it checks | How |
| --- | --- | --- |
| Determinism | Two clean builds with one toolchain are identical | `make check` (`check-determinism`); the MASM build in `make check-reference` |
| Cross-toolchain identity | JWasm/wlink output matches the MASM/LINK reference | `make check` (`check-identity`), against `docs/reference-build.sha256` |
| 8086 only | No post-8086 instructions | 8086 assembly + `make check` (`check-8086`) |
| Interpreter smoke | Starts, `PRINT 2+2` to a result file, exits with `SYSTEM` | Floppy `A:` + HD image `C:`, harness reports on COM1 |
| Language corpus | Features marked "in" in the feature matrix | `tests/*.BAS` with golden output files, diffed |
| File I/O | `SAVE`/`LOAD` (tokenised and `,A`), `OPEN`/`PRINT #`/`INPUT #`, random files | Corpus programs that write and read back from disk |
| Screen and sound | `SCREEN 1/2`, `PSET`, `LINE`, `PLAY`, `SOUND` | Screens saved by the test, compared with reviewed golden pictures, and `POINT` and `SCREEN()` in its result, in QEMU; manual on hardware |
| Hardware | Real 8088 PC/XT or clone, CGA/MDA | Manual checklist each release |

The corpus can borrow programs from period books that are freely licensed, but each one needs its provenance recorded.

### Defect triage

When tests expose a problem, we first decide whose it is:

- **A GR-DOS kernel incompatibility** (for example an `INT 21h` call from `MSDOSU` that GR-DOS mishandles) is filed in `gr-dos/gr-dos` and cross-linked to #1.
- **A GW-BASIC OEM defect** is fixed here.

A test that fails because of a kernel issue is marked with that issue's number instead of being worked around in the OEM layer.

## Milestones

The milestones follow GR-DOS's M0 to M2 sequence, then add the run, package and hardware steps from issue #1. M1 carries the most risk, so it is split into four checkpoints that each end in something runnable.

| Milestone | Work | Gate: done when |
| --- | --- | --- |
| **M0** Provenance and gap analysis | Vendor upstream; `scripts/symbol-report`; ask TK Chia about licensing | Provenance reviewed; `docs/symbols.md` committed and reproducible; clarification request recorded with the current licensing decision (no reply needed) |
| **M1a** Screen + keyboard | Text-mode screen and keyboard OEM routines; MASM reference build stood up | Interpreter reaches the `Ok` prompt and runs `PRINT 2+2` interactively; MASM builds are deterministic |
| **M1b** DOS and file glue | File and device glue; the test harness | Harness smoke test passes: result file written, `SYSTEM` returns to `RUN.BAT` |
| **M1c** Graphics | `SCREEN`, `PSET`, `LINE`, `CIRCLE`, `PAINT` on CGA | Graphics corpus programs match reference screenshots |
| **M1d** Sound and devices | `SOUND`, `PLAY`, printer, serial stubs | Remaining symbols in `docs/symbols.md` are resolved or listed as stubs |
| **M2** Linux build, byte-identical | JWasm + wlink; `make check`; 8086 static gate | Both reproducibility checks pass, or an equivalence policy is reviewed; `check-8086` is clean |
| **M3** Runs on GR-DOS | QEMU corpus against the feature matrix | `make test` green in CI; kernel issues filed in `gr-dos/gr-dos` |
| **M4** Package and integrate | Release zip, PR to `gr-dos/gr-dos` | Zip merged into the GR-DOS full distribution; listed in its HELP inventory |
| **M5** Hardware + dialect docs | Real 8088 run; user-facing `docs/dialect.md` | Smoke test and corpus pass on a real 8088; dialect docs complete; issue #1 acceptance met |

**Feature matrix.** A minimal 1983 feature matrix (`docs/features.md`) is started during M1 and must exist before M3. It lists each statement and function as in, out, or stubbed. The M3 corpus tests exactly the features marked "in", and M5 turns the matrix into the user-facing dialect documentation.

**M0 status:** done in [#3](https://github.com/gr-dos/gw-basic/pull/3) except for sending the clarification request to TK Chia (drafted in `docs/provenance.md`). This covers the vendored `upstream/` with tree-hash check, `docs/provenance.md`, `scripts/prepare-tree`, the toolchain pinned through GR-DOS, `docs/symbols.md` and CI.

**M1a status:** done. The interpreter reaches `Ok` under GR-DOS and runs `PRINT 2+2` interactively.

- **The OEM layer.** `src/oem/` holds our OEM modules, written from the contracts in `docs/oem-interface.md`, which were worked out from Microsoft's callers alone; TK Chia's fork was not consulted. They provide an 80×25 text screen through video memory (CGA and MDA), the BIOS keyboard, and stubs for graphics, COM, printer, sound, pen and joystick. The stubs give BASIC's own error messages.
- **The Linux build.** `make` links `build/GWBASIC.EXE` with `wlink` (`scripts/link-gwbasic`), in the order start-up needs: `GWDATA` first, `ITSA86` and `BIBOOT` last. Linking needed one more rule, `abs-extrn`, and `wlink`'s segment packing turned off.
- **The reference build.** `make reference` assembles all 34 modules and ours with MASM 5.10, and links `GWBASIC.EXE` with LINK 3.65, under DOSBox-X. Two clean builds are identical, objects and executable. `make check-reference` shows that MASM's and JWasm's objects link to identical executables.
- **The smoke test.** `make smoke` (and `make smoke-reference` for LINK's executable) boots the pinned GR-DOS floppy in QEMU, types `GWBASIC`, `PRINT 2+2` and `SYSTEM`, and reads each result from the screen in video memory. `make oem-test` tests the OEM layer more widely the same way. It runs `SCROLL` against a reference copy (`tests/oem/SCROLLT.ASM`), then a program with `LIST` and `RUN`, scrolling, editing keys, `COLOR` and `SCREEN()`, Ctrl-C, the errors for what the layer lacks, and the cursor `SYSTEM` leaves. Both test the screen and keyboard routines directly; the COM1 harness above is M1b's, for programs that run unattended.

**M1b status:** done. `make run-tests` runs the harness described above (`scripts/run-tests`). Under GR-DOS in QEMU, a test-only boot floppy runs `C:\RUN.BAT` from a hard disk image, and each test's result comes back on COM1, sent by DOS, and is compared with its golden file. `tests/bas/` holds the first tests:

- `SMOKE` is the gate: `PRINT 2+2` to a result file, then `SYSTEM` back to `RUN.BAT`.
- `FLUSH` writes 100 lines and leaves the file open for `SYSTEM` to close.
- `FILEIO` writes, appends and reads back a sequential file, then uses `NAME` and `KILL`.
- `MARKERS`, `ISO_A` and `ISO_B`, and `FIXTURE` test the harness itself: marker-like results, isolation, and fixtures.

All pass with both the Linux and the MASM/LINK executables, and CI runs them and `make harness-test`. File and device I/O needed no OEM code: Microsoft's `MSDOSU` and `GIODSK` do it through DOS's FCB calls, which GR-DOS handles.

**M1c status:** done. `src/oem/OEMGRP.ASM` implements the graphics routines for the CGA's 320×200 and 640×200 modes, and draws text there. `OEMSCN` switches modes for `SCREEN` and sets the palette for `COLOR`, as on the IBM PC (`docs/oem-interface.md`, "This build"). The harness compares saved screens with golden pictures ("Screens", above). There is no IBM PC to take reference screenshots from, so the goldens are pictures of what this build drew, checked by eye when they were made. They catch any later change, but a bug they were made with would pass, and so would one shared by both halves of a round trip, `GET` and `PUT`, say, or `PSET` and `POINT`. The evidence that the drawing is right comes from checks worked out without the implementation:

- `GCALC` compares against values calculated by hand from the CGA's layout: video memory bytes after `PSET`, `GET`'s arrays byte by byte with their padding, every `PUT` action on every pair of colours, pixel counts after `PAINT` and `LINE`, and `CIRCLE`'s extremes and symmetry. The working is in its comments.
- `tests/oem/GRPT.ASM`, run by `make oem-test`, checks `SCROLL` in both graphics modes against a reference copy made with its own arithmetic for the two banks of rows, as `SCROLLT` does for text, and the cursor and reading characters back.
- Each corpus test also checks chosen points and characters with `POINT` and `SCREEN()` in its result, each value checked against the program when it was written.

`tests/bas/` gained the graphics corpus:

- `GPOINT`: `PSET`, `PRESET` and `POINT`, colours, corners, points off the screen, and the errors for colours a mode lacks.
- `GLINE`: `LINE`, boxes, filled boxes, `LINE -(x,y)`, and a line off the screen.
- `GCIRCLE`: `CIRCLE` at each mode's aspect, arcs, sectors, ellipses, circles off the edge.
- `GPAINT`: `PAINT` around a hole, into a concave shape's pockets, and from a border point.
- `GDRAW`: `DRAW`'s moves, `B` and `N`, `A`, `S`, `C`, `X` and `=`.
- `GGETPUT`: `GET` and `PUT` with each action, at places off a byte boundary, and a `PUT` that does not fit.
- `GCOLOR`: the background and palettes, `SCREEN 1,1` without colour burst, and `COLOR` refused in `SCREEN 2`.
- `GTEXT`: text in 40 and 80 columns, `SCREEN()` on normal and reversed text, scrolling, `CLS`, the key line, `WIDTH`, and `SCREEN` statements refused.
- `GCALC`: the hand-worked checks above.

One behaviour in the corpus differs from later GW-BASIC, and it is this source's own: a line off the screen has each end moved onto it separately, and so changes slope (GENGRP.ASM, `DOGRPH`).

**M2 status:** done; both reproducibility checks pass, so no equivalence policy is needed. `make check`, which CI runs, now also checks:

- **Determinism** (`scripts/check-determinism`). Two clean builds, in copies of the checkout at different paths, give the same prepared tree, objects and `GWBASIC.EXE`. Each build must also hold everything the sources say it should, so two builds that both leave something out do not pass. `make check-reference` (local, DOSBox-X) does the same for MASM: a second reference build matches the first.
- **Cross-toolchain identity.** wlink and LINK 3.65 lay out the same load image, but LINK writes a 512-byte header with a checksum, and the image to the end of the last segment with data. `scripts/link-gwbasic` rewrites wlink's executable that way with GR-DOS's `msexe` and the layout from its `mslink-layout`, both fetched at the pinned commit. GW-BASIC has no stack segment (start-up sets its own), which `msexe` did not handle until [gr-dos/gr-dos#145](https://github.com/gr-dos/gr-dos/pull/145). The result is byte-identical to LINK's `GWBASIC.EXE`, whose SHA-256 is in `docs/reference-build.sha256`. `make check-reference` checks that this record is still LINK's.
- **8086 only** (`scripts/check-8086`, above). It reaches 20412 instructions, all 8086: from 20170 source lines, the entry point, and 6 addresses taken that no line reaches. Those 6 are code entered only through a table or a pointer: DRAW's `DRUP`, `DRLEFT`, `DRWHHH` and `DRWGGG` (each begins with `NEGDE`, written with `DB`), TRON's `TON` (an 8080 skip) and `NEGD` (`INS86`). There are 15 jumps and calls through a register or memory. The program takes the addresses of 332 places in code, all decoded, and of 141 runs of data. That is where those jumps and calls go, unless an address is made in a way the check cannot see (above); it is not proved. `docs/8086-allowlist.txt` lists:
  - 135 places in upstream that run bytes written as data, or skip into the next instruction;
  - 4 macros (`CALLOS`, `DERMAK`, `DOSIO`, `POPR`) whose expansions are more than one instruction;
  - `SYNCHR`, which returns past the token byte after each call;
  - 31 runs of data whose address is taken (dispatch tables, reserved words, messages, constants);
  - 2 modules with no code (`GIOTBL`, `GWRAM`).

  The gate found 17 stores in our OEM layer that the assembler had padded with `NOP` (a byte variable defined further down); they now say `BYTE PTR`.

**M1d status:** gate met. All 63 routines in `docs/symbols.md` are defined; the device ones are stubs, listed with what they answer in `docs/oem-interface.md` ("This build"): `SOUND`, `BEEP` and `PLAY` are silent but check their arguments, printers are Device Unavailable, and COM ports Device Timeout. Real sound, printer and serial output are not done.

**M3 status:** done in [#11](https://github.com/gr-dos/gw-basic/pull/11): `make test` is green in CI, and no kernel issue needed filing. `make test` runs everything that needs QEMU, and CI runs it. `tests/bas/` has a test for each group of `docs/features.md`, and `make check` checks the matrix (`scripts/check-features`): it holds every word and device upstream knows (IBMRES.ASM, GIOTBL.ASM), and each test it names uses its row's forms in code, not only in comments or strings, and not only inside a longer form (`PRINT` apart from `PRINT USING`). That shows a test uses each form, not that it checks its behaviour: that is for review. Each expected line was worked out by hand, from the documented behaviour or upstream's source, before the test was run. Where a run disagreed, the source decided which was wrong, and the test or its expectation was fixed. Nothing was copied from a run. Statements that end at `Ok` (`LIST`, `AUTO`, `EDIT`, `CONT`, `NEW`, ...) are tested by DIRECT, which types for itself: it puts soft keys in the BIOS's keyboard buffer and stops, so the host types nothing. A program that loads another (`CHAIN`, `RUN`, `LOAD`) gets it as a fixture named `*.BAS`, given CR LF line ends like the test itself, unless it was saved tokenised or protected; PROGFILE runs such programs made by hand from upstream's token tables and cipher (`tests/bas/PROGFILE.pl`), not saved by this build. With M5's 8088 in mind, the tests assume no AT: the keyboard buffer is found as a PC or XT BIOS has it when the AT's words for it are missing, ports are tested on the 8259 rather than the AT's CMOS, and CLOCK puts the date and time back. No GR-DOS kernel defect has turned up. `TIME$` can read back a hundredth early, but MS-DOS's own clock driver does that too (it truncates both ways), so the test allows for it.

**M4 status:** this repository's half is written; GR-DOS's waits on the first release. GR-DOS ships languages in `C:\LANG`, never on the default `PATH` ([its docs/lang.md](https://github.com/gr-dos/gr-dos/blob/main/docs/lang.md)), and GW-BASIC goes there as one: the release ZIP is a package of one directory, `GWBASIC`, which becomes `C:\LANG\GWBASIC`, and GR-DOS adds `C:\LANG\GWBASIC.BAT` to put it on the `PATH`. `make dist` (`scripts/dist`) writes it, as the same bytes from the same commit: `GWBASIC.EXE`; `LICENSE.TXT`, every notice it needs (`NOTICE`, ours and Microsoft's licenses); `GWBASIC.LIC`, our license alone, which GR-DOS checks is the repository's; and `README.TXT`, how to install and run it and how this dialect differs. Its `.sha256` and the source, every file git tracks, go beside it. `make test-dist`, part of `make test`, checks the package against GR-DOS's rules for one (`scripts/check-dist`), and runs the whole corpus with it unzipped into `C:\LANG` and run by its full name, `C:\LANG\GWBASIC\GWBASIC`. Merging a change to `VERSION` (0.01 first) releases it (`.github/workflows/release.yml`, README.md "Releasing"). Then a PR to `gr-dos/gr-dos` adds its `lang` line to `dist16/config` and pins it in `dist16/lock`, and gives it a HELP topic: GR-DOS's languages have none yet, and its HELP checks only `C:\DOS` and the floppies.

## Decisions

These were open questions, settled in review of [#2](https://github.com/gr-dos/gw-basic/pull/2):

- **Vendoring:** a plain copy of upstream with its commit and tree hashes and a provenance record, as in GR-DOS. No submodule or subtree.
- **Binaries:** one `GWBASIC.EXE` to start with. No `GWBASICA.EXE` variant.
- **Banner:** keep the original GW-BASIC banner. GR-DOS branding goes in package metadata, or in an optional build identifier that is clearly separate from the original banner. It is never a functional patch.
- **TK Chia code:** we write our own OEM layer. We ask for clarification, but nothing blocks on the reply, and we copy nothing until rights are established.

## Open questions

- [x] ~~Do the `$` token and `DER` error symbols come from macros?~~ Yes, along with the RAM variables (M0, `docs/symbols.md`).
- [x] ~~Where does the MASM 5.10 reference toolchain come from?~~ GR-DOS's vendored MS-DOS 4.00 tree (`v4.0/src/TOOLS`, MIT), fetched by `scripts/fetch-grdos` at the pinned commit and run under DOSBox-X as GR-DOS's `reference-build` does (M1a).
- [ ] How should `RUN.BAT` start in tests: a test-only floppy copy, or booting the full distribution's HD image (see Disk layout)?
- [ ] Which GR-DOS kernel gaps will GW-BASIC hit? M3 will show us; see Defect triage. The corpus has found none so far.
