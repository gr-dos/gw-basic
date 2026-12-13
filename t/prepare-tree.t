use 5.042;
use warnings;
use Test::More;
use File::Temp qw( tempdir );
use FindBin;

require "$FindBin::Bin/../scripts/prepare-tree";

our (@log, %count);

sub rw ($line) { rewrite_line('T.ASM', 1, $line) }

sub lines ($text) { [ split /(?<=\n)/, $text ] }

sub touch ($path, $data = '') {
  open my $fh, '>', $path or die "$path: $!";
  print $fh $data;
  close $fh or die;
}

subtest 'rename-symbol: instruction and directive names' => sub {
  is rw("\tCALL\tFDIV"),            "\tCALL\tFDIV_",            'instruction name as operand';
  is rw("\tFDIV"),                  "\tFDIV",                   'instruction in mnemonic position';
  is rw("\tPUSHF"),                 "\tPUSHF",                  'PUSHF as an instruction';
  is rw("\tEXTRN\tPUSHF:NEAR"),     "\tEXTRN\tPUSHF_:NEAR",     'EXTRN declaration';
  is rw("\tPUBLIC\tNAME,OPTION"),   "\tPUBLIC\tNAME_,OPTION_",  'directive names as operands';
  is rw("FOR:\tPUSH\tAX"),          "FOR_:\tPUSH\tAX",          'label';
  is rw("LOOP:\tLOOP\tLOOP"),       "LOOP_:\tLOOP\tLOOP_",      'label, mnemonic and operand';
  is rw("\tNAME\tPROC\tNEAR"),      "\tNAME_\tPROC\tNEAR",      'directive name in first position';
  is rw("\tJMP\tFORMAT"),           "\tJMP\tFORMAT",            'longer identifier untouched';
  is rw("\tMOV\tAL,\$FOR"),         "\tMOV\tAL,\$FOR",          'token symbol untouched';
  is rw("\tMOV\tAL,FOR\@X"),        "\tMOV\tAL,FOR\@X",         'identifier with @ untouched';
  is rw("\tmov\tal,byte ptr for"),  "\tmov\tal,byte ptr for_",  'lower case';
};

subtest 'rename-symbol: reserved-word macros are left alone' => sub {
  is rw("\tQ\tFOR"),        "\tQ\tFOR";
  is rw("\tQF\tNAME"),      "\tQF\tNAME";
  is rw("\tT\tWHILE"),      "\tT\tWHILE";
  is rw("\tun_def\tGOTO"),  "\tun_def\tGOTO";
  is rw("\tTITLE\tFOR loop"), "\tTITLE\tFOR loop";
  is rw("\t%OUT\tNAME"),    "\t%OUT\tNAME";
};

subtest 'quote-arg' => sub {
  is rw("\tQ\tINSTR"),        "\tQ\t<INSTR>",     'Q';
  is rw("\tT\tINSTR"),        "\tT\t<INSTR>",     'T';
  is rw("\tqf\tinstr  "),     "\tqf\t<instr>  ",  'lower case, trailing space';
  is rw("\tQ\tINSTR ; X"),    "\tQ\t<INSTR> ; X", 'comment';
  is rw("\tQ\tINPUT"),        "\tQ\tINPUT",       'other keywords untouched';
  is rw("\tQ\tINSTR,X"),      "\tQ\tINSTR,X",     'only a lone argument';
  is rw("\tCALL\tINSTR"),     "\tCALL\tINSTR_",   'elsewhere INSTR is renamed';
};

subtest 'r-to-r2' => sub {
  is rw("\tR\tFOR"),        "\tR2\tFOR,FOR_",   'R of a renamed keyword';
  is rw("\tR\tPRINT"),      "\tR\tPRINT",       'R of any other keyword';
  is rw("\tR2\tFOR,FOR"),   "\tR2\tFOR,FOR_",   'R2: second argument only';
};

subtest 'rename-switch' => sub {
  is rw("SHORT=0"),             "SHORT_=0",             'assignment';
  is rw("LENGTH\tEQU\t1"),      "LENGTH_\tEQU\t1",      'EQU';
  is rw("\tIF\tSHORT"),         "\tIF\tSHORT_",         'IF';
  is rw("\tIFE\tLABEL OR FOR"), "\tIFE\tLABEL_ OR FOR_", 'IFE, with a symbol';
  is rw("\tJMP\tSHORT FOO"),    "\tJMP\tSHORT FOO",     'operator';
  is rw("FOO\tLABEL\tNEAR"),    "FOO\tLABEL\tNEAR",     'directive';
  is rw("\tMOV\tCX,LENGTH FOO"), "\tMOV\tCX,LENGTH FOO", 'LENGTH operator';
};

