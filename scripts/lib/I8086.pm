package I8086;

use 5.042;
use warnings;
use Exporter qw( import );

our @EXPORT_OK = qw( decode );

# ABSTRACT: Decode one 8086 instruction: its length, where control goes, and whether an 8086 has it

=head1 SYNOPSIS

 my $i = decode($image, $pos);
 die "$i->{bad}\n" if $i->{bad};
 say "$i->{len} bytes, then $i->{flow}", defined $i->{target} ? " to $i->{target}" : '';

=head1 DESCRIPTION

C<decode($bytes, $pos, $base)> decodes the instruction at C<$pos> in
C<$bytes>, prefixes included, in a code segment that starts at C<$base> in
C<$bytes> (0 if not given), and returns:

=over 4

=item C<len>

its length in bytes;

=item C<flow>

C<next> if the next instruction follows it, C<cond> for a conditional
jump or a loop (the next one may follow, or the target), C<call> for a
call (the next one follows when it returns), C<jump> for a jump that does
not come back, and C<end> for a return, or a jump through memory or a
register, after which nothing is known to follow;

=item C<target>

for a direct jump or call, where it goes in C<$bytes>. Near, the offset in
the segment wraps at 64 KB, as on the 8086. Far (C<far> is true), the
pointer's paragraph times 16 plus its offset, taking C<$bytes> to be an
executable's load image, which a paragraph there is relative to;

=item C<indirect>

true for a call or jump through memory or a register (C<FFh> C</2> to
C</5>), which has no C<target>;

=item C<bad>

why an 8086 has no such instruction, if it has none: an opcode the 186 or
later added (C<60h>-C<6Fh>, C<C0h>, C<C1h>, C<C8h>, C<C9h>, the C<0Fh>
escape), one the 8086 runs only by accident of its decoding (C<POP CS>,
C<MOV CS> (C<8Eh /1>), C<SALC>, C<82h>, C<F1h>, and the undefined forms
of C<8Fh>, C<C6h>, C<C7h>, C<D0h>-C<D3h>, C<F6h>, C<F7h>, C<FEh>, C<FFh>),
a form Intel does not document (a segment register above 3 in C<8Ch> or
C<8Eh>; C<LEA>, C<LES>, C<LDS> or a far C<CALL> or C<JMP> through a
register; C<AAM> or C<AAD> with a base other than 10; a repeat prefix on
an instruction that is not a string one), an 8087 instruction
(C<D8h>-C<DFh>), or an instruction that runs past the end of C<$bytes>.

The table was reviewed opcode by opcode, and each ModRM group form by
form, against the 8086 instruction set as Intel documents it; its lengths
agree with objdump's over all of GW-BASIC's code.

=back

Only the length and the flow are computed; there is no disassembly.

=cut

# By opcode: what follows it. m: a ModRM byte (and its displacement);
# b, w: an immediate byte or word; p: a far pointer (4 bytes); r8, r16: a
# relative jump or call.
my %OPS;
for my $base (0x00, 0x08, 0x10, 0x18, 0x20, 0x28, 0x30, 0x38) {   # ALU
  $OPS{$base + $_} = 'm' for 0 .. 3;
  $OPS{$base + 4} = 'b';
  $OPS{$base + 5} = 'w';
}
$OPS{$_} = '' for 0x06, 0x07, 0x0E, 0x16, 0x17, 0x1E, 0x1F, 0x27, 0x2F, 0x37, 0x3F;
$OPS{$_} = '' for 0x40 .. 0x5F, 0x90 .. 0x99, 0x9B .. 0x9F;
$OPS{$_} = 'cond r8' for 0x70 .. 0x7F, 0xE0 .. 0xE3;
$OPS{0x80} = 'm b';
$OPS{0x81} = 'm w';
$OPS{0x83} = 'm b';
$OPS{$_} = 'm' for 0x84 .. 0x8E;
$OPS{0x8F} = 'm /0';
$OPS{0x9A} = 'call p';
$OPS{$_} = 'w' for 0xA0 .. 0xA3;
$OPS{$_} = '' for 0xA4 .. 0xA7, 0xAA .. 0xAF;
$OPS{0xA8} = 'b';
$OPS{0xA9} = 'w';
$OPS{$_} = 'b' for 0xB0 .. 0xB7;
$OPS{$_} = 'w' for 0xB8 .. 0xBF;
$OPS{0xC2} = 'end w';
$OPS{0xC3} = 'end';
$OPS{0xC4} = 'm';
$OPS{0xC5} = 'm';
$OPS{0xC6} = 'm /0 b';
$OPS{0xC7} = 'm /0 w';
$OPS{0xCA} = 'end w';
$OPS{0xCB} = 'end';
$OPS{0xCC} = '';
$OPS{0xCD} = 'b';
$OPS{0xCE} = '';
$OPS{0xCF} = 'end';
$OPS{$_} = 'm shift' for 0xD0 .. 0xD3;
$OPS{0xD4} = 'b';
$OPS{0xD5} = 'b';
$OPS{0xD7} = '';
$OPS{$_} = 'b' for 0xE4 .. 0xE7;
$OPS{0xE8} = 'call r16';
$OPS{0xE9} = 'jump r16';
$OPS{0xEA} = 'jump p';
$OPS{0xEB} = 'jump r8';
$OPS{$_} = '' for 0xEC .. 0xEF, 0xF4, 0xF5, 0xF8 .. 0xFD;
$OPS{0xF6} = 'm grp3 b';
$OPS{0xF7} = 'm grp3 w';
$OPS{0xFE} = 'm grp4';
$OPS{0xFF} = 'm grp5';

