use 5.042;
use warnings;
use Test::More;
use File::Temp qw( tempdir );
use FindBin;
use lib "$FindBin::Bin/../scripts/lib";
use OutDir qw( check_outdir reset_outdir );

sub touch ($path, $data = '') {
  open my $fh, '>', $path or die "$path: $!";
  print $fh $data;
  close $fh or die;
}

# A fake checkout, with directories of every kind an output path could name.
my $top = tempdir(CLEANUP => 1);
my $co = "$top/checkout";
mkdir $_ for $co, "$co/upstream", "$co/build", "$co/build/src", "$co/build/empty",
  "$co/build/full", "$co/build/other";
touch("$co/upstream/GWMAIN.ASM");
touch("$co/build/src/.tool");
touch("$co/build/src/OLD.ASM");
touch("$co/build/full/keep");
touch("$co/build/other/.other-tool");
touch("$co/build/other/keep");
touch("$co/build/file");
symlink "$co/upstream", "$co/build/link" or die;

my $outside = tempdir(CLEANUP => 1);
touch("$outside/keep");

my %refused = (
  'the checkout'                => [ $co,                       qr/checkout or a directory above/ ],
  'checkout with trailing /'    => [ "$co/",                    qr/checkout or a directory above/ ],
  'checkout through ..'         => [ "$co/upstream/..",         qr/checkout or a directory above/ ],
  'an ancestor'                 => [ $top,                      qr/checkout or a directory above/ ],
  'the root'                    => [ '/',                       qr/checkout or a directory above/ ],
  'upstream/'                   => [ "$co/upstream",            qr/under build/ ],
  'inside upstream/'            => [ "$co/upstream/new",        qr/under build/ ],
  'symlink to upstream/'        => [ "$co/build/link",          qr/under build/ ],
  'build/ itself'               => [ "$co/build",               qr/under build/ ],
  'non-empty without marker'    => [ "$co/build/full",          qr/not made by tool \(no \.tool\)/ ],
  "another tool's directory"    => [ "$co/build/other",         qr/no \.tool/ ],
  'a file'                      => [ "$co/build/file",          qr/not a directory/ ],
  '.. below a missing dir'      => [ "$co/build/new/../../upstream", qr/not allowed/ ],
  'outside, without marker'     => [ $outside,                  qr/no \.tool/ ],
);

subtest 'check_outdir and reset_outdir refuse unsafe directories' => sub {
  for my $name (sort keys %refused) {
    my ($dir, $re) = $refused{$name}->@*;
    eval { check_outdir($dir, 'tool', $co) };
    like $@, $re, "check_outdir refuses $name";
    eval { reset_outdir($dir, 'tool', $co) };
    like $@, $re, "reset_outdir refuses $name";
  }
  ok -e "$co/upstream/GWMAIN.ASM", 'upstream untouched';
  ok -e "$co/build/full/keep",     'unmarked directory untouched';
  ok -e "$co/build/other/keep",    "another tool's directory untouched";
  ok -e "$outside/keep",           'outside directory untouched';
};

subtest 'reset_outdir remakes its own directories' => sub {
  is reset_outdir("$co/build/src", 'tool', $co), "$co/build/src", 'a directory it made';
  ok !-e "$co/build/src/OLD.ASM", 'old contents deleted';
  ok -f "$co/build/src/.tool", 'marker written';

  is reset_outdir("$co/build/empty", 'tool', $co), "$co/build/empty", 'an empty directory';
  ok -f "$co/build/empty/.tool", 'marker written';

  is reset_outdir("$co/build/new/deep", 'tool', $co), "$co/build/new/deep", 'a missing directory';
  ok -f "$co/build/new/deep/.tool", 'marker written';
};

subtest 'scripts/reset-outdir' => sub {
  # The command uses the real checkout, so only test outside it.
  my $dir = tempdir(CLEANUP => 1);
  my $out = qx{"$FindBin::Bin/../scripts/reset-outdir" tool "$dir/out" 2>&1};
  is $?, 0, 'makes a new directory' or diag $out;
  is $out, "$dir/out\n", 'prints its path';
  ok -f "$dir/out/.tool", 'marker written';

  touch("$dir/keep");
  $out = qx{"$FindBin::Bin/../scripts/reset-outdir" tool "$dir" 2>&1};
  isnt $?, 0, 'refuses an unmarked directory';
  like $out, qr/^tool: .*no \.tool/, 'says why';
  ok -e "$dir/keep", 'nothing deleted';

  $out = qx{"$FindBin::Bin/../scripts/reset-outdir" tool "$FindBin::Bin/../upstream" 2>&1};
  isnt $?, 0, 'refuses upstream/ of the real checkout';
  ok -e "$FindBin::Bin/../upstream/GWMAIN.ASM", 'upstream untouched';
};

done_testing;
