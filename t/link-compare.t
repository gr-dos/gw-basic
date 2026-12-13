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
  run({ %env, %more }, "$co/scripts/link-compare", "$co/symbols.md", $masm, $jwasm, "$co/build/work");
}

subtest 'identical objects' => sub {
  my ($status, $out) = compare(objs(A => 'a', B => 'b'));
  is $status, 0, 'pass' or diag $out;
  like $out, qr/identical executables \(\d+ bytes, 2 modules\)/, 'says so';
  like read_file("$co/build/work/masm/TRIAL.EXE"), qr/^ab.*FOO.*BAR/s,
    'objects linked in order, then the stand-ins';
};

subtest 'different objects' => sub {
  my ($status, $out) = compare(objs(A => 'a', B => { masm => 'b', jwasm => 'c' }));
  isnt $status, 0, 'fail';
  like $out, qr/executables differ/, 'says so';
};

subtest 'different modules' => sub {
  my ($status, $out) = compare(objs(A => 'a', B => { masm => 'b' }));
  isnt $status, 0, 'fail';
  like $out, qr/hold different modules/, 'says so';
};

subtest 'no objects' => sub {
  my ($masm, $jwasm) = objs();
  make_path($masm, $jwasm);
  my ($status, $out) = compare($masm, $jwasm);
  isnt $status, 0, 'fail';
  like $out, qr/no objects/, 'says so';

  ($status, $out) = compare("$co/missing", $jwasm);
  isnt $status, 0, 'a missing directory fails';
};

subtest 'linker failure' => sub {
  my ($status, $out) = compare(objs(A => 'a'), FAKE_WLINK_FAIL => 1);
  isnt $status, 0, 'fail';
  like $out, qr/E2028.*\n.*masm link failed/s, "shows the linker's output";
};

subtest 'unsafe work directories are refused' => sub {
  my ($masm, $jwasm) = objs(A => 'a');
  write_file("$co/upstream/GWMAIN.ASM", 'source');
  write_file("$co/build/mine/keep", 'mine');
  for([ $co, 'the checkout' ], [ "$co/upstream", 'upstream/' ], [ "$co/build/mine", 'an unmarked directory' ]) {
    my ($dir, $name) = @$_;
    my ($status, $out) = run({ %env }, "$co/scripts/link-compare", "$co/symbols.md", $masm, $jwasm, $dir);
    isnt $status, 0, "refuses $name";
    like $out, qr/^link-compare: /m, 'says so';
  }
  is read_file("$co/upstream/GWMAIN.ASM"), 'source', 'upstream untouched';
  is read_file("$co/build/mine/keep"), 'mine', 'unmarked directory untouched';
};

done_testing;
