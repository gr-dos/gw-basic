# GW-BASIC for GR-DOS (docs/DESIGN.md).
#
# Needs Perl 5.42 as `perl` on PATH, plus a C compiler, make, git, curl and
# xz to fetch and build GR-DOS's pinned JWasm and Open Watcom into
# build/tools.
#
#   make                 prepare the tree, assemble every module, write docs/symbols.md
#   make check           run the tests in t/; check upstream/, that the prepared
#                        tree matches t/golden/, and that docs/symbols.md is
#                        current and agrees with a trial link
#   make golden          rewrite t/golden/ after a deliberate change to prepare-tree
#
# Local only, never in CI (needs dosbox-x; see scripts/reference-build):
#
#   make reference       assemble every module with MASM 5.10 under DOSBox-X
#   make check-reference check that MASM's and JWasm's objects link to
#                        identical executables

SRC      := build/src
OBJ      := build/analysis
MASM     := build/masm
TOOLS    := build/tools.env
JWFLAGS  := -q -Zm -Zj -fpc

.PHONY: all prepare analysis symbols check test check-upstream check-prepare \
        check-symbols golden reference check-reference clean FORCE

# A recipe that fails or is interrupted must not leave a target that looks current.
.DELETE_ON_ERROR:

all: symbols

# Refreshed on every run: scripts/tools-env refetches missing tools and
# rewrites the file only when the tool paths change.
$(TOOLS): FORCE
	scripts/tools-env $@

prepare: $(SRC)/PREPARE.LOG

$(SRC)/PREPARE.LOG: scripts/prepare-tree $(wildcard upstream/*)
	scripts/prepare-tree $(SRC)

# Assemble every module of the prepared tree. Not a build of GWBASIC.EXE:
# the OEM layer does not exist yet, so the objects are only analysed.
# JWasm takes options from a JWASM environment variable; one the caller
# happens to have set must not change the build, so it is unset.
analysis: $(OBJ)/.stamp

$(OBJ)/.stamp: $(SRC)/PREPARE.LOG $(TOOLS)
	rm -rf $(OBJ)
	mkdir -p $(OBJ)
	. ./$(TOOLS) && cd $(SRC) && for f in *.ASM; do \
	  env -u JWASM "$$JWASM_EXE" $(JWFLAGS) -Fo$(CURDIR)/$(OBJ)/$${f%.ASM}.OBJ $$f || exit 1; \
	done
	touch $@

symbols: docs/symbols.md

docs/symbols.md: $(OBJ)/.stamp scripts/symbol-report
	scripts/symbol-report $(SRC) $(OBJ) > $@.tmp
	mv $@.tmp $@

check: test check-upstream check-prepare check-symbols

test:
	prove t

check-upstream:
	scripts/check-upstream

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
# verifies the inputs and every object against it; if that fails, saying
# why, the build is run again.
reference: $(SRC)/PREPARE.LOG
	scripts/reference-build --check $(SRC) $(MASM) || scripts/reference-build $(SRC) $(MASM)

# Until the OEM layer exists, the 63 missing routines are stand-ins
# (scripts/link-compare); then this compares the real GWBASIC.EXE.
check-reference: reference $(OBJ)/.stamp $(TOOLS)
	. ./$(TOOLS) && scripts/link-compare docs/symbols.md $(SRC) $(MASM)/OBJ $(OBJ) build/link-compare

clean:
	rm -rf $(SRC) $(OBJ) $(MASM) $(TOOLS) build/symbols.md build/*-undefined.txt \
	  build/prepared.sha256 build/link-compare
