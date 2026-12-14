use 5.042;
use warnings;
use Test::More;
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use FindBin;
use lib "$FindBin::Bin/lib";
use Fake qw( checkout write_file read_file run );

# scripts/check-determinism in a fake checkout whose Makefile stands in for
# the build. The prepared tree is t/golden/SHA256SUMS's two files, and the
# OEM layer one module. `make gwbasic` writes each output holding $(OUT),
# except a file named in $(SKIP), which it leaves out, or in $(EMPTY),
# which it leaves empty; with NOOEM=1 it makes no build/oem.
my $co = checkout('check-determinism');
write_file("$co/build/tools/jwasm", 'a tool');
write_file("$co/t/golden/SHA256SUMS", "00  GWMAIN.ASM\n00  OEM.H\n");
write_file("$co/src/oem/OEMSCN.ASM", '');
my $makefile = <<'MAKE';
OUT ?= same
put = $(if $(filter $(notdir $(1)),$(SKIP)),:,$(if $(filter $(notdir $(1)),$(EMPTY)),: >,echo $(OUT) >) $(1))
gwbasic:
	test -f build/tools/jwasm
	mkdir -p build/src build/analysis $(if $(NOOEM),,build/oem)
	$(call put,build/src/GWMAIN.ASM)
	$(call put,build/src/OEM.H)
	$(call put,build/src/PREPARE.LOG)
	$(call put,build/analysis/GWMAIN.OBJ)
	$(if $(NOOEM),:,$(call put,build/oem/OEMSCN.OBJ))
	$(call put,build/GWBASIC.EXE)
MAKE
write_file("$co/Makefile", $makefile);
my $tmp = tempdir(CLEANUP => 1);
my $work = "$tmp/det";

sub check (%env) { run(\%env, "$co/scripts/check-determinism", $work) }

# Run with these extra lines at the end of the fake build's recipe.
sub check_with ($lines, %env) {
  write_file("$co/Makefile", $makefile . join '', map { "\t$_\n" } @$lines);
  my @r = check(%env);
  write_file("$co/Makefile", $makefile);
  return @r;
}

subtest 'the same build twice' => sub {
  my($status, $out) = check();
  is $status, 0, 'pass' or diag $out;
  like $out, qr/two clean builds are identical: 6 files, among them GWBASIC\.EXE \(5 bytes\)/,
    'says what it compared';
  ok -e "$work/a/Makefile", 'built in a copy';
  ok -e "$work/longer/path/b/Makefile", 'and in another, at a longer path';
  ok !-e "$co/build/GWBASIC.EXE", 'not in the checkout';
  ($status, $out) = check();
  is $status, 0, 'its own work directory is reused' or diag $out;
};

subtest 'a build that depends on where it is' => sub {
  my($status, $out) = check(OUT => '$(CURDIR)');
  isnt $status, 0, 'fail';
  like $out, qr/src\/GWMAIN\.ASM: differs/, 'the prepared tree';
  like $out, qr/analysis\/GWMAIN\.OBJ: differs/, 'an object';
  like $out, qr/^check-determinism: GWBASIC\.EXE: differs/m, 'the executable';
};

subtest 'something missing from both builds' => sub {
  for my $f (qw( OEM.H PREPARE.LOG GWMAIN.OBJ OEMSCN.OBJ GWBASIC.EXE )) {
    my($status, $out) = check(SKIP => $f);
    isnt $status, 0, "without $f: fail";
    like $out, qr{/a/build/\S*\Q$f\E: missing}, 'says so';
  }
};

subtest 'something empty in both builds' => sub {
  my($status, $out) = check(EMPTY => 'GWMAIN.OBJ');
  isnt $status, 0, 'fail';
  like $out, qr{analysis/GWMAIN\.OBJ: empty}, 'says so';
};

subtest 'a directory missing from both builds' => sub {
  my($status, $out) = check(NOOEM => 1);
  isnt $status, 0, 'fail';
  like $out, qr{build/oem: missing}, 'says so';
};

subtest 'an extra file in one build' => sub {
  my($status, $out) = check_with([ 'case $(CURDIR) in */a) touch build/oem/X.OBJ;; esac' ]);
  isnt $status, 0, 'fail';
  like $out, qr{oem/X\.OBJ: in one build only}, 'says so';
};

subtest 'a directory that cannot be read' => sub {
  plan skip_all => 'root reads anything' if $> == 0;
  my($status, $out) = check_with([ 'mkdir -p build/oem/locked', 'chmod 000 build/oem/locked' ]);
  isnt $status, 0, 'fail';
  like $out, qr{oem/locked: cannot read it}, 'says so';
  chmod 0755, "$work/a/build/oem/locked", "$work/longer/path/b/build/oem/locked";
};

subtest 'a build that fails' => sub {
  rename "$co/build/tools/jwasm", "$co/build/tools/x" or die;
  my($status, $out) = check();
  isnt $status, 0, 'fail';
  like $out, qr/the build in .*\/a failed/, 'says which';
  rename "$co/build/tools/x", "$co/build/tools/jwasm" or die;
};

subtest 'a work directory that is not safe to delete' => sub {
  my $populated = "$tmp/populated";
  write_file("$populated/keep", 'mine');
  write_file("$tmp/real/keep", 'mine');
  symlink "$tmp/real", "$tmp/link" or die;
  make_path("$co/scripts/out");
  # From outside, into the checkout but not build/: it would be copied.
  symlink "$co/scripts/out", "$tmp/into" or die;
  for([ $co, qr/refusing to overwrite the checkout/ ],
      [ "$co/..", qr/refusing to overwrite the checkout/ ],
      [ "$co/scripts/out", qr/must be under build\// ],
      [ "$tmp/into", qr/must be under build\// ],
      [ "$tmp/into/../../build/../scripts/out", qr/must be under build\// ],
      [ $populated, qr/not made by check-determinism/ ],
      [ "$tmp/link", qr/not a directory|not made by check-determinism/ ]) {
    my($dir, $why) = @$_;
    my($status, $out) = run({}, "$co/scripts/check-determinism", $dir);
    isnt $status, 0, "$dir: fail";
    like $out, $why, 'says why';
  }
  is read_file("$populated/keep"), 'mine', 'nothing deleted';
  is read_file("$tmp/real/keep"), 'mine', 'nor through the link';
  ok -e "$co/scripts/check-determinism", 'nor in the checkout';
};

subtest 'the work directory is not in the copies' => sub {
  # In the checkout's build/, and through a link from outside to there:
  # neither copy may hold the work directory, its archive or the other copy.
  symlink "$co/build", "$tmp/to-build" or die;
  my $was = $work;
  for my $w ("$co/build/det", "$tmp/to-build/det2") {
    $work = $w;
    my($status, $out) = check_with([ '! find . -name checkout.tar -o -name longer | grep .' ]);
    is $status, 0, "$w: pass" or diag $out;
    ok -e "$co/build/" . ($w =~ s{.*/}{}r) . '/checkout.tar', 'it was in the checkout\'s build/';
  }
  $work = $was;
};

subtest 'usage' => sub {
  my($status, $out) = run({}, "$co/scripts/check-determinism");
  isnt $status, 0, 'fail';
  like $out, qr/usage:/, 'says how';
};

done_testing;
