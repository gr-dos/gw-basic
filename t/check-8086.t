use 5.042;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/lib";
use Fake qw( checkout write_file run );

# scripts/check-8086 on modules made here: their objects, as JWasm writes
# them with -Zd, their sources, an executable of them and wlink's map.
my $co = checkout('check-8086', 'lib/OMF.pm', 'lib/I8086.pm');

sub record ($type, $body) { return pack('C v', $type, length($body) + 1) . $body . "\0" }

sub name ($s) { return pack('C', length $s) . $s }

# An object of one code segment, CSEG, holding $code, with these lines
# ([line, offset]), publics ([name, offset]) and fixups ([offset]: the word
# there is an offset in CSEG).
sub object ($module, $code, $lines, $pubs, $fixups) {
  return join '',
    record(0x80, name("$module.ASM")),
    record(0x96, name('') . name('CSEG') . name('CODESG')),
    record(0x98, pack('C v C3', 0x28, length $code, 2, 3, 1)),
    (@$pubs ? record(0x90, pack('C2', 0, 1) . join '', map { name($_->[0]) . pack('v C', $_->[1], 0) } @$pubs) : ()),
    record(0xA0, pack('C v', 1, 0) . $code),
    # Segment-relative offsets (locat C4h), frame and target CSEG, no displacement.
    (@$fixups ? record(0x9C, join '', map { pack('C2 C3', 0xC4 | ($_ >> 8), $_ & 0xFF, 0x04, 1, 1) } @$fixups) : ()),
    (@$lines ? record(0x94, pack('C2', 0, 1) . join '', map { pack 'v2', @$_ } @$lines) : ()),
    record(0x8A, "\0");
}

sub exe ($image, $entry = 0) {
  my $size = 32 + length $image;
  return pack('a2 v13 x4', 'MZ', $size % 512, int(($size + 511) / 512), 0, 2, 0, 0xFFFF, 0, 0, 0,
    $entry, 0, 0x1E, 0) . $image;
}

# Source lines, each [text, hex of its bytes, whether it has a line number
# (it is an instruction), and, if a word in its bytes is the offset of a
# label, [where in its bytes, the label]], made into a module at $base in
# the image: its object's parts, its source and its bytes linked there.
sub assemble ($src, $base) {
  my($code, @lines, @pubs, @text, @fix, %label) = ('');
  for my $i (0 .. $#$src) {
    my($text, $hex) = $src->[$i]->@*;
    $label{$1} = length $code if $text =~ /^(\w+):/;
    $code .= pack 'H*', $hex;
  }
  $code = '';
  for my $i (0 .. $#$src) {
    my($text, $hex, $insn, $fix) = $src->[$i]->@*;
    push @text, $text;
    push @lines, [ $i + 1, length $code ] if $insn;
    push @pubs, [ $1, length $code ] if $text =~ /^(\w+):/;
    my $bytes = pack 'H*', $hex;
    if($fix) {
      my $to = $label{$fix->[1]} // die "no label $fix->[1]";
      substr($bytes, $fix->[0], 2) = pack 'v', $to;
      push @fix, length($code) + $fix->[0];
    }
    $code .= $bytes;
  }
  my $linked = $code;
  substr($linked, $_, 2) = pack 'v', $base + unpack 'v', substr $code, $_, 2 for @fix;
  return { code => $code, linked => $linked, lines => \@lines, pubs => \@pubs, fixups => \@fix,
           text => join("\r\n", @text) . "\r\n" };
}

