use 5.042;
use warnings;
use Test::More;
use File::Temp qw( tempdir );
use FindBin;
use lib "$FindBin::Bin/lib";
use Fake qw( checkout write_file read_file run );

# scripts/check-determinism in a fake checkout whose Makefile stands in for
# the build: `make gwbasic` writes a file of each kind compared, each
# holding $(OUT).
my $co = checkout('check-determinism');
write_file("$co/build/tools/jwasm", 'a tool');
write_file("$co/Makefile", <<'MAKE');
OUT ?= same
gwbasic:
	mkdir -p build/src build/analysis build/oem
	echo $(OUT) > build/src/GWMAIN.ASM
	echo $(OUT) > build/analysis/GWMAIN.OBJ
	echo $(OUT) > build/oem/OEMSCN.OBJ
	echo $(OUT) > build/GWBASIC.EXE
	test -f build/tools/jwasm
MAKE
my $work = tempdir(CLEANUP => 1);

subtest 'the same build twice' => sub {
  my($status, $out) = run({}, "$co/scripts/check-determinism", "$work/det");
  is $status, 0, 'pass' or diag $out;
  like $out, qr/two clean builds are identical: prepared tree, 2 objects and GWBASIC\.EXE \(5 bytes\)/,
    'says what it compared';
  ok -e "$work/det/a/Makefile", 'built in a copy';
  ok !-e "$co/build/GWBASIC.EXE", 'not in the checkout';
};

subtest 'a build that depends on where it is' => sub {
  my($status, $out) = run({ OUT => '$(CURDIR)' }, "$co/scripts/check-determinism", "$work/det");
  isnt $status, 0, 'fail';
  like $out, qr/differs: GWMAIN\.ASM/, 'the prepared tree';
  like $out, qr/differs: GWMAIN\.OBJ/, 'an object';
  like $out, qr/GWBASIC\.EXE.*differ/, 'the executable';
};

subtest 'a build that fails' => sub {
  write_file("$co/build/tools/jwasm", '');
  unlink "$co/build/tools/jwasm";
  my($status, $out) = run({}, "$co/scripts/check-determinism", "$work/det");
  isnt $status, 0, 'fail';
  like $out, qr/the build in .*a failed/, 'says which';
};

subtest 'usage' => sub {
  my($status, $out) = run({}, "$co/scripts/check-determinism");
  isnt $status, 0, 'fail';
  like $out, qr/usage:/, 'says how';
};

done_testing;
