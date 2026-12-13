use 5.042;
use warnings;
use Test::More;
use File::Path qw( make_path );
use FindBin;
use lib "$FindBin::Bin/lib";
use Fake qw( checkout write_file read_file run fake );

# scripts/link-compare in a fake checkout, with t/fake/jwasm as the
# assembler and t/fake/wlink as the linker.
my $co = checkout('link-compare');
fake('jwasm', "$co/bin/jwasm");
fake('wlink', "$co/watcom/binl64/wlink");
my %env = (JWASM_EXE => "$co/bin/jwasm", WATCOM => "$co/watcom");

write_file("$co/symbols.md", "| `FOO` | routine | A |\n| `BAR` | routine | B |\n");
# The prepared source: modules A and B.
my $src = "$co/build/src";
write_file("$src/$_", '') for qw( A.ASM B.ASM X.H );

# Two object directories with the given contents.
sub objs (%objs) {
  state $n = 0;
  $n++;
  for my $set (qw( masm jwasm )) {
    for my $m (sort keys %objs) {
      my $data = $objs{$m};
      $data = $data->{$set} if ref $data;
      write_file("$co/obj$n/$set/$m.OBJ", $data) if defined $data;
    }
  }
  return ("$co/obj$n/masm", "$co/obj$n/jwasm");
}

sub compare ($masm, $jwasm, %more) {
  run({ %env, %more }, "$co/scripts/link-compare", "$co/symbols.md", $src, $masm, $jwasm, "$co/build/work");
}

subtest 'identical objects' => sub {
  my ($status, $out) = compare(objs(A => 'a', B => 'b'));
  is $status, 0, 'pass' or diag $out;
  like $out, qr/identical executables \(\d+ bytes, 2 modules\)/, 'says so';
  like read_file("$co/build/work/masm/TRIAL.EXE"), qr/^ab.*FOO.*BAR/s,
    'objects linked in order, then the stand-ins';
};

subtest "the caller's JWASM does not reach jwasm" => sub {
  # t/fake/jwasm fails if JWASM is set, as the real one would take options from it.
  my ($status, $out) = compare(objs(A => 'a', B => 'b'), JWASM => '-Zf');
  is $status, 0, 'pass' or diag $out;
};

subtest 'different objects' => sub {
  my ($status, $out) = compare(objs(A => 'a', B => { masm => 'bxx', jwasm => 'cxx' }));
  isnt $status, 0, 'fail';
  like $out, qr/executables differ: MASM's is (\d+) bytes, JWasm's \1; 1 of the first \1 bytes differ/,
    'same size: counts the differing bytes';

  ($status, $out) = compare(objs(A => 'a', B => { masm => 'b', jwasm => 'bxy' }));
  isnt $status, 0, 'longer: fail';
  like $out, qr/MASM's is (\d+) bytes, JWasm's (\d+); \d+ of the first \1 bytes differ/,
    'different sizes: reports both, and counts within the shorter';
  my ($m, $j) = $out =~ /MASM's is (\d+) bytes, JWasm's (\d+)/;
  is $j - $m, 2, 'sizes are right';
};

subtest 'inventories must match the source' => sub {
  my %bad = (
    'the same module missing from both' => [ { A => 'a' },                           qr/obj\d+\/masm does not hold.*\n  missing: B\.OBJ/ ],
    'a module missing from one'        => [ { A => 'a', B => { masm => 'b' } },     qr/jwasm does not hold.*\n  missing: B\.OBJ/ ],
    'an extra module'                  => [ { A => 'a', B => 'b', C => 'c' },       qr/masm does not hold.*\n  extra: C\.OBJ/ ],
  );
  for my $name (sort keys %bad) {
    my ($objs, $re) = $bad{$name}->@*;
    my ($status, $out) = compare(objs(%$objs));
    isnt $status, 0, "$name: fails";
    like $out, $re, "$name: says which";
  }

  my ($masm, $jwasm) = objs();
  make_path($masm, $jwasm);
  my ($status, $out) = compare($masm, $jwasm);
  isnt $status, 0, 'no objects: fails';
  like $out, qr/missing: A\.OBJ\n  missing: B\.OBJ/, 'no objects: says which';

  ($status, $out) = compare("$co/missing", $jwasm);
  isnt $status, 0, 'a missing directory fails';
};

subtest 'linker failure' => sub {
  my ($status, $out) = compare(objs(A => 'a', B => 'b'), FAKE_WLINK_FAIL => 1);
  isnt $status, 0, 'fail';
  like $out, qr/E2028.*\n.*masm link failed/s, "shows the linker's output";
};

subtest 'unsafe work directories are refused' => sub {
  my ($masm, $jwasm) = objs(A => 'a', B => 'b');
  write_file("$co/upstream/GWMAIN.ASM", 'source');
  write_file("$co/build/mine/keep", 'mine');
  for([ $co, 'the checkout' ], [ "$co/upstream", 'upstream/' ], [ "$co/build/mine", 'an unmarked directory' ]) {
    my ($dir, $name) = @$_;
    my ($status, $out) = run({ %env }, "$co/scripts/link-compare", "$co/symbols.md", $src, $masm, $jwasm, $dir);
    isnt $status, 0, "refuses $name";
    like $out, qr/^link-compare: /m, 'says so';
  }
  is read_file("$co/upstream/GWMAIN.ASM"), 'source', 'upstream untouched';
  is read_file("$co/build/mine/keep"), 'mine', 'unmarked directory untouched';
};

done_testing;
