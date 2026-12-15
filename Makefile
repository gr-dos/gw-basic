# GW-BASIC for GR-DOS (docs/DESIGN.md).
#
# Needs Perl 5.42 as `perl` on PATH, plus a C compiler, make, git, curl and
# xz to fetch and build GR-DOS's pinned JWasm and Open Watcom into
# build/tools; make dist needs zip. The checkout's path must not contain
# spaces or other characters that make or the shell treat specially.
#
#   make                 prepare the tree, assemble every module, write
#                        docs/symbols.md, and link build/GWBASIC.EXE
#   make smoke           start build/GWBASIC.EXE under GR-DOS in QEMU and run
#                        PRINT 2+2 (needs qemu-system-i386 and mtools)
#   make oem-test        test the OEM layer's screen, editor and keyboard
#                        there too (scripts/oem-test)
#   make run-tests       run tests/bas/*.BAS unattended there, results on COM1
#                        (scripts/run-tests)
#   make harness-test    check the harness fails as it should, on tests/harness
#                        (scripts/harness-test)
#   make dist            build/dist: the release files, gwbasic-VERSION-dos.zip
#                        (GWBASIC\ for GR-DOS's C:\LANG) with its .sha256, and
#                        gwbasic-VERSION-src.zip (scripts/dist)
#   make test-dist       make dist, check it (scripts/check-dist), and run
#                        tests/bas with the package installed in C:\LANG
#   make test            all five: smoke, oem-test, run-tests, harness-test,
#                        test-dist
#   make unit            run the tests in t/
#   make check           run the tests in t/; check upstream/, that each test
#                        docs/features.md names exists and uses its row's
#                        forms in its code, and that the matrix has every
#                        word and device upstream knows (check-features),
#                        that the prepared tree matches t/golden/, that
#                        docs/symbols.md is current and agrees with a trial
#                        link, that two clean builds are identical
#                        (check-determinism), that GWBASIC.EXE is
#                        byte-identical to the MASM/LINK one (check-identity),
#                        and that it runs only 8086 instructions (check-8086)
#   make golden          rewrite t/golden/ after a deliberate change to prepare-tree
#
# Local only, never in CI (needs dosbox-x; see scripts/reference-build):
#
#   make reference       assemble every module with MASM 5.10 and link
#                        build/masm/GWBASIC.EXE with LINK 3.65, under DOSBox-X
#   make check-reference check that MASM's and JWasm's objects link to
#                        identical executables, that two MASM builds are
#                        identical, and that LINK's GWBASIC.EXE is the one
#                        docs/reference-build.sha256 records
#   make smoke-reference run the smoke test on build/masm/GWBASIC.EXE

SRC      := build/src
OBJ      := build/analysis
OEMOBJ   := build/oem
EXE      := build/GWBASIC.EXE
DOSTESTS := build/tests
MASM     := build/masm
CHK8086  := build/8086
TOOLS    := build/tools.env
DIST     := build/dist
VERSION  := $(shell cat VERSION)
JWFLAGS  := -q -Zm -Zj -fpc

.PHONY: all prepare analysis symbols gwbasic smoke oem-test run-tests harness-test dist test-dist check test unit check-upstream check-features \
        check-determinism check-identity check-8086 \
        check-prepare check-symbols golden reference check-reference \
        smoke-reference clean FORCE

# A recipe that fails or is interrupted must not leave a target that looks current.
.DELETE_ON_ERROR:

all: symbols gwbasic

# Refreshed on every run: scripts/tools-env refetches missing tools and
# rewrites the file only when the tool paths change.
$(TOOLS): FORCE
	scripts/tools-env $@

prepare: $(SRC)/PREPARE.LOG

