use 5.042;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/lib";
use Fake qw( checkout write_file run );

# scripts/check-8086 on a module made here: its object, as JWasm writes it
# with -Zd, its source, an executable of it and wlink's map.
my $co = checkout('check-8086', 'lib/OMF.pm', 'lib/I8086.pm');

sub record ($type, $body) { return pack('C v', $type, length($body) + 1) . $body . "\0" }

sub name ($s) { return pack('C', length $s) . $s }

# An object of one code segment, CSEG, holding $code, with these lines
# ([line, offset]) and publics ([name, offset]).
sub object ($code, $lines, $pubs) {
  return join '',
    record(0x80, name('TEST.ASM')),
    record(0x96, name('') . name('CSEG') . name('CODESG')),
    record(0x98, pack('C v C3', 0x28, length $code, 2, 3, 1)),
    record(0x90, pack('C2', 0, 1) . join '', map { name($_->[0]) . pack('v C', $_->[1], 0) } @$pubs),
    record(0xA0, pack('C v', 1, 0) . $code),
    record(0x94, pack('C2', 0, 1) . join '', map { pack 'v2', @$_ } @$lines),
    record(0x8A, "\0");
}

sub exe ($image) {
  my $size = 32 + length $image;
  return pack('a2 v13 x4', 'MZ', $size % 512, int(($size + 511) / 512), 0, 2, 0, 0xFFFF, 0, 0, 0,
    0, 0, 0x1E, 0) . $image;
}

sub map_file ($length, $pubs) {
  return join "\n",
    'Segment                Class          Group          Address         Size',
    '=======                =====          =====          =======         ====',
    '',
    sprintf('CSEG                   CODESG         AUTO           0000:0000       %08x', $length),
    '',
    'Module: /x/TEST.OBJ(/x/TEST.OBJ)',
    (map { sprintf '0000:%04x      %s', $_->[1], $_->[0] } @$pubs),
    '';
}

# Write the module: lines of source, each [text, hex of its bytes, whether
# it has a line number (it is an instruction)]; publics by label.
sub module ($src, $allow, %opt) {
  my($code, @lines, @pubs, @text) = ('');
  for my $i (0 .. $#$src) {
    my($text, $hex, $insn) = $src->[$i]->@*;
    push @text, $text;
    push @lines, [ $i + 1, length $code ] if $insn;
    push @pubs, [ $1, length $code ] if $text =~ /^(\w+):/;
    $code .= pack 'H*', $hex;
  }
  my $linked = $opt{linked} // $code;
  write_file("$co/obj/TEST.OBJ", object($code, \@lines, \@pubs));
  write_file("$co/src/TEST.ASM", join("\r\n", @text) . "\r\n");
  write_file("$co/GWBASIC.EXE", exe($linked));
  write_file("$co/GWBASIC.MAP", map_file(length $linked, \@pubs));
  write_file("$co/allow", $allow);
  return run({}, "$co/scripts/check-8086", "$co/GWBASIC.EXE", "$co/GWBASIC.MAP", "$co/allow",
    "$co/obj", "$co/src");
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
  like $out, qr/4 instructions from 4 lines, all 8086; 0 lines run more/, 'says what it checked';
};

subtest 'an instruction an 8086 lacks' => sub {
  my($status, $out) = module([ [ "START:\tENTER\t0,0", 'C80000', 1 ], [ "\tRET", 'C3', 1 ] ], '');
  isnt $status, 0, 'fail';
  like $out, qr/^TEST\.ASM:1: 00000h: C8h: the 186 ENTER$/m, 'names it';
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
  my($status, $out) = module(\@plain, "TEST.ASM:2 F7DA  gone\nmacro POPR 1  gone\ninline START 1  never called\n");
  isnt $status, 0, 'fail';
  like $out, qr/allow:1: matches nothing: TEST\.ASM:2/, 'a site';
  like $out, qr/allow:2: matches nothing: macro POPR/, 'a macro';
  like $out, qr/allow:3: matches nothing: inline START/, 'a routine';
};

my @inline = (
  [ "START:\tCALL\tSYNCHR", 'E80300', 1 ],
  [ "\tDB\t','",            '2C',     0 ],
  [ "\tRET",                'C3',     1 ],
  [ "\tNOP",                '90',     1 ],
  [ "SYNCHR:\tRET",         'C3',     1 ],
);

subtest 'a routine that returns past data' => sub {
  # Run, the comma and RET are SUB AL,0C3h, and the NOP is not reached.
  my($status, $out) = module(\@inline, '');
  isnt $status, 0, 'without an entry, the data runs';
  like $out, qr/^TEST\.ASM:1 2C/m, 'from the call';
  ($status, $out) = module(\@inline, "inline SYNCHR 1  returns past the token\n");
  is $status, 0, 'with one, it does not' or diag $out;
};

subtest 'a macro' => sub {
  my @m = ([ "START:\tDOSIO\t2", 'B402CD21', 1 ], [ "\tRET", 'C3', 1 ]);
  my($status, $out) = module(\@m, '');
  isnt $status, 0, 'fail without an entry';
  like $out, qr/^TEST\.ASM:1 CD21  not allowed: macro DOSIO runs 1 more instructions$/m, 'says so';
  ($status, $out) = module(\@m, "macro DOSIO 1  MOV AH; INT 21h\n");
  is $status, 0, 'pass with one' or diag $out;
  ($status, $out) = module(\@m, "macro DOSIO 2  MOV AH; INT 21h; and more\n");
  isnt $status, 0, 'a different count fails';
  like $out, qr/^TEST\.ASM:1 CD21  not allowed/m, 'the run';
  like $out, qr/matches nothing: macro DOSIO/, 'and the entry';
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

subtest 'not the objects linked' => sub {
  my($status, $out) = module(\@plain, '', linked => pack('H*', 'B80200E80100C3C3'));
  isnt $status, 0, 'fail';
  like $out, qr/TEST:0001h is not as in TEST\.OBJ \(at 00001h\): these are not the objects linked/,
    'says where';
};

subtest 'usage' => sub {
  my($status, $out) = run({}, "$co/scripts/check-8086", 'a', 'b');
  isnt $status, 0, 'fail';
  like $out, qr/usage:/, 'says how';
};

done_testing;
