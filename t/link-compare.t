use 5.042;
use warnings;
use Test::More;
use File::Path qw( make_path );
use FindBin;
use lib "$FindBin::Bin/lib";
use Fake qw( checkout write_file read_file run fake );

# scripts/link-compare in a fake checkout, linking through the real
# scripts/link-gwbasic with t/fake/wlink, whose "executable" is the listed
# objects concatenated, and t/fake's GR-DOS scripts, which wrap it in
# "LINK(" and ")".
my $co = checkout('link-compare', 'link-gwbasic', 'lib/link-order.sh');
fake('wlink', "$co/watcom/binl64/wlink");
fake($_, "$co/gr-dos/scripts/$_") for qw( mslink-layout msexe );
my %env = (WATCOM => "$co/watcom", GRDOS => "$co/gr-dos");

# The prepared source, as few modules as the link order allows, and ours.
my $src = "$co/build/src";
write_file("$src/$_", '') for qw( GWDATA.ASM B.ASM ITSA86.ASM BIBOOT.ASM X.H );
my $oem = "$co/src/oem";
write_file("$oem/OEMA.ASM", '');

my %good = (GWDATA => 'g', B => 'b', ITSA86 => 'i', BIBOOT => 'z');

# Four object directories, MASM's and JWasm's for each source directory,
# holding the given objects. A value that is a hash gives each set its own.
sub objs (%objs) {
  state $n = 0;
  $n++;
  my @dirs;
  for my $set (qw( masm jwasm )) {
    for my $part (qw( ms oem )) {
      my $dir = "$co/obj$n/$set/$part";
      make_path($dir);
      push @dirs, $dir;
    }
    for my $m (sort keys %objs) {
      my $data = $objs{$m};
      $data = $data->{$set} if ref $data;
      next unless defined $data;
      write_file("$co/obj$n/$set/" . ($m =~ /^OEM/ ? 'oem' : 'ms') . "/$m.OBJ", $data);
    }
  }
  return @dirs;    # masm ms, masm oem, jwasm ms, jwasm oem
}

sub compare ($dirs, %more) {
  run({ %env, %more }, "$co/scripts/link-compare", $src, $oem, @$dirs, "$co/build/work");
}

subtest 'identical objects' => sub {
  my ($status, $out) = compare([ objs(%good, OEMA => 'o') ]);
  is $status, 0, 'pass' or diag $out;
  like $out, qr/identical executables \(11 bytes, 4 \+ 1 modules\)/, 'says so';
  is read_file("$co/build/work/masm/GWBASIC.EXE"), 'LINK(gboiz)', 'linked in start-up order';
};

subtest 'different objects' => sub {
  my ($status, $out) = compare([ objs(%good, OEMA => { masm => 'oxx', jwasm => 'pxx' }) ]);
  isnt $status, 0, 'fail';
  like $out, qr/executables differ: MASM's is (\d+) bytes, JWasm's \1; 1 of the first \1 bytes differ/,
    'same size: counts the differing bytes';

  ($status, $out) = compare([ objs(%good, B => { masm => 'b', jwasm => 'bxy' }, OEMA => 'o') ]);
  isnt $status, 0, 'longer: fail';
  like $out, qr/MASM's is (\d+) bytes, JWasm's (\d+); \d+ of the first \1 bytes differ/,
    'different sizes: reports both, and counts within the shorter';
  my ($m, $j) = $out =~ /MASM's is (\d+) bytes, JWasm's (\d+)/;
  is $j - $m, 2, 'sizes are right';
};

subtest 'inventories must match the sources' => sub {
  my %bad = (
    'the same module missing from both' => [ { %good, B => undef, OEMA => 'o' },      qr/masm\/ms does not hold.*\n  missing: B\.OBJ/ ],
    'a module missing from one'        => [ { %good, B => { masm => 'b' }, OEMA => 'o' }, qr/jwasm\/ms does not hold.*\n  missing: B\.OBJ/ ],
    'an extra module'                  => [ { %good, C => 'c', OEMA => 'o' },          qr/masm\/ms does not hold.*\n  extra: C\.OBJ/ ],
    'one of ours missing'              => [ { %good },                                 qr/masm\/oem does not hold.*\n  missing: OEMA\.OBJ/ ],
    'one of ours extra'                => [ { %good, OEMA => 'o', OEMB => 'p' },       qr/masm\/oem does not hold.*\n  extra: OEMB\.OBJ/ ],
  );
  for my $name (sort keys %bad) {
    my ($objs, $re) = $bad{$name}->@*;
    my ($status, $out) = compare([ objs(%$objs) ]);
    isnt $status, 0, "$name: fails";
    like $out, $re, "$name: says which";
  }

  my @dirs = objs();
  my ($status, $out) = compare(\@dirs);
  isnt $status, 0, 'no objects: fails';
  like $out, qr/missing: B\.OBJ\n  missing: BIBOOT\.OBJ/, 'no objects: says which';

  $dirs[0] = "$co/missing";
  ($status, $out) = compare(\@dirs);
  isnt $status, 0, 'a missing directory fails';
};

subtest 'linker failure' => sub {
  my ($status, $out) = compare([ objs(%good, OEMA => 'o') ], FAKE_WLINK_FAIL => 1);
  isnt $status, 0, 'fail';
  like $out, qr/E2028.*\n.*link failed.*\n.*link of MASM's objects failed/s, "shows the linker's output";
};

subtest 'unsafe work directories are refused' => sub {
  my @dirs = objs(%good, OEMA => 'o');
  write_file("$co/upstream/GWMAIN.ASM", 'source');
  write_file("$co/build/mine/keep", 'mine');
  for([ $co, 'the checkout' ], [ "$co/upstream", 'upstream/' ], [ "$co/build/mine", 'an unmarked directory' ]) {
    my ($dir, $name) = @$_;
    my ($status, $out) = run({ %env }, "$co/scripts/link-compare", $src, $oem, @dirs, $dir);
    isnt $status, 0, "refuses $name";
    like $out, qr/^link-compare: /m, 'says so';
  }
  is read_file("$co/upstream/GWMAIN.ASM"), 'source', 'upstream untouched';
  is read_file("$co/build/mine/keep"), 'mine', 'unmarked directory untouched';
};

done_testing;