my %PREFIX = map { $_ => 1 } 0x26, 0x2E, 0x36, 0x3E, 0xF0, 0xF2, 0xF3;
# The string instructions, the only ones a repeat prefix (F2h, F3h) is for.
my %STRING = map { $_ => 1 } 0xA4 .. 0xA7, 0xAA .. 0xAF;

my %WHY = (
  0x0F => 'POP CS, which only the 8086 has (0Fh begins two-byte opcodes from the 286)',
  0x82 => 'an undocumented alias of 80h',
  0xC0 => 'a 186 shift by an immediate', 0xC1 => 'a 186 shift by an immediate',
  0xC8 => 'the 186 ENTER', 0xC9 => 'the 186 LEAVE',
  0xD6 => 'the undocumented SALC',
  0xF1 => 'an undefined opcode',
);
$WHY{$_} = 'a 186 or later opcode (60h-6Fh)' for 0x60 .. 0x6F;
$WHY{$_} = 'an 8087 instruction' for 0xD8 .. 0xDF;

sub decode ($bytes, $pos, $base = 0) {
  my $start = $pos;
  my $end = length $bytes;
  my $fail = sub ($why) { return { len => $pos - $start + 1, flow => 'end', bad => $why } };

  my($op, $rep);
  while(1) {
    return { len => $pos - $start || 1, flow => 'end', bad => 'runs past the end' } if $pos >= $end;
    $op = ord substr $bytes, $pos, 1;
    last unless $PREFIX{$op};
    $rep = $op if $op == 0xF2 || $op == 0xF3;
    $pos++;
  }
  my $at = sprintf '%02Xh', $op;
  return $fail->("$at: $WHY{$op}") if $WHY{$op};
  my $spec = $OPS{$op} // return $fail->("$at: not an 8086 opcode");
  return $fail->(sprintf '%02Xh %s: a repeat prefix on an instruction that is not a string one', $rep, $at)
    if defined $rep && !$STRING{$op};
  $pos++;

  my %has = map { $_ => 1 } split ' ', $spec;
  if($has{m}) {
    return { len => $pos - $start, flow => 'end', bad => 'runs past the end' } if $pos >= $end;
    my $modrm = ord substr $bytes, $pos++, 1;
    my($mod, $reg, $rm) = ($modrm >> 6, ($modrm >> 3) & 7, $modrm & 7);
    $pos += $mod == 1 ? 1 : $mod == 2 ? 2 : $mod == 0 && $rm == 6 ? 2 : 0;
    my $form = sprintf '%s /%d', $at, $reg;
    return $fail->("$form: undefined") if $has{'/0'} && $reg != 0;
    return $fail->("$form: the undocumented SAL alias") if $has{shift} && $reg == 6;
    return $fail->("$form: undocumented TEST alias") if $has{grp3} && $reg == 1;
    return $fail->("$form: undefined") if $has{grp4} && $reg > 1;
    return $fail->("$form: undefined") if $has{grp5} && $reg == 7;
    return $fail->("$form: needs a memory operand") if $mod == 3 && ($op == 0x8D || $op == 0xC4 || $op == 0xC5
      || ($has{grp5} && ($reg == 3 || $reg == 5)));
    return $fail->("$form: no segment register $reg") if ($op == 0x8C || $op == 0x8E) && $reg > 3;
    return $fail->("$form: MOV CS, which only the 8086 runs (the 186 rejects it)") if $op == 0x8E && $reg == 1;
    if($has{grp3} && $reg == 0) { $pos += $has{b} ? 1 : 2 }
    elsif(!$has{grp3}) { $pos += 1 if $has{b}; $pos += 2 if $has{w} }
    if($has{grp5}) {
      $spec = $reg == 2 || $reg == 3 ? 'call indirect' : $reg == 4 || $reg == 5 ? 'end indirect' : '';
      %has = map { $_ => 1 } split ' ', $spec;
    }
  }
  else {
    $pos += 1 if $has{b};
    $pos += 2 if $has{w};
    $pos += 4 if $has{p};
    # Intel documents AAM and AAD only as D4h 0Ah and D5h 0Ah; the NEC V20
    # ignores the byte and always uses 10.
    if(($op == 0xD4 || $op == 0xD5) && $pos <= $end && ord(substr $bytes, $pos - 1, 1) != 0x0A) {
      return { len => $pos - $start, flow => 'end',
        bad => sprintf '%s %02Xh: AAM or AAD with a base other than 10', $at, ord substr $bytes, $pos - 1, 1 };
    }
  }

  my $target;
  if($has{r8}) {
    $pos++;
    return { len => $pos - $start, flow => 'end', bad => 'runs past the end' } if $pos > $end;
    $target = $base + (($pos - $base + unpack('c', substr $bytes, $pos - 1, 1)) & 0xFFFF);
  }
  elsif($has{r16}) {
    $pos += 2;
    return { len => $pos - $start, flow => 'end', bad => 'runs past the end' } if $pos > $end;
    $target = $base + (($pos - $base + unpack('v', substr $bytes, $pos - 2, 2)) & 0xFFFF);
  }
  return { len => $pos - $start, flow => 'end', bad => 'runs past the end' } if $pos > $end;
  # A far pointer is an offset and a paragraph, which in an executable's
  # image is relative to where it is loaded, as $bytes is.
  if($has{p}) {
    my($off, $seg) = unpack 'v2', substr $bytes, $pos - 4, 4;
    $target = $seg * 16 + $off;
  }

  my $flow = $has{cond} ? 'cond' : $has{call} ? 'call' : $has{end} ? 'end'
           : $has{jump} ? 'jump' : 'next';
  return { len => $pos - $start, flow => $flow, target => $target, far => !!$has{p},
           indirect => !!$has{indirect} };
}

1;
