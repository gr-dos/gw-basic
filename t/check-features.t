use 5.042;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/lib";
use Fake qw( checkout write_file run );

# scripts/check-features on a small matrix, tests and upstream made here.
my $co = checkout('check-features');

# An upstream that knows these words, and these devices: KYBD:, LPT1:,
# LPT2: and COM1:.
my @WORDS = qw( PRINT USING LINE INPUT KEY ON OFF REM DATA DEF FN END );
my $IBMRES = join '', "STMDSP:\r\n\tR\tEND\r\nALPTAB:\r\n\tDW\tOFFSET ATAB\r\n",
  map { "\tQ\t$_\r\n" } @WORDS;
my $GIOTBL = <<'EOF';
NDEV	MACRO	NAM,DSPADR,INIADR,TRMADR,N
	DEV	NAM&N,DSPADR,INIADR,TRMADR
ENDM
NAMES	MACRO
	DEV	KYBD,KYBDSP,KYBINI,KYBTRM	;Keyboard
	NLPT=0
REPT	NMLPT
	NLPT=NLPT+1
	NDEV	LPT,LPTDSP,LPTINI,LPTTRM,%NLPT
ENDM
	NCAS=0
REPT	GWCASS
	NCAS=NCAS+1
	NDEV	CAS,CASDSP,CASINI,CASTRM,%NCAS
ENDM
	NCOM=0
REPT	NMCOMT
	NCOM=NCOM+1
	NDEV	COM,COMDSP,COMINI,COMTRM,%NCOM
ENDM
ENDM
EOF
my $OEM = "\tNMLPT=2\t\t;printers\r\n\tNMCOMT=1\r\n\tGWCASS=0\r\n";

my $HEAD = "# Matrix\n\n| Statement | Status | Test | Notes |\n| --- | --- | --- | --- |\n";
# Rows naming every word and device, each used by test ALL.
my $ALL_ROWS = join '', map { "| $_ | in | ALL | |\n" }
  '`PRINT`', '`PRINT USING`', '`LINE INPUT`', '`INPUT`', '`KEY ON`/`OFF`', '`DEF FN`', '`END`', '`REM`',
  '`DATA`', '`KYBD:`', '`LPT1:`, `LPT2:`', '`COM1:`';
my $ALL = join '', map { "$_\n" }
  '10 PRINT 1: PRINT USING "#";2: LINE INPUT A$: INPUT B', '20 KEY ON: KEY OFF: DEF FNA(X)=X: REM',
  '30 DATA 1', '40 OPEN "KYBD:" AS 1: OPEN "LPT1:" AS 2: OPEN "LPT2:" AS 3: OPEN "COM1:" AS 4', '50 END';

