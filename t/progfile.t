use 5.042;
use warnings;
use Test::More;
use FindBin;
use File::Temp qw( tempdir );
use lib "$FindBin::Bin/lib";
use Fake qw( read_file run );

# The tokenised and protected programs PROGFILE runs are made by hand,
# by tests/bas/PROGFILE.pl: the files committed must be what it writes.
my $repo = "$FindBin::Bin/..";
my $dir = tempdir(CLEANUP => 1);
my ($rc, $out) = run({}, "$repo/tests/bas/PROGFILE.pl", $dir);
is $rc, 0, 'PROGFILE.pl runs' or diag $out;
for my $f (qw( PTOK.BAS PPROT.BAS )) {
  my $made = read_file("$dir/$f");
  ok read_file("$repo/tests/bas/PROGFILE/$f") eq $made, "$f is what PROGFILE.pl writes";
}
is substr(read_file("$dir/PTOK.BAS"), 0, 1), "\xFF", 'PTOK is tokenised';
is substr(read_file("$dir/PPROT.BAS"), 0, 1), "\xFE", 'PPROT is protected';

done_testing;