subtest 'quotes and comments' => sub {
  is rw("\tDB\t\"CALL FDIV\""),        "\tDB\t\"CALL FDIV\"",        'double quotes';
  is rw("\tDB\t'FOR',FOR"),           "\tDB\t'FOR',FOR_",           'single quotes, then a symbol';
  is rw("\tCALL\tFDIV\t; FDIV here"), "\tCALL\tFDIV_\t; FDIV here", 'comment untouched';
  is rw("\tDB\t';',FOR ; FOR"),       "\tDB\t';',FOR_ ; FOR",       'semicolon inside quotes';
  is rw("; CALL FDIV"),               "; CALL FDIV",                'comment line';
};

subtest 'byte-offset' => sub {
  is rw("\tDB\tOFFSET C"),             "\tDB\tLOW (OFFSET C)",             'DB';
  is rw("\tDB\tOFFSET \$OR"),          "\tDB\tLOW (OFFSET \$OR)",          'DB of a token';
  is rw("\tMOV\tDL,OFFSET ERR&X"),     "\tMOV\tDL,LOW (OFFSET ERR&X)",     '8-bit register, macro argument';
  is rw("\tcmp\tal, offset FOO"),      "\tcmp\tal, LOW (OFFSET FOO)",      'lower case';
  is rw("\tMOV\tDX,OFFSET FOO"),       "\tMOV\tDX,OFFSET FOO",             '16-bit register untouched';
  is rw("\tDW\tOFFSET FOO"),           "\tDW\tOFFSET FOO",                 'DW untouched';
  is rw("\tDB\t\"DB OFFSET X\""),      "\tDB\t\"DB OFFSET X\"",            'inside quotes untouched';
  is rw("\tDB\t'MOV AL,OFFSET X'"),    "\tDB\t'MOV AL,OFFSET X'",          'instruction inside quotes untouched';
  is rw("\tDB\tOFFSET X ; DB OFFSET Y"), "\tDB\tLOW (OFFSET X) ; DB OFFSET Y", 'comment untouched';
  is rw("XDB\tOFFSET X"),              "XDB\tOFFSET X",                    'DB only as a whole word';
};

subtest 'movs-cs' => sub {
  is rw("\tMOVS\t?CSLAB,WORD PTR ?CSLAB"),
     "\tMOVS\tWORD PTR ES:[DI],WORD PTR CS:[SI]", 'rewritten';
  is rw("\tDB\t'MOVS ?CSLAB,WORD PTR ?CSLAB'"),
     "\tDB\t'MOVS ?CSLAB,WORD PTR ?CSLAB'", 'inside quotes untouched';
  is rw("\tMOVS\t?CSLAB,WORD PTR ?CSLAB2"),
     "\tMOVS\t?CSLAB,WORD PTR ?CSLAB2", 'other label untouched';
};

subtest 'every change is logged' => sub {
  @log = (); %count = ();
  rw("\tCALL\tFDIV");
  rw("\tDB\tOFFSET C");
  rw("\tR\tFOR");
  rw("\tQ\tINSTR");
  rw("\tMOV\tAX,BX");
  is_deeply \@log, [
    "T.ASM(1) rename: CALL\tFDIV => CALL\tFDIV_",
    "T.ASM(1) byte-offset: DB\tOFFSET C => DB\tLOW (OFFSET C)",
    "T.ASM(1) r-to-r2: R FOR => R2 FOR,FOR_",
    "T.ASM(1) quote-arg: Q INSTR => Q <INSTR>",
  ], 'one entry per change, under its own rule';
};

subtest 'COMMENT blocks are copied unchanged' => sub {
  my $in = "\tCOMMENT *\r\n\tCALL FDIV\r\n*\r\n\tCALL FDIV\r\n\tCOMMENT !one line! FOR\r\n";
  is prepare('T.ASM', $in),
     "\tCOMMENT *\r\n\tCALL FDIV\r\n*\r\n\tCALL FDIV_\r\n\tCOMMENT !one line! FOR\r\n";
};