# Write the module TEST from @$src, and any %opt{others}, name => [source],
# after it; check them with $allow. %opt: linked, the image instead;
# entry, the entry point; files, more files for the source directory;
# no_object and extra_object, a module left out of the objects or not
# linked.
sub module ($src, $allow, %opt) {
  my $obj = "$co/obj";
  unlink glob "$obj/* $co/src/*";
  my $files = $opt{files} // {};
  write_file("$co/src/$_", $files->{$_}) for keys %$files;
  my($image, @map) = ('');
  for my $m ([ TEST => $src ], map { [ $_ => $opt{others}{$_} ] } sort keys(($opt{others} // {})->%*)) {
    my($name, $lines) = @$m;
    my $a = assemble($lines, length $image);
    write_file("$obj/$name.OBJ", object($name, $a->{code}, $a->{lines}, $a->{pubs}, $a->{fixups}))
      unless ($opt{no_object} // '') eq $name;
    write_file("$co/src/$name.ASM", $a->{text});
    push @map, "Module: /x/$name.OBJ(/x/$name.OBJ)",
      map { sprintf '0000:%04x      %s', $_->[1] + length $image, $_->[0] } $a->{pubs}->@*;
    $image .= $a->{linked};
  }
  if(my $x = $opt{extra_object}) {
    write_file("$obj/$x.OBJ", object($x, "\xC3", [ [ 1, 0 ] ], [], []));
    write_file("$co/src/$x.ASM", "\tRET\r\n");
  }
  $image = $opt{linked} if defined $opt{linked};
  write_file("$co/GWBASIC.EXE", exe($image, $opt{entry} // 0));
  write_file("$co/GWBASIC.MAP", join "\n",
    'Segment                Class          Group          Address         Size',
    '=======                =====          =====          =======         ====',
    '',
    sprintf('CSEG                   CODESG         AUTO           0000:0000       %08x', length $image),
    '', @map, '');
  write_file("$co/allow", $allow);
  return run({}, "$co/scripts/check-8086", "$co/GWBASIC.EXE", "$co/GWBASIC.MAP", "$co/allow",
    $obj, "$co/src");
}

my @plain = (
  [ "START:\tMOV\tAX,1",   'B80100', 1 ],
  [ "\tCALL\tSUB1",        'E80100', 1 ],
  [ "\tRET",               'C3',     1 ],
  [ "SUB1:\tRET",          'C3',     1 ],
);

subtest 'all 8086' => sub {
  my($status, $out) = module(\@plain, '');
  is $status, 0, 'pass' or diag $out;
  like $out, qr/4 instructions, from 4 lines, the entry point and 0 addresses taken, all 8086; 0 lines run more/,
    'says what it checked';
};

subtest 'an instruction an 8086 lacks' => sub {
  my($status, $out) = module([ [ "START:\tENTER\t0,0", 'C80000', 1 ], [ "\tRET", 'C3', 1 ] ], '');
  isnt $status, 0, 'fail';
  like $out, qr/^TEST\.ASM:1: 00000h: C8h: the 186 ENTER$/m, 'names it';
  ($status, $out) = module([ [ "START:\tMOV\tCS,AX", '8EC8', 1 ], [ "\tRET", 'C3', 1 ] ], '');
  isnt $status, 0, 'MOV CS fails';
  like $out, qr/^TEST\.ASM:1: 00000h: 8Eh \/1: MOV CS/m, 'names it';
};

my @data = (
  [ "START:\tMOV\tAX,1",   'B80100', 1 ],
  [ "\tINS86\t367,332\t;NEG DX", 'F7DA', 0 ],
  [ "\tRET",               'C3',     1 ],
);

subtest 'data run as code' => sub {
  my($status, $out) = module(\@data, '');
  isnt $status, 0, 'fail without an entry';
  like $out, qr/^TEST\.ASM:1 F7DA  not allowed; from: INS86 367,332 ;NEG DX$/m,
    'listed as an entry, with its source';
  ($status, $out) = module(\@data, "# reviewed\nTEST.ASM:1 F7DA  INS86 367,332 ;NEG DX\n");
  is $status, 0, 'pass with one' or diag $out;
  like $out, qr/; 1 lines run more than their own, all allowed/, 'counted';
  ($status, $out) = module(\@data, "TEST.ASM:1 F7DB  NEG BX\n");
  isnt $status, 0, 'other bytes fail';
  like $out, qr/^TEST\.ASM:1 F7DA  not allowed/m, 'the run';
  like $out, qr/allow:1: matches nothing: TEST\.ASM:1$/m, 'and the entry';
};

subtest 'a hand-encoded instruction an 8086 lacks' => sub {
  my @bad = ([ "START:\tMOV\tAX,1", 'B80100', 1 ], [ "\tINS86\t140\t;PUSHA", '60', 0 ], [ "\tRET", 'C3', 1 ]);
  my($status, $out) = module(\@bad, "TEST.ASM:1 60  PUSHA\n");
  isnt $status, 0, 'fails, allowed or not';
  like $out, qr/^TEST\.ASM:1: 00003h: 60h: a 186 or later opcode/m, 'names it';
};

subtest 'a stale entry' => sub {
  my($status, $out) = module(\@plain, "TEST.ASM:2 F7DA  gone\nmacro POPR 1 0123456789abcdef  gone\n"
    . "inline START 1 C3  never called\ndata TEST.ASM:3  no address taken\ndata OTHER.ASM  no such module\n");
  isnt $status, 0, 'fail';
  like $out, qr/allow:1: matches nothing: TEST\.ASM:2/, 'a site';
  like $out, qr/allow:2: matches nothing: macro POPR/, 'a macro';
  like $out, qr/allow:3: matches nothing: inline START/, 'a routine';
  like $out, qr/allow:4: matches nothing: data TEST\.ASM:3/, 'data';
  like $out, qr/allow:5: matches nothing: data OTHER/, 'a module';
};

my @inline = (
  [ "START:\tCALL\tSYNCHR", 'E80300', 1 ],
  [ "\tDB\t','",            '2C',     0 ],
  [ "\tRET",                'C3',     1 ],
  [ "\tNOP",                '90',     1 ],
  [ "SYNCHR:\tPOP\tSI",     '5E',     1 ],
  [ "\tINC\tSI",            '46',     1 ],
  [ "\tPUSH\tSI",           '56',     1 ],
  [ "\tRET",                'C3',     1 ],
);

subtest 'a routine that returns past data' => sub {
  # Run, the comma and RET are SUB AL,0C3h, and the NOP is not reached.
  my($status, $out) = module(\@inline, '');
  isnt $status, 0, 'without an entry, the data runs';
  like $out, qr/^TEST\.ASM:1 2C/m, 'from the call';
  ($status, $out) = module(\@inline, "inline SYNCHR 1 5E4656C3  returns past the token\n");
  is $status, 0, 'with one, it does not' or diag $out;
  ($status, $out) = module(\@inline, "inline SYNCHR 1 5E56C3  returns past the token\n");
  isnt $status, 0, 'a routine not as reviewed fails';
  like $out, qr/^\S+allow:1: inline SYNCHR: the routine has changed \(now 5E4656C3\); review it again$/m,
    'says so';
};

subtest 'a macro' => sub {
  my @m = ([ "START:\tDOSIO\t2", 'B402CD21', 1 ], [ "\tRET", 'C3', 1 ]);
  my %h = (files => { 'OEM.H' => "DOSIO\tMACRO\tF\r\n\tMOV\tAH,F\r\n\tINT\t21H\r\nENDM\r\n" });
  my($status, $out) = module(\@m, '', %h);
  isnt $status, 0, 'fail without an entry';
  like $out, qr/^TEST\.ASM:1 CD21  not allowed: macro DOSIO \(definition ([0-9a-f]{16})\) runs 1 more instructions$/m,
    'says so';
  my($hash) = $out =~ /definition ([0-9a-f]{16})/;
  ($status, $out) = module(\@m, "macro DOSIO 1 $hash  MOV AH; INT 21h\n", %h);
  is $status, 0, 'pass with one' or diag $out;
  ($status, $out) = module(\@m, "macro DOSIO 2 $hash  MOV AH; INT 21h; and more\n", %h);
  isnt $status, 0, 'a different count fails';
  like $out, qr/^TEST\.ASM:1 CD21  not allowed/m, 'the run';
  like $out, qr/matches nothing: macro DOSIO/, 'and the entry';
  $h{files}{'OEM.H'} =~ s/INT\t21H/INT\t21H\r\n\tRET/;
  ($status, $out) = module(\@m, "macro DOSIO 1 $hash  MOV AH; INT 21h\n", %h);
  isnt $status, 0, 'a changed definition fails';
  like $out, qr/allow:1: macro DOSIO: its definition has changed \(now (?!$hash)[0-9a-f]{16}\); review it again/,
    'says so';
};

subtest 'data reached by a jump' => sub {
  my @m = ([ "START:\tJMP\tSHORT INIT", 'EB01', 1 ], [ "\tRET", 'C3', 1 ],
           [ "INIT:\tINS86\t220\t;NOP", '90', 0 ], [ "\tRET", 'C3', 1 ]);
  my($status, $out) = module(\@m, '');
  like $out, qr/^TEST\.ASM:2 90  not allowed; from: INIT: INS86 220 ;NOP$/m,
    'is known by the line before it';
};

subtest 'code before the first line' => sub {
  # The entry point, offset 0, is data, as GWINIT's INIT is.
  my @m = ([ "INIT:\tINS86\t220\t;NOP", '90', 0 ], [ "\tRET", 'C3', 1 ]);
  my($status, $out) = module(\@m, '');
  like $out, qr/^TEST\.ASM:<2 90  not allowed; from: INIT: INS86 220 ;NOP$/m,
    'is known by the line after it';
  ($status, $out) = module(\@m, "TEST.ASM:<2 90  NOP\n");
  is $status, 0, 'and allowed so' or diag $out;
};

# A jump through a table, which has the address of code written as data.
my @table = (
  [ "START:\tJMP\tWORD PTR CS:TABLE", '2EFF260000', 1, [ 3, 'TABLE' ] ],
  [ "TABLE:\tDW\tRTN",               '0000',       0, [ 0, 'RTN' ] ],
  [ "RTN:\tINS86\t220\t;NOP",        '90',         0 ],
  [ "\tRET",                         'C3',         1 ],
);

subtest 'addresses taken' => sub {
  my($status, $out) = module(\@table, '');
  isnt $status, 0, 'fail without entries';
  like $out, qr/^TEST\.ASM:1 0700\S*90  not allowed; from: TABLE: DW RTN \| RTN: INS86 220 ;NOP$/m,
    'the table and the routine are both run, as code';
  ($status, $out) = module(\@table, "data TEST.ASM:1  the table, and, wrongly, the routine\n");
  is $status, 0, 'listed as data, the routine is not decoded: the list is what was reviewed' or diag $out;
  like $out, qr/the entry point and 0 addresses taken/, 'decoded from none';
  ($status, $out) = module(\@table, "data TEST.ASM:1+5-6  the table\nTEST.ASM:1 90  RTN: NOP\n");
  is $status, 0, 'the table data, the routine code: pass' or diag $out;
  like $out, qr/the entry point and 1 addresses taken, all 8086/, 'decoded from the routine';
  like $out, qr/1 jumps and calls through a register or memory, which can reach only the 1 addresses of code taken \(another 1 are of data/,
    'counts the indirect jump and the addresses';
  ($status, $out) = module(\@table, "data TEST.ASM:1+6-6  not the table\nTEST.ASM:1 90  RTN: NOP\n");
  isnt $status, 0, 'a range that leaves the table out: fail';
  like $out, qr/^TEST\.ASM:1 0700\S*90  not allowed/m, 'the table is run';
  like $out, qr/allow:1: matches nothing: data TEST\.ASM:1\+6-6/, 'and the range matches nothing';
};

subtest 'an address taken inside an instruction' => sub {
  # MOV AX,1 written as its opcode, then its operand as data with a label.
  my @m = ([ "START:\tMOV\tBX,OFFSET Y", 'BB0000', 1, [ 1, 'Y' ] ], [ "\tMOV\tAX,1", 'B8', 1 ],
           [ "Y:\tDB\t1,0", '0100', 0 ], [ "\tRET", 'C3', 1 ]);
  my($status, $out) = module(\@m, '');
  isnt $status, 0, 'fail';
  like $out, qr/^TEST\.ASM:1: takes the address 00004h, inside the instruction at 00003h$/m, 'says where';
};

subtest 'far jumps' => sub {
  my($status, $out) = module([ [ "START:\tJMP\tFAR PTR 0F000H:0", 'EA000000F0', 1 ] ], '');
  isnt $status, 0, 'outside the code: fail';
  like $out, qr/jumps to F0000h, outside the code/, 'says so';
  ($status, $out) = module([ [ "START:\tJMP\tFAR PTR X", 'EA06000000', 1 ], [ "\tDB\t0", '00', 0 ],
                             [ "X:\tRET", 'C3', 1 ] ], '');
  is $status, 0, 'inside: followed' or diag $out;
};

subtest 'a module with no code' => sub {
  my %o = (others => { DATA => [ [ "TABLE:\tDB\t'ABC'", '414243', 0 ] ] });
  my($status, $out) = module(\@plain, '', %o);
  isnt $status, 0, 'fail unless listed';
  like $out, qr/^DATA: no line numbers: assembled without -Zd, or, if it has no code, to be listed as data$/m,
    'says so';
  ($status, $out) = module(\@plain, "data DATA.ASM  a table\n", %o);
  is $status, 0, 'pass when listed' or diag $out;
  $o{others}{DATA} = [ [ "TABLE:\tDB\t'ABC'", '414243', 0 ], [ "\tRET", '', 0 ] ];
  ($status, $out) = module(\@plain, "data DATA.ASM  a table\n", %o);
  isnt $status, 0, 'an instruction in its source fails';
  like $out, qr/^DATA\.ASM:2: an instruction, in a module listed as data: RET$/m, 'says which';
  ($status, $out) = module(\@plain, "data TEST.ASM  has code\n");
  isnt $status, 0, 'a module with code listed as data fails';
  like $out, qr/allow:1: TEST has code, not only data/, 'says so';
};

subtest 'not the objects linked' => sub {
  my($status, $out) = module(\@plain, '', linked => pack('H*', 'B80200E80100C3C3'));
  isnt $status, 0, 'fail';
  like $out, qr/TEST:0001h is not as in \S*TEST\.OBJ \(at 00001h\): these are not the objects linked/,
    'says where';
  my %o = (others => { DATA => [ [ "TABLE:\tDB\t'ABC'", '414243', 0 ] ] });
  ($status, $out) = module(\@plain, "data DATA.ASM  a table\n", %o, no_object => 'DATA');
  isnt $status, 0, 'a module linked with no object: fail';
  like $out, qr/^DATA: linked \(it is in \S+\), but no object was given for it$/m, 'says which';
  ($status, $out) = module(\@plain, '', extra_object => 'EXTRA');
  isnt $status, 0, 'an object not linked: fail';
  like $out, qr/^EXTRA: an object was given for it, but it was not linked$/m, 'says which';
};

subtest 'usage' => sub {
  my($status, $out) = run({}, "$co/scripts/check-8086", 'a', 'b');
  isnt $status, 0, 'fail';
  like $out, qr/usage:/, 'says how';
};

done_testing;
