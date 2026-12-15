use 5.042;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/lib", "$FindBin::Bin/../scripts/lib";
use Fake qw( checkout write_file read_file run );
use Digest::SHA qw( sha256_hex );
use Zip qw( read_zip );

# scripts/dist and scripts/check-dist, in a checkout made here that is a
# git repository of its own. Its GWBASIC.EXE is the reference build.
my $co = checkout('dist', 'check-dist', 'lib/Zip.pm');
my $EXE = "MZ\x00\x01\xFF";
my %src = (
  'VERSION' => "0.01\n",
  'LICENSE' => "MIT License\n\nCopyright (c) 2026 Someone\n",
  'NOTICE' => "GW-BASIC for GR-DOS\n\nTwo licenses.\n",
  'upstream/LICENSE' => "    MIT License\n\n    Copyright (c) Microsoft Corporation.\n",
  'dist/README.TXT' => "GW-BASIC \@VERSION\@\n\ncommit\n\@COMMIT\@.\n",
  'docs/reference-build.sha256' => sha256_hex($EXE) . "  GWBASIC.EXE\n",
);
write_file("$co/$_", $src{$_}) for keys %src;
write_file("$co/GWBASIC.EXE", $EXE);
write_file("$co/OTHER.EXE", 'MZ');
sub git (@args) {
  my ($rc, $out) = run({ GIT_AUTHOR_DATE => '2026-12-15T03:45:09Z', GIT_COMMITTER_DATE => '2026-12-15T03:45:09Z',
    GIT_AUTHOR_NAME => 'T', GIT_AUTHOR_EMAIL => 't@example.com', GIT_COMMITTER_NAME => 'T',
    GIT_COMMITTER_EMAIL => 't@example.com' }, 'git', '-C', $co, @args);
  $rc == 0 or die "git @args: $out";
  return $out =~ s/\n\z//r;
}
git('init', '-q');
git('add', 'VERSION', 'LICENSE', 'NOTICE', 'upstream', 'dist', 'docs', 'scripts');
git('commit', '-q', '-m', 'test');
my $head = git('rev-parse', 'HEAD');

sub dist ($env = {}, $exe = 'GWBASIC.EXE') {
  run($env, 'sh', '-c', 'cd "$1" && scripts/dist "$2" build/dist', 'sh', $co, $exe);
}
sub check ($exe = 'GWBASIC.EXE', @opt) {
  run({}, 'sh', '-c', 'cd "$1" && shift && scripts/check-dist "$@" build/dist', 'sh', $co, @opt, $exe);
}

# The entries of a zip: [ name, data ], in order.
sub entries ($zip) { map { [ $_->{name}, $_->{data} ] } read_zip($zip) }

# A zip of these entries, in this order, written by Info-ZIP as
# scripts/dist writes them.
my $n = 0;
sub zip_of ($zip, @e) {
  my $in = "$co/build/in" . $n++;
  write_file("$in/$_->[0]", $_->[1]) for @e;
  unlink $zip;
  system('sh', '-c', 'cd "$1" && shift && zip -q -X -D "$@"', 'sh', $in, $zip, map { $_->[0] } @e) == 0 or die "zip failed\n";
}

my $pkg = "$co/build/dist/gwbasic-0.01-dos.zip";
# A ZIP of nothing: its end record alone.
my $EMPTY_ZIP = "PK\x05\x06" . "\x00" x 18;

subtest 'the release files' => sub {
  my ($rc, $out) = dist();
  is $rc, 0, 'dist succeeds' or diag $out;
  my %e = map { $_->[0] => $_->[1] } my @e = entries($pkg);
  is_deeply [ map { $_->[0] } @e ], [ map { "GWBASIC/$_" } qw( GWBASIC.EXE GWBASIC.LIC LICENSE.TXT README.TXT ) ],
    'the package: one directory, four files';
  is $e{'GWBASIC/GWBASIC.EXE'}, "MZ\x00\x01\xFF", 'the EXE, byte for byte';
  is $e{'GWBASIC/GWBASIC.LIC'}, $src{LICENSE} =~ s/\n/\r\n/gr, 'LICENSE alone, in DOS text';
  like $e{'GWBASIC/LICENSE.TXT'}, qr/Two licenses\.\r\n.*Copyright \(c\) 2026 Someone\r\n.*    Copyright \(c\) Microsoft Corporation\.\r\n/s,
    'NOTICE, LICENSE and Microsoft\'s, indented as it is';
  is $e{'GWBASIC/README.TXT'}, "GW-BASIC 0.01\r\n\r\ncommit\r\n$head.\r\n", 'the README, version and commit filled in';
  like read_file("$pkg.sha256"), qr/\A[0-9a-f]{64}  gwbasic-0\.01-dos\.zip\n\z/, 'its SHA-256, as sha256sum writes it';
  my @s = map { $_->[0] } entries("$co/build/dist/gwbasic-0.01-src.zip");
  ok((grep { $_ eq 'gwbasic-0.01/upstream/LICENSE' } @s), 'the source, under gwbasic-0.01/');
  ok !(grep { /GWBASIC\.EXE/ } @s), 'only what git tracks';
  ($rc, $out) = check();
  is $rc, 0, 'check-dist passes' or diag $out;
};