sub check ($matrix, %files) {
  my $dir = "$co/case" . int rand 1e9;
  write_file("$dir/features.md", $matrix);
  write_file("$dir/up/IBMRES.ASM", $files{ibmres} // $IBMRES);
  write_file("$dir/up/GIOTBL.ASM", $GIOTBL);
  write_file("$dir/up/OEM.H", $OEM);
  write_file("$dir/bas/ALL.BAS", $ALL);
  write_file("$dir/bas/$_", $files{$_}) for grep { /\./ } keys %files;
  return run({}, "$co/scripts/check-features", "$dir/features.md", "$dir/bas", "$dir/up");
}

subtest 'a good matrix' => sub {
  my ($rc, $out) = check($HEAD . $ALL_ROWS);
  is $rc, 0, 'passes' or diag $out;
  like $out, qr/12 rows, 12 words and 4 devices/, 'counts the rows, words and devices';
};

subtest 'the rows' => sub {
  my ($rc, $out) = check($HEAD . $ALL_ROWS . join('',
    "| `END` | maybe | ALL | |\n",
    "| `END` | in | NONE | |\n",
    "| `END` | in | every test | |\n",
    "| `END` | in | | |\n",
    "| END | in | ALL | |\n",
    "| *Disk files* | in | ALL | |\n"));
  is $rc, 1, 'fails';
  like $out, qr/:21: no `form` in the first column, nor \*a description\*/, 'a row with no form';
  unlike $out, qr/:22:/, 'a description needs none';
  like $out, qr/:17: status 'maybe' is not in, stub or out/, 'a status';
  like $out, qr{:18: no test \S+/bas/NONE\.BAS}, 'a test that is not there';
  like $out, qr/:19: 'every test' is not a test name/, 'not a name';
  like $out, qr/:20: no test$/m, 'no test';
};

subtest 'upstream: a word or device with no row' => sub {
  my $rows = $ALL_ROWS =~ s/\| `DEF FN` \| in \| ALL \| \|\n//r =~ s/, `LPT2:`//r;
  my ($rc, $out) = check($HEAD . $rows);
  is $rc, 1, 'fails';
  like $out, qr/: DEF, a word of IBMRES\.ASM, is in no row/, 'a word';
  like $out, qr/: FN, a word of IBMRES\.ASM/, 'each word';
  like $out, qr/: LPT2:, a device of GIOTBL\.ASM, is in no row/, 'a device, counted from OEM.H';
  unlike $out, qr/CAS1:/, 'none where OEM.H counts 0';
  ($rc, $out) = check("$HEAD$rows\n## Not in this dialect\n\nThese: `DEF`, `FN`, `LPT2`.\n");
  like $out, qr/LPT2:, a device/, 'a device must have a row';
  unlike $out, qr/DEF, a word|FN, a word/, 'a word not in this dialect is listed';
};

subtest 'not in comments, DATA or strings' => sub {
  my ($rc, $out) = check($HEAD . $ALL_ROWS . join('',
    "| `END` | in | COMMENT | |\n", "| `END` | in | QUOTED | |\n", "| `END` | in | INDATA | |\n",
    "| `KYBD:` | in | DEVCODE | |\n"),
    'COMMENT.BAS' => "10 ' END\n20 REM END\n30 PRINT 1: REM END\n",
    'QUOTED.BAS' => "10 PRINT \"END\"\n",
    'INDATA.BAS' => "10 DATA END,\"END\"\n",
    'DEVCODE.BAS' => "10 KYBD=1: PRINT KYBD\n");
  is $rc, 1, 'fails';
  like $out, qr/:17: `END` is used in none of COMMENT/, 'a comment';
  like $out, qr/:18: `END` is used in none of QUOTED/, 'a string';
  like $out, qr/:19: `END` is used in none of INDATA/, 'DATA';
  like $out, qr/:20: `KYBD:` is used in none of DEVCODE/, 'a device only as a name in code';
};

subtest 'what counts' => sub {
  my ($rc, $out) = check($HEAD . $ALL_ROWS . join('',
    "| `END` | in | TYPED | |\n", "| `END` | in | FIXED | |\n", "| `REM` | in | ALL | |\n",
    "| `END` | in | BINARY | |\n"),
    'TYPED.BAS' => "10 KEY 1,\"END\"+CHR\$(13)\n",
    'FIXED.BAS' => "10 RUN \"F\"\n", 'FIXED/F.BAS' => "10 END\n",
    'BINARY.BAS' => "10 RUN \"F\"\n", 'BINARY/F.BAS' => "\xFF\x81END\n");
  like $out, qr/:20: `END` is used in none of BINARY/, 'not a tokenised fixture';
  unlike $out, qr/:17:/, "a soft key's text is code";
  unlike $out, qr/:18:/, 'a fixture program counts';
  unlike $out, qr/:19:/, 'REM in a comment';
};

subtest 'compound and overloaded forms' => sub {
  my ($rc, $out) = check($HEAD . $ALL_ROWS . join('',
    "| `PRINT` | in | USINGS | |\n", "| `INPUT` | in | LINEONLY | |\n", "| `KEY OFF` | in | ONLY | |\n",
    "| `KEY` | in | KEYS | |\n", "| `DEF FN` | in | FNONLY | |\n", "| `FN` | in | FNONLY | |\n"),
    'USINGS.BAS' => "10 PRINT USING \"#\";1\n",
    'LINEONLY.BAS' => "10 LINE INPUT A\$\n",
    'ONLY.BAS' => "10 KEY ON\n",
    'KEYS.BAS' => "10 KEYS=1: PRINT KEYS\n",
    'FNONLY.BAS' => "10 DEF FNA(X)=X\n");
  is $rc, 1, 'fails';
  like $out, qr/:17: `PRINT` is used in none of USINGS/, 'PRINT only in PRINT USING';
  like $out, qr/:18: `INPUT` is used in none of LINEONLY/, 'INPUT only in LINE INPUT';
  like $out, qr/:19: `KEY OFF` is used in none of ONLY/, 'a form of a list';
  like $out, qr/:20: `KEY` is used in none of KEYS/, 'a word only inside a name';
  unlike $out, qr/:21:/, 'DEF FN, with its name';
  like $out, qr/:22: `FN` is used in none of FNONLY/, 'FN only in DEF FN';
};

subtest 'no matrix' => sub {
  my ($rc, $out) = check("# Nothing\n");
  is $rc, 1, 'fails';
  like $out, qr/no table with Status and Test columns/, 'says so';
};

done_testing;
