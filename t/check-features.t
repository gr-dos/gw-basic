use 5.042;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/lib";
use Fake qw( checkout write_file run );

# scripts/check-features on a small matrix and tests made here.
my $co = checkout('check-features');

sub check ($matrix, %tests) {
  my $dir = "$co/case" . int rand 1e9;
  write_file("$dir/features.md", $matrix);
  write_file("$dir/bas/$_.BAS", $tests{$_}) for keys %tests;
  return run({}, "$co/scripts/check-features", "$dir/features.md", "$dir/bas");
}

my $head = "# Matrix\n\n| Statement | Status | Test | Notes |\n| --- | --- | --- | --- |\n";

subtest 'a good matrix' => sub {
  my ($rc, $out) = check($head . "| `PRINT` | in | ONE, TWO | |\n| `BEEP` | stub | TWO | |\n"
    . "\n| Operator | Status | Test |\n| --- | --- | --- |\n| `+` `MOD` | in | ONE |\n\nText.\n",
    ONE => "10 print 1 mod 2\n", TWO => "10 PRINT: BEEP\n");
  is $rc, 0, 'passes' or diag $out;
  like $out, qr/3 rows/, 'counts the rows of both tables';
};

subtest 'a table without Status and Test is not read' => sub {
  my ($rc, $out) = check("| Word | Meaning |\n| --- | --- |\n| `X` | nothing |\n\n" . $head
    . "| `END` | in | ONE | |\n", ONE => "10 END\n");
  is $rc, 0, 'passes' or diag $out;
  like $out, qr/1 rows/, 'counts only the matrix';
};

subtest 'what is wrong' => sub {
  my ($rc, $out) = check($head . join('',
    "| `END` | maybe | ONE | |\n",
    "| `GOTO` | in | NONE | |\n",
    "| `GOSUB` | in | every test | |\n",
    "| `RETURN` | in | | |\n",
    "| `KEY n,` | in | ONE | |\n",
    "| `LPT3:` | stub | ONE | |\n"), ONE => "10 END: KEYS=1: OPEN \"LPT1:\"\n");
  is $rc, 1, 'fails';
  like $out, qr/:5: status 'maybe' is not in, stub or out/, 'a status';
  like $out, qr{:6: no test \S+/bas/NONE\.BAS}, 'a test that is not there';
  like $out, qr/:7: 'every test' is not a test name/, 'not a name';
  like $out, qr/:8: no test$/m, 'no test';
  like $out, qr/:9: KEY is in none of ONE/, 'a word only inside another';
  like $out, qr/:10: LPT3 is in none of ONE/, 'a device the test does not open';
};

subtest 'no matrix' => sub {
  my ($rc, $out) = check("# Nothing\n");
  is $rc, 1, 'fails';
  like $out, qr/no table with Status and Test columns/, 'says so';
};

done_testing;