subtest 'the same bytes every time' => sub {
  my %first = map { $_ => read_file("$co/build/dist/$_") } qw( gwbasic-0.01-dos.zip gwbasic-0.01-src.zip );
  my $same = sub ($what, $env) {
    utime undef, undef, "$co/GWBASIC.EXE";
    my ($rc, $out) = dist($env);
    is $rc, 0, "dist $what" or diag $out;
    is read_file("$co/build/dist/$_"), $first{$_}, "$_: the same" for sort keys %first;
  };
  $same->("in $_", { TZ => $_ }) for 'Asia/Tokyo', 'America/Denver';
  # Info-ZIP takes options from both: -0 would store, -1 compress less.
  $same->('with ZIP and ZIPOPT set', { ZIPOPT => '-0', ZIP => '-1' });
  git('config', 'core.autocrlf', 'true');
  $same->('with core.autocrlf', {});
  git('config', '--unset', 'core.autocrlf');
};

subtest 'a tree with changes' => sub {
  write_file("$co/NOTICE", "$src{NOTICE}More.\n");
  my ($rc, $out) = dist();
  is $rc, 0, 'dist succeeds';
  my %e = map { $_->[0] => $_->[1] } entries($pkg);
  like $e{'GWBASIC/README.TXT'}, qr/\Q$head\E, with changes it does not hold\./, 'the README says so';
  write_file("$co/NOTICE", $src{NOTICE});
};

subtest 'a version that is not one' => sub {
  write_file("$co/VERSION", "1.0\n");
  my ($rc, $out) = dist();
  isnt $rc, 0, 'dist fails';
  like $out, qr/VERSION: '1\.0' is not a version such as 0\.01/, 'says so';
  write_file("$co/VERSION", $src{VERSION});
  ($rc, $out) = dist();
  is $rc, 0, 'and passes again' or diag $out;
};

