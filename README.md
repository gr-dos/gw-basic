# GW-BASIC

Microsoft's 1983 GW-BASIC interpreter, rebuilt from its MIT-licensed source
for 8086/8088 DOS and packaged for the full GR-DOS distribution
([gr-dos/gr-dos](https://github.com/gr-dos/gr-dos)). Tracked in
[#1](https://github.com/gr-dos/gw-basic/issues/1).

**Status:** milestone M4, the release for GR-DOS's `C:\LANG` (see
[Releasing](#releasing)). `make` builds a `GWBASIC.EXE` that runs under
GR-DOS. It is checked there against a corpus that covers each statement
and function of the [feature matrix](docs/features.md). The build is
reproducible, byte-identical to what Microsoft's MASM 5.10 and LINK 3.65
make, and checked to run only 8086 instructions. Its machine-specific OEM
layer ([63 routines](docs/symbols.md), in `src/oem/`) has an 80×25 text
screen, `SCREEN 1` and `2` graphics with text, and the keyboard; sound,
serial ports and printers are stubs so far.

- [docs/DESIGN.md](docs/DESIGN.md): goals, build architecture, milestones
- [docs/provenance.md](docs/provenance.md): where the source and tools come from, and what was changed to assemble it
- [docs/symbols.md](docs/symbols.md): the routines the OEM layer must supply
- [docs/oem-interface.md](docs/oem-interface.md): what each of those routines must do
- [docs/features.md](docs/features.md): each statement and function, in, stubbed or out, and the test that covers it
- [docs/8086-allowlist.txt](docs/8086-allowlist.txt): the places where the 8086 check runs bytes written as data, and why each is right

## Building

Needs Perl 5.42 as `perl`, a C compiler, make, git, curl and xz. JWasm and
Open Watcom are fetched and built into `build/tools` at the versions GR-DOS
pins. The checkout's path must not contain spaces or other characters that
make or the shell treat specially: make cannot handle them.

```sh
make          # prepare build/src, assemble all 34 modules and src/oem,
              # write docs/symbols.md, link build/GWBASIC.EXE
make check    # unit tests (make unit, t/) pass; upstream/ is unmodified;
              # docs/features.md has every word and device upstream knows,
              # and each test it names exists and uses its row's forms;
              # build/src matches t/golden/;
              # docs/symbols.md is current and agrees with a trial link;
              # two clean builds are identical; GWBASIC.EXE is the one
              # MASM and LINK make (docs/reference-build.sha256), and runs
              # only 8086 instructions
make smoke    # boot GR-DOS in QEMU, start GWBASIC.EXE, run PRINT 2+2
make oem-test # there too, test the screen, editor and keyboard: SCROLL in
              # text and graphics, LIST/RUN, scrolling, editing keys,
              # COLOR, SCREEN 1, Ctrl-C, SYSTEM
make run-tests # run tests/bas/*.BAS unattended from a C: disk; each result
              # comes back on COM1 and must match its .OUT file, and each
              # screen a test saves must match its golden NAME-SNAP.png
make harness-test # check the harness fails as it should, on tests/harness
make dist     # build/dist: the release files (below)
make test-dist # make dist; check the package; run tests/bas with it
              # installed in C:\LANG\GWBASIC, as GR-DOS installs it
make test     # all five of these: smoke to test-dist
```

These also need `qemu-system-i386` and mtools, and `make dist` needs zip.
They download GR-DOS's 360 KB boot floppy from the pinned release.

The reference build runs MASM 5.10 and LINK 3.65 from MS-DOS 4.00 under
DOSBox-X. It needs `dosbox-x` and runs locally only, never in CI:

```sh
make reference          # assemble every module with MASM, link with LINK
make check-reference    # MASM's and JWasm's objects link to identical executables;
                        # a second MASM build is the same; LINK's GWBASIC.EXE
                        # is the one docs/reference-build.sha256 records
make smoke-reference    # the smoke test, on LINK's GWBASIC.EXE
```

## Releasing

The version is the one line in `VERSION`, as GR-DOS's packages number
theirs: 0.01, 0.02, ... A release is made by merging a PR that changes
it. On each push to `main`, the release workflow
(`.github/workflows/release.yml`) asks `scripts/release state` whether
`v<VERSION>` is released. If it is not, the workflow runs `make check`
and `make test` on that commit, then `scripts/check-dist --release`, and
`scripts/release publish` publishes release `v<VERSION>` with what
`make dist` writes (`scripts/dist`):

- `gwbasic-VERSION-dos.zip`: the DOS package, as GR-DOS takes a language
  for `C:\LANG` (its [docs/lang.md](https://github.com/gr-dos/gr-dos/blob/main/docs/lang.md)).
  It has one directory, `GWBASIC`, holding `GWBASIC.EXE`, `README.TXT`
  (from `dist/README.TXT`), `LICENSE.TXT` (`NOTICE`, `LICENSE` and
  Microsoft's `upstream/LICENSE`) and `GWBASIC.LIC` (`LICENSE`
  alone, which GR-DOS checks is this repository's license);
- its `.sha256`, as `sha256sum` writes it;
- `gwbasic-VERSION-src.zip`: every file git tracks at that commit.

The zips are the same bytes every time from the same commit, with the
same versions of zip and zlib. They are written by Info-ZIP, in UTC, at
compression level 6, with `ZIP` and `ZIPOPT` cleared and git's line-end
settings overridden. `scripts/check-dist` checks them:

- both are plain and intact, as GR-DOS reads a package (`scripts/lib/Zip.pm`);
- the package's names, text and notices are right, and its
  `GWBASIC.EXE` is the one built;
- the source zip holds exactly git's blobs at `HEAD`.

With `--release`, which the workflow uses, it also checks that the
checkout has no changes and that `GWBASIC.EXE` is the reference build
(`docs/reference-build.sha256`). Any failure stops the release before
anything is published. GR-DOS then takes the release into its full
distribution with a `lang` line in its `dist16/config`.

`scripts/release publish` creates the release as a draft and uploads
the three files. It downloads each one back and compares it with the
file, and only then publishes the draft. GitHub makes the tag at that
moment, at the merge commit, and the script checks it is there.

### When a release does not finish

`scripts/release state` reports `new` when there is no tag and no
release, and `released` when there is a published release, with its
three files uploaded and the tag at its commit. Anything else fails the
workflow, and every later push to `main` fails until it is resolved:

- **No tag, but a draft:** a run stopped between creating the draft and
  publishing it. Nothing is public. Delete the draft
  (`gh release delete v<VERSION>`, or on the Releases page), then re-run
  the failed workflow.
- **A tag with no release, a release missing files, or a tag on a
  commit other than its release's:** something was published by hand or
  half-published. The workflow never moves or deletes a tag, because
  GR-DOS's lock pins a release by its commit. Check what the tag points
  at. If it is the right commit, finish the release by hand from a build
  of that commit (`make dist`, then `scripts/check-dist --release`).
  Otherwise, bump `VERSION` and release that.
- **A tag lookup that fails** (`git ls-remote` other than "no such
  tag"): nothing is assumed. Re-run the workflow once origin answers.

## License

MIT. `upstream/` is Microsoft's, under its own MIT license; everything else
is this project's. See [NOTICE](NOTICE).
