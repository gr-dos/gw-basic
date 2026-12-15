use 5.042;
use warnings;
use Test::More;
use FindBin;
use File::Temp qw( tempdir );
use IO::Compress::Zip qw( $ZipError );
use lib "$FindBin::Bin/lib";
use Fake qw( write_file );

# scripts/run-tests checks its tests and their fixtures before it builds
# or boots anything; booting is make run-tests's and make harness-test's.

my $run = "$FindBin::Bin/../scripts/run-tests";

# run-tests on a corpus of FILES (name => content): its exit status and output.
sub run_on (%files) {
  my $dir = tempdir(CLEANUP => 1);
  write_file("$dir/t/$_", $files{$_}) for sort keys %files;
  write_file("$dir/GWBASIC.EXE", 'MZ');
  my $out = qx{"$^X" "$run" "$dir/GWBASIC.EXE" "$dir/t" "$dir/out" 2>&1};
  return ($? >> 8, $out, -e "$dir/out");
}

my %ok = ('A.BAS' => "10 SYSTEM\n", 'A.OUT' => '');

subtest 'a fixture named as the test program' => sub {
  my ($status, $out, $made) = run_on(%ok, 'A/A.BAS' => "10 PRINT 1\n");
  isnt $status, 0, 'fails';
  like $out, qr{/t/A/A\.BAS: a fixture cannot be the test program}, 'says so';
  ok !$made, 'before making anything';
};

subtest 'a fixture DOS cannot name' => sub {
  my ($status, $out, $made) = run_on(%ok, 'A/data.txt' => '');
  isnt $status, 0, 'fails';
  like $out, qr{/t/A/data\.txt: not an 8\.3 upper-case file}, 'says so';
  ok !$made, 'before making anything';
};

subtest 'a fixture named as a saved screen' => sub {
  for my $f ('ONE.SCR', 'ONE.VID') {
    my ($status, $out, $made) = run_on(%ok, "A/$f" => '', 'A-ONE.png' => '');
    isnt $status, 0, "$f fails";
    like $out, qr{/t/A/\Q$f\E: a fixture cannot be a saved screen}, 'says so';
    ok !$made, 'before making anything';
  }
};

subtest 'a golden misnamed' => sub {
  my ($status, $out, $made) = run_on(%ok, 'A.png' => '');
  isnt $status, 0, 'fails';
  like $out, qr{/t/A\.png: not NAME-SNAP\.png}, 'says so';
  ok !$made, 'before making anything';
};

subtest 'a golden of no test' => sub {
  my ($status, $out, $made) = run_on(%ok, 'B-SNAP.png' => '');
  isnt $status, 0, 'fails';
  like $out, qr{/t/B-SNAP\.png: no test B\.BAS}, 'says so';
  ok !$made, 'before making anything';
};

subtest 'no .OUT' => sub {
  my ($status, $out) = run_on('A.BAS' => "10 SYSTEM\n");
  isnt $status, 0, 'fails';
  like $out, qr{/t/A\.OUT: not found}, 'says so';
};

# run-tests on the corpus %ok, given a package zip of ENTRIES (name =>
# content), or of these bytes.
sub run_package ($entries) {
  my $dir = tempdir(CLEANUP => 1);
  write_file("$dir/t/$_", $ok{$_}) for sort keys %ok;
  my $zip = "$dir/gwbasic-0.01-dos.zip";
  if(ref $entries) {
    my ($first, @rest) = sort keys %$entries;
    my $z = IO::Compress::Zip->new($zip, Name => $first) or die $ZipError;
    $z->print($entries->{$first});
    for my $name (@rest) {
      $z->newStream(Name => $name) or die $ZipError;
      $z->print($entries->{$name});
    }
    $z->close or die $ZipError;
  }
  else { write_file($zip, $entries) }
  my $out = qx{"$^X" "$run" "$zip" "$dir/t" "$dir/out" 2>&1};
  return ($? >> 8, $out, -e "$dir/out");
}

subtest 'a package that is not one' => sub {
  for my $case (
    [ 'not a zip', 'MZ', qr/not a zip/ ],
    [ 'two directories', { 'GWBASIC/GWBASIC.EXE' => 'MZ', 'OTHER/README.TXT' => '' }, qr/not one directory\n/ ],
    [ 'no GWBASIC.EXE', { 'GWBASIC/BASIC.EXE' => 'MZ' }, qr{no GWBASIC/GWBASIC\.EXE} ],
    [ 'a file at the root', { 'GWBASIC.EXE' => 'MZ' }, qr{GWBASIC\.EXE: not one directory and an 8\.3 upper-case file} ],
    [ 'a lower-case name', { 'GWBASIC/GWBASIC.EXE' => 'MZ', 'GWBASIC/readme.txt' => '' }, qr{readme\.txt: not one directory} ],
  ) {
    my ($what, $entries, $why) = @$case;
    my ($status, $out, $made) = run_package($entries);
    isnt $status, 0, "$what: fails";
    like $out, $why, 'says so';
    ok !$made, 'before making anything';
  }
};

done_testing;
