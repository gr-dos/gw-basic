#!/usr/bin/env perl

use 5.042;
use warnings;

# ABSTRACT: Make PROGFILE's tokenised and protected programs, by hand

=head1 SYNOPSIS

 tests/bas/PROGFILE.pl DIR    (writes DIR/PTOK.BAS and DIR/PPROT.BAS)

=head1 DESCRIPTION

PROGFILE runs two programs that GW-BASIC did not write: PTOK.BAS, saved
tokenised, and PPROT.BAS, saved protected. They are made here from
upstream's definitions, not by this build, so that loading them tests the
build against the source rather than against itself. t/progfile.t checks
that the files in F<tests/bas/PROGFILE/> are what this writes.

A tokenised file is FFh, then each line: a link (rebuilt on load, by
C<LINKER> in GWMAIN.ASM, so any value but 0 will do; here, where the next
line starts in the file), the line number, the line's bytes and 00h; then
0000h. In a line, a reserved word is its token, from IBMRES.ASM: statements
from 81h (C<END>); C<TO>, C<THEN>, ... from CCh; the operators from E6h
(C<< > >>, C<=>, C<< < >>, C<+>, C<->, C<*>, C</>, C<^>, C<AND>, ...);
C<FILES>, C<FIELD>, C<SYSTEM>, ... are FEh then a byte from 81h. A number
is a constant token (GWMAIN.ASM, from C<OCTCON>): 0Ch hex, 0Eh a line
number, 0Fh a byte, 11h-1Ah the digits 0-9, 1Ch a word, 1Dh a single (four
bytes, the low mantissa byte first and the exponent last, biased by 128).
Everything else, names, strings and punctuation, is its characters.

A protected file is FEh, then the same bytes enciphered by C<PENCOD>
(GIODSK.ASM). Two counters, C<CL> from 11 and C<CH> from 13, count down
by one a byte, each going back to its start after 1. C<PDECOD>, which
loading runs, makes a byte C<b>

 ((b - CL) xor LOGP[CH] xor EXPCN[CL]) + CH

where C<LOGP> and C<EXPCN> are the bytes at C<$LOGP> and C<$EXPCN> in
MATH.ASM (octal there); so enciphering is

 ((b - CH) xor LOGP[CH] xor EXPCN[CL]) + CL

=cut

@ARGV == 1 or die "usage: $0 DIR\n";
my ($dir) = @ARGV;

# MATH.ASM, .RADIX 8: $LOGP and $EXPCN, from index 0.
my @LOGP = map { oct } qw( 4 232 367 031 203 044 143 103 203 165 315 215 204 251 );
my @EXPCN = map { oct } qw( 7 174 210 131 164 340 227 046 167 304 035 036 );

# Each line: the text it spells, then its number and its bytes in hex.
my @ptok = (
  # PRINT #1,"TOK";12;300;1.5;&H1F:GOSUB 40
  [ 10, '91 20 23 12 2C 22 54 4F 4B 22 3B 0F 0C 3B 1C 2C 01 3B 1D 00 00 40 81 3B 0C 1F 00 3A 8D 20 0E 28 00' ],
  # IF R THEN CHAIN "PPROT"
  [ 20, '8B 20 52 20 CD 20 FE 8C 20 22 50 50 52 4F 54 22' ],
  # R=1:SAVE "PTOKP",P:CHAIN "PTOKP",,ALL
  [ 30, '52 E7 12 3A BE 20 22 50 54 4F 4B 50 22 2C 50 3A FE 8C 20 22 50 54 4F 4B 50 22 2C 2C 41 4C 4C' ],
  # RETURN
  [ 40, '8E' ],
);
my @pprot = (
  # ON ERROR GOTO 40:PRINT #1,"PROT";-2;7 MOD 4:GOTO 30
  [ 10, '95 20 A7 20 89 20 0E 28 00 3A 91 20 23 12 2C 22 50 52 4F 54 22 3B EA 13 3B 18 20 F3 20 15 3A 89 20 0E 1E 00' ],
  # PRINT #1,"NOT HERE"
  [ 20, '91 20 23 12 2C 22 4E 4F 54 20 48 45 52 45 22' ],
  # LIST:KILL "PTOKP.BAS":CLOSE:SYSTEM
  [ 30, '93 3A FE 87 20 22 50 54 4F 4B 50 2E 42 41 53 22 3A BB 3A FE 83' ],
  # PRINT #1,"ERROR";ERR;"IN";ERL:RESUME NEXT
  [ 40, '91 20 23 12 2C 22 45 52 52 4F 52 22 3B D5 3B 22 49 4E 22 3B D4 3A A8 20 83' ],
);

# The program's text, as held from TXTTAB: lines, then 0000h.
sub text (@lines) {
  my $text = '';
  for my $l (@lines) {
    my $body = pack('v', $l->[0]) . pack('H*', $l->[1] =~ s/ //gr) . "\0";
    $text .= pack('v', length($text) + 2 + length $body) . $body;
  }
  return $text . "\0\0";
}

sub encipher ($text) {
  my ($cl, $ch, $out) = (11, 13, '');
  for my $b (unpack 'C*', $text) {
    $out .= chr(((($b - $ch) & 0xFF) ^ $LOGP[$ch] ^ $EXPCN[$cl]) + $cl & 0xFF);
    $cl = $cl == 1 ? 11 : $cl - 1;
    $ch = $ch == 1 ? 13 : $ch - 1;
  }
  return $out;
}

sub spew ($path, $data) {
  open my $fh, '>:raw', $path or die "$path: $!\n";
  print $fh $data or die;
  close $fh or die "$path: $!\n";
}

spew("$dir/PTOK.BAS", "\xFF" . text(@ptok));
spew("$dir/PPROT.BAS", "\xFE" . encipher(text(@pprot)));
