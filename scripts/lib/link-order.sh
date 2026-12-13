# The order in which GWBASIC.EXE's modules are linked, shared by
# scripts/link-gwbasic (wlink) and scripts/reference-build (Microsoft's
# LINK). See docs/oem-interface.md, "Start-up and link order":
#
#   GWDATA    first: its code starts the program at CS:100h, and its data
#             starts DSEG with BEGDSG, from which INIT finds the data segment
#   ...       the other Microsoft modules, by name
#   OEM*      ours, by name: resident, so before ITSA86
#   ITSA86    code linked after it is dropped once start-up is done
#   BIBOOT    last: the entry point, and LSTVAR, the end of DSEG
#
# usage: link_order MS_MODULES OEM_MODULES
#   Each argument is a list of module names, one a line. Prints one line a
#   module, "ms NAME" or "oem NAME", in link order. Fails if GWDATA, ITSA86
#   or BIBOOT is not among MS_MODULES, or OEM_MODULES is empty.

link_order() {
  for m in GWDATA ITSA86 BIBOOT; do
    echo "$1" | grep -q -x "$m" || { echo "link order: no $m module" >&2; return 1; }
  done
  [ -n "$2" ] || { echo "link order: no OEM modules" >&2; return 1; }
  echo "ms GWDATA"
  echo "$1" | grep -v -x -E 'GWDATA|ITSA86|BIBOOT' | LC_ALL=C sort | sed 's/^/ms /'
  echo "$2" | LC_ALL=C sort | sed 's/^/oem /'
  echo "ms ITSA86"
  echo "ms BIBOOT"
}