subtest 'forward-equate' => sub {
  @log = (); %count = ();
  my $lines = lines("A=B+C\r\nX\tDB\t0\r\nB:\r\nC\tEQU\t2\r\nY=X\r\n");
  forward_equate('T.ASM', $lines);
  is join('', @$lines), "X\tDB\t0\r\nB:\r\nC\tEQU\t2\r\nA=B+C\r\nY=X\r\n",
    'moved below its last dependency; backward references stay';
  is_deeply \@log, [ 'T.ASM(1) forward-equate: A=B+C => moved below line 4' ];

  $lines = lines("A=B\r\nB=A\r\n");
  eval { forward_equate('T.ASM', $lines) };
  like $@, qr/did not settle/, 'a cycle fails';
};

subtest 'marker-equate' => sub {
  my $lines = lines("x macro s\r\n?&s macro\r\n&endm\r\nendm\r\n");
  marker_equate($lines);
  is join('', @$lines), "x macro s\r\n?&s = 1\r\nendm\r\n";
  eval { marker_equate(lines("x macro\r\nendm\r\n")) };
  like $@, qr/not found/, 'fails when the pattern is missing';
};

subtest 'check_dest refuses unsafe destinations' => sub {
  my $top = tempdir(CLEANUP => 1);
  my $co = "$top/checkout";
  mkdir $_ for $co, "$co/upstream", "$co/build", "$co/build/src", "$co/build/empty", "$co/build/full";
  touch("$co/upstream/GWMAIN.ASM");
  touch("$co/build/src/.prepare-tree");
  touch("$co/build/src/OLD.ASM");
  touch("$co/build/full/keep");
  touch("$co/build/file");
  symlink "$co/upstream", "$co/build/link" or die;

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
    'non-empty without marker'    => [ "$co/build/full",          qr/no \.prepare-tree/ ],
    'a file'                      => [ "$co/build/file",          qr/not a directory/ ],
    '.. below a missing dir'      => [ "$co/build/new/../../upstream", qr/not allowed/ ],
    'outside, without marker'     => [ $top,                      qr/checkout or a directory above/ ],
  );
  for my $name (sort keys %refused) {
    my ($dest, $re) = $refused{$name}->@*;
    eval { check_dest($dest, $co) };
    like $@, $re, "refuses $name";
  }

  my $outside = tempdir(CLEANUP => 1);
  touch("$outside/keep");
  eval { check_dest($outside, $co) };
  like $@, qr/no \.prepare-tree/, 'refuses a non-empty directory outside the checkout';

  ok eval { check_dest("$co/build/src", $co); 1 },     'accepts a tree it made' or diag $@;
  ok eval { check_dest("$co/build/empty", $co); 1 },   'accepts an empty directory' or diag $@;
  ok eval { check_dest("$co/build/new/src", $co); 1 }, 'accepts a missing directory' or diag $@;
  ok -e "$co/upstream/GWMAIN.ASM", 'upstream untouched';
  ok -e "$co/build/full/keep",     'unmarked directory untouched';
};

subtest 'main writes a marked tree and PREPARE.LOG last' => sub {
  my $tmp = tempdir(CLEANUP => 1);
  my $src = "$tmp/upstream";
  mkdir $src;
  touch("$src/MATH1.ASM", "\tCALL\tFDIV\r\n\0\0");
  touch("$src/MATH2.ASM", "\tDB\tOFFSET C\r\n");
  touch("$src/FOO.ASM",   "\tPUBLIC\tFOR\r\n");
  touch("$src/README.md", "not copied\n");
  touch("$src/LICENSE",   "copied\n");

  my $dest = "$tmp/out";
  main($dest, $src);
  ok -f "$dest/.prepare-tree", 'marker';
  is slurp("$dest/MATH.ASM"), "\tCALL\tFDIV_\r\n\tDB\tLOW (OFFSET C)\r\n", 'MATH.ASM joined and rewritten';
  is slurp("$dest/FOO.ASM"), "\tPUBLIC\tFOR_\r\n", 'FOO.ASM rewritten';
  is slurp("$dest/LICENSE"), "copied\n", 'other files copied';
  ok !-e "$dest/README.md", 'Markdown skipped';
  ok !-e "$dest/PREPARE.LOG.tmp", 'no temporary log left';
  like slurp("$dest/PREPARE.LOG"), qr/^FOO\.ASM\(1\) rename: .*\n.*join-math.*\n.*\n.*\n\nbyte-offset: +1\n/s, 'log';

  touch("$dest/STALE");
  main($dest, $src);
  ok !-e "$dest/STALE", 'rerun replaces its own tree';

  unlink "$src/MATH2.ASM";
  eval { main($dest, $src) };
  like $@, qr/MATH2\.ASM/, 'a failed run dies';
  ok !-e "$dest/PREPARE.LOG", 'and leaves no PREPARE.LOG';
};

done_testing;