subtest 'check-dist refuses' => sub {
  my @good = entries($pkg);
  my $good = read_file($pkg);
  my $sha = read_file("$pkg.sha256");
  my $redo = sub (@e) { zip_of($pkg, @e); write_file("$pkg.sha256", sha256_hex(read_file($pkg)) . "  gwbasic-0.01-dos.zip\n") };
  my @cases = (
    [ 'another EXE', sub {}, 'OTHER.EXE', qr{GWBASIC/GWBASIC\.EXE: not OTHER\.EXE} ],
    [ 'a damaged package', sub {
        my $z = read_file($pkg);
        substr($z, 14, 1) ^.= "\x01";    # the first local header's CRC
        write_file($pkg, $z);
        write_file("$pkg.sha256", sha256_hex($z) . "  gwbasic-0.01-dos.zip\n");
      }, undef, qr{gwbasic-0\.01-dos\.zip: GWBASIC/GWBASIC\.EXE: its local header does not say what the central directory does} ],
    [ 'a SHA-256 that is not the package\'s', sub { write_file("$pkg.sha256", ('0' x 64) . "  gwbasic-0.01-dos.zip\n") }, undef,
      qr/\.sha256: not the package's SHA-256/ ],
    [ 'another file', sub { write_file("$co/build/dist/EXTRA", '') }, undef, qr/holds EXTRA gwbasic/ ],
    [ 'an entry more', sub { $redo->(@good, [ 'GWBASIC/MORE.TXT', "x\r\n" ]) }, undef, qr/holds .* GWBASIC\/MORE\.TXT, not/ ],
    [ 'a lower-case name', sub { $redo->(map { [ $_->[0] =~ s/README/readme/r, $_->[1] ] } @good) }, undef,
      qr{GWBASIC/readme\.TXT: not one directory, an 8\.3 name} ],
    [ 'a license that is not LICENSE', sub { $redo->(map { [ $_->[0], $_->[0] =~ /\.LIC\z/ ? "MIT\r\n" : $_->[1] ] } @good) },
      undef, qr{GWBASIC\.LIC: not LICENSE} ],
    [ 'notices left out', sub { $redo->(map { [ $_->[0], $_->[0] =~ /LICENSE\.TXT\z/ ? "none\r\n" : $_->[1] ] } @good) },
      undef, qr{LICENSE\.TXT: does not hold NOTICE.*LICENSE\.TXT: does not hold LICENSE.*does not hold upstream/LICENSE}s ],
    [ 'LF line ends', sub { $redo->(map { [ $_->[0], $_->[0] =~ /README/ ? $_->[1] =~ s/\r//gr : $_->[1] ] } @good) },
      undef, qr{README\.TXT: a line not ended by CR LF} ],
    [ 'a README line too long', sub { $redo->(map { [ $_->[0], $_->[0] =~ /README/ ? $_->[1] . ('x' x 80) . "\r\n" : $_->[1] ] } @good) },
      undef, qr{README\.TXT: a line longer than 79 characters.*README\.TXT: not dist/README\.TXT}s ],
    [ 'a README of another commit', sub { $redo->(map { [ $_->[0], $_->[0] =~ /README/ ? $_->[1] =~ s/$head/'0' x 40/er : $_->[1] ] } @good) },
      undef, qr{README\.TXT: not dist/README\.TXT for 0\.01 and HEAD} ],
    [ 'a source zip of other files', sub { zip_of("$co/build/dist/gwbasic-0.01-src.zip", [ 'gwbasic-0.01/VERSION', "0.01\n" ]) }, undef,
      qr/src\.zip: does not hold every file git tracks/ ],
    [ 'a source file changed, its name kept', sub {
        my $src = "$co/build/dist/gwbasic-0.01-src.zip";
        zip_of($src, map { [ $_->[0], $_->[0] =~ m{/NOTICE\z} ? "Not the NOTICE.\n" : $_->[1] ] } entries($src));
      }, undef, qr{src\.zip: gwbasic-0\.01/NOTICE: not git's blob at HEAD} ],
    # An empty zip is plain and intact, just its end record: it must
    # still be refused, for what it lacks, --release too.
    [ 'an empty package', sub {
        write_file($pkg, $EMPTY_ZIP);
        write_file("$pkg.sha256", sha256_hex($EMPTY_ZIP) . "  gwbasic-0.01-dos.zip\n");
      }, undef, qr{gwbasic-0\.01-dos\.zip: holds nothing, not GWBASIC/GWBASIC\.EXE}, 'release' ],
    [ 'an empty source zip', sub { write_file("$co/build/dist/gwbasic-0.01-src.zip", $EMPTY_ZIP) }, undef,
      qr/src\.zip: does not hold every file git tracks/, 'release' ],
  );
  for my $c (@cases) {
    my ($what, $break, $exe, $why, $release) = @$c;
    for my $opt ([], $release ? [ '--release' ] : ()) {
      my ($rc, $out) = dist();
      $rc == 0 or die $out;
      $break->();
      ($rc, $out) = check($exe // 'GWBASIC.EXE', @$opt);
      is $rc, 1, "$what: fails" . (@$opt ? ' with --release' : '');
      like $out, $why, 'says so';
    }
  }
};

subtest 'check-dist --release' => sub {
  my ($rc, $out) = dist();
  ($rc, $out) = check('GWBASIC.EXE', '--release');
  is $rc, 0, 'passes: HEAD, no changes, the reference build' or diag $out;
  like $out, qr/HEAD's and the reference build's, to release/, 'says so';

  write_file("$co/NOTICE", "$src{NOTICE}More.\n");
  ($rc, $out) = dist();
  ($rc, $out) = check('GWBASIC.EXE', '--release');
  is $rc, 1, 'a tree with changes: fails';
  like $out, qr/release: the checkout has changes git tracks.*M NOTICE/s, 'says so';
  like $out, qr/README\.TXT: not dist\/README\.TXT for 0\.01 and HEAD, $head with no changes/, 'and of the README';
  ($rc, $out) = check();
  is $rc, 0, 'which is good enough without --release' or diag $out;

  write_file("$co/NOTICE", $src{NOTICE});
  ($rc, $out) = check('GWBASIC.EXE', '--release');
  is $rc, 1, 'a package built with changes, checked without: fails';
  unlike $out, qr/the checkout has changes/, 'the checkout is clean';
  like $out, qr/README\.TXT: not dist\/README\.TXT .* with no changes/, 'but the README is not HEAD\'s';

  ($rc, $out) = dist({}, 'OTHER.EXE');
  ($rc, $out) = check('OTHER.EXE', '--release');
  is $rc, 1, 'not the reference build: fails';
  like $out, qr/release: OTHER\.EXE is not the reference build, ${\ sha256_hex($EXE) }/, 'says so';
  ($rc, $out) = check('OTHER.EXE');
  is $rc, 0, 'which is good enough without --release' or diag $out;
};

done_testing;