$(SRC)/PREPARE.LOG: scripts/prepare-tree $(wildcard upstream/*)
	scripts/prepare-tree $(SRC)

# Assemble every module of the prepared tree: the objects are analysed
# (docs/symbols.md) and linked into GWBASIC.EXE. JWasm takes options from a
# JWASM environment variable; one the caller happens to have set must not
# change the build, so it is unset.
analysis: $(OBJ)/.stamp

$(OBJ)/.stamp: $(SRC)/PREPARE.LOG $(TOOLS)
	rm -rf $(OBJ)
	mkdir -p $(OBJ)
	. ./$(TOOLS) && cd $(SRC) && for f in *.ASM; do \
	  env -u JWASM "$$JWASM_EXE" $(JWFLAGS) -Fo$(CURDIR)/$(OBJ)/$${f%.ASM}.OBJ $$f || exit 1; \
	done
	touch $@

# Our OEM layer (src/oem/, docs/oem-interface.md).
$(OEMOBJ)/.stamp: $(wildcard src/oem/*.ASM) $(TOOLS)
	rm -rf $(OEMOBJ)
	mkdir -p $(OEMOBJ)
	. ./$(TOOLS) && cd src/oem && for f in *.ASM; do \
	  env -u JWASM "$$JWASM_EXE" $(JWFLAGS) -Fo$(CURDIR)/$(OEMOBJ)/$${f%.ASM}.OBJ $$f || exit 1; \
	done
	touch $@

# The 8086 gate (docs/DESIGN.md): the same modules again with line numbers
# (-Zd), so that scripts/check-8086 can tell code from data in GWBASIC.EXE.
# The build above shows their warnings; here every module would also warn
# that CODESG is not class CODE, so warnings are off (-W0).
$(CHK8086)/.stamp: $(SRC)/PREPARE.LOG $(wildcard src/oem/*.ASM) $(TOOLS)
	rm -rf $(CHK8086)
	mkdir -p $(CHK8086)/ms $(CHK8086)/oem
	. ./$(TOOLS) && cd $(SRC) && for f in *.ASM; do \
	  env -u JWASM "$$JWASM_EXE" $(JWFLAGS) -Zd -W0 -Fo$(CURDIR)/$(CHK8086)/ms/$${f%.ASM}.OBJ $$f || exit 1; \
	done
	. ./$(TOOLS) && cd src/oem && for f in *.ASM; do \
	  env -u JWASM "$$JWASM_EXE" $(JWFLAGS) -Zd -W0 -Fo$(CURDIR)/$(CHK8086)/oem/$${f%.ASM}.OBJ $$f || exit 1; \
	done
	touch $@

# GWBASIC.EXE is byte-identical to the one MASM 5.10 and LINK 3.65 make
# (make reference), whose SHA-256 is recorded; check-reference checks that
# record is still LINK's.
check-identity: $(EXE)
	cd $(dir $(EXE)) && sha256sum -c --quiet $(CURDIR)/docs/reference-build.sha256
	@echo "check-identity: $(EXE) is byte-identical to the MASM/LINK reference build"

# Two clean builds, in copies of the checkout, give identical bytes.
check-determinism: $(TOOLS)
	scripts/check-determinism build/determinism

check-8086: $(EXE) $(CHK8086)/.stamp scripts/check-8086 docs/8086-allowlist.txt
	scripts/check-8086 $(EXE) build/GWBASIC.MAP docs/8086-allowlist.txt \
	  $(CHK8086)/ms $(SRC) $(CHK8086)/oem src/oem

gwbasic: $(EXE)

$(EXE): $(OBJ)/.stamp $(OEMOBJ)/.stamp scripts/link-gwbasic scripts/lib/link-order.sh $(TOOLS)
	. ./$(TOOLS) && scripts/link-gwbasic $@ $(OBJ) $(OEMOBJ)

# The M1a gate: GW-BASIC reaches Ok under GR-DOS and runs PRINT 2+2.
smoke: $(EXE)
	scripts/smoke-test $(EXE) build/smoke

# tests/oem/: DOS programs that test one of our OEM modules, linked with it.
$(DOSTESTS)/SCROLLT.EXE: tests/oem/SCROLLT.ASM $(OEMOBJ)/.stamp $(TOOLS)
	mkdir -p $(DOSTESTS)
	. ./$(TOOLS) && env -u JWASM "$$JWASM_EXE" $(JWFLAGS) -Fo$(DOSTESTS)/SCROLLT.OBJ $<
	. ./$(TOOLS) && "$$WATCOM/binl64/wlink" option quiet format dos name $@ \
	  file $(DOSTESTS)/SCROLLT.OBJ file $(OEMOBJ)/OEMSCN.OBJ option packcode=0 option packdata=0

$(DOSTESTS)/GRPT.EXE: tests/oem/GRPT.ASM $(OEMOBJ)/.stamp $(TOOLS)
	mkdir -p $(DOSTESTS)
	. ./$(TOOLS) && env -u JWASM "$$JWASM_EXE" $(JWFLAGS) -Fo$(DOSTESTS)/GRPT.OBJ $<
	. ./$(TOOLS) && "$$WATCOM/binl64/wlink" option quiet format dos name $@ \
	  file $(DOSTESTS)/GRPT.OBJ file $(OEMOBJ)/OEMSCN.OBJ file $(OEMOBJ)/OEMGRP.OBJ \
	  option packcode=0 option packdata=0

oem-test: $(EXE) $(DOSTESTS)/SCROLLT.EXE $(DOSTESTS)/GRPT.EXE
	scripts/oem-test $(EXE) $(DOSTESTS)/SCROLLT.EXE $(DOSTESTS)/GRPT.EXE build/oem-test

# The harness (M1b): each test writes RESULT.TXT and ends with SYSTEM.
run-tests: $(EXE)
	scripts/run-tests $(EXE) tests/bas build/run-tests

harness-test: $(EXE)
	scripts/harness-test $(EXE) tests/harness build/harness-test

# The release files (M4): the DOS package for GR-DOS's C:\LANG, its
# SHA-256 and the source. Phony: they name the commit, which make cannot see.
dist: $(EXE)
	scripts/dist $(EXE) $(DIST)

# The package as released: checked, then installed in C:\LANG\GWBASIC and
# run by its full name, through the whole corpus.
test-dist: dist
	scripts/check-dist $(EXE) $(DIST)
	scripts/run-tests $(DIST)/gwbasic-$(VERSION)-dos.zip tests/bas build/run-package

symbols: docs/symbols.md

docs/symbols.md: $(OBJ)/.stamp scripts/symbol-report
	scripts/symbol-report $(SRC) $(OBJ) > $@.tmp
	mv $@.tmp $@

check: unit check-upstream check-features check-prepare check-symbols check-determinism check-identity check-8086

# Everything that runs GW-BASIC under GR-DOS in QEMU.
test: smoke oem-test run-tests harness-test test-dist

unit:
	prove t

check-upstream:
	scripts/check-upstream

check-features:
	scripts/check-features docs/features.md tests/bas upstream

# The prepared tree must match t/golden/: PREPARE.LOG lists every rewrite and
# SHA256SUMS covers every prepared file, so a change to the transformation
# shows up in review. After a deliberate change, `make golden` rewrites them.
prepared-sums = cd $(SRC) && ls | grep -v '\.err$$' | LC_ALL=C sort | xargs sha256sum

check-prepare: $(SRC)/PREPARE.LOG
	diff -u t/golden/PREPARE.LOG $(SRC)/PREPARE.LOG
	$(prepared-sums) > $(CURDIR)/build/prepared.sha256
	diff -u t/golden/SHA256SUMS build/prepared.sha256

golden: $(SRC)/PREPARE.LOG
	mkdir -p t/golden
	cp $(SRC)/PREPARE.LOG t/golden/PREPARE.LOG
	$(prepared-sums) > $(CURDIR)/t/golden/SHA256SUMS

# docs/symbols.md must be what the current tree produces, and must list
# exactly the symbols wlink reports as undefined when it links every module.
check-symbols: $(OBJ)/.stamp $(TOOLS)
	scripts/symbol-report $(SRC) $(OBJ) > build/symbols.md
	diff -u docs/symbols.md build/symbols.md
	. ./$(TOOLS) && scripts/trial-link $(OBJ) > build/link-undefined.txt
	sed -n 's/^| `\([^`]*\)` |.*/\1/p' docs/symbols.md | sort -u > build/report-undefined.txt
	diff -u build/report-undefined.txt build/link-undefined.txt
	@echo "docs/symbols.md is current and matches the trial link ($$(wc -l < build/link-undefined.txt) symbols)"

# Not a file target: the manifest's timestamp proves nothing. --check
# verifies the inputs and every output against it; if that fails, saying
# why, the build is run again. Also writes $(MASM)/GWBASIC.EXE, linked by
# Microsoft's LINK.
reference: $(SRC)/PREPARE.LOG
	scripts/reference-build --check $(SRC) src/oem $(MASM) \
	  || scripts/reference-build $(SRC) src/oem $(MASM)

# MASM's objects and JWasm's, each linked into GWBASIC.EXE by wlink, must
# give identical executables; and a second MASM build must be the same as
# the first.
check-reference: reference $(OBJ)/.stamp $(OEMOBJ)/.stamp $(TOOLS)
	. ./$(TOOLS) && scripts/link-compare $(SRC) src/oem $(MASM)/OBJ $(MASM)/OEMOBJ \
	  $(OBJ) $(OEMOBJ) build/link-compare
	scripts/check-determinism --reference build/determinism-masm
	cd $(MASM) && sha256sum -c --quiet $(CURDIR)/docs/reference-build.sha256
	@echo "check-reference: docs/reference-build.sha256 is LINK's GWBASIC.EXE"

smoke-reference: reference
	scripts/smoke-test $(MASM)/GWBASIC.EXE build/smoke-masm

clean:
	rm -rf $(SRC) $(OBJ) $(OEMOBJ) $(MASM) $(TOOLS) build/symbols.md build/*-undefined.txt \
	  build/prepared.sha256 build/link-compare $(EXE) build/GWBASIC.MAP build/smoke \
	  build/smoke-masm $(DOSTESTS) build/oem-test build/run-tests build/harness-test $(CHK8086) \
	  build/determinism build/determinism-masm $(DIST) build/run-package
