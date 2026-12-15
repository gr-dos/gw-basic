GW-BASIC @VERSION@ for GR-DOS
========================

Microsoft's GW-BASIC interpreter, built from its 1983 source for 16-bit
DOS: an 8086 or better, with a CGA or MDA screen. This is gw-basic
@VERSION@, from https://github.com/gr-dos/gw-basic, commit
@COMMIT@.

Files
-----

  GWBASIC.EXE   the interpreter
  README.TXT    this file
  LICENSE.TXT   every notice GWBASIC.EXE needs: Microsoft's MIT license,
                for the interpreter's source, and gw-basic's, for the
                rest (the screen, keyboard and device layer)
  GWBASIC.LIC   gw-basic's MIT license alone

Installing
----------

Unzip the GWBASIC directory into C:\LANG, GR-DOS's place for languages,
or anywhere else. GWBASIC.EXE needs no other file and nothing in the
environment, so it also runs by its full name:

  C:\LANG\GWBASIC\GWBASIC.EXE

On GR-DOS, C:\LANG\GWBASIC.BAT puts C:\LANG\GWBASIC on this session's
PATH (HELP GWBASIC).

Using it
--------

  GWBASIC            start at the Ok prompt
  GWBASIC PROG.BAS   load PROG.BAS and run it

At Ok, SYSTEM goes back to DOS. F1 to F10 hold LIST, RUN, LOAD", SAVE"
and the others shown on the bottom line.

This is the 1983 dialect, older than the GW-BASIC 3.2x most books
describe:

- A file name is a drive and an 8.3 name, such as D:PROG.BAS: there are
  no directories in a path, and no CHDIR, MKDIR or RMDIR. CD to the
  directory first.
- Nor are there TIMER, SHELL, ENVIRON, VIEW, WINDOW, PALETTE, ON TIMER
  or ON PLAY.
- SOUND, BEEP and PLAY are accepted, and silent.
- The printers, LPT1: to LPT3:, answer Device Unavailable (68), and the
  serial ports, COM1: and COM2:, Device Timeout (24). There is no
  cassette.
- SCREEN 1 and 2 draw on a CGA; SCREEN 0 is text, 40 or 80 columns.

docs/features.md in the source lists every statement and function, and
what this build does with it.

Source
------

  https://github.com/gr-dos/gw-basic, tag v@VERSION@, which builds this
  GWBASIC.EXE byte for byte; the release's gwbasic-@VERSION@-src.zip
  holds the same files. Microsoft's source is unmodified, from
  https://github.com/microsoft/GW-BASIC.
