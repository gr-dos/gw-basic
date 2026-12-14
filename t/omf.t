use 5.042;
use warnings;
use Test::More;
use File::Temp qw( tempdir );
use FindBin;
use lib "$FindBin::Bin/../scripts/lib";
use OMF;

# OMF.pm's reader, on objects made here: what it reads, and what it refuses
# rather than pass over.

sub record ($type, $body) { return pack('C v', $type, length($body) + 1) . $body . "\0" }
sub name ($s) { return pack('C', length $s) . $s }

my $dir = tempdir(CLEANUP => 1);
my $n = 0;

# An object of one code segment holding a NOP, with $more records before
# its end.
sub read_with (@more) {
  my $path = "$dir/" . ++$n . '.OBJ';
  open my $fh, '>:raw', $path or die "$path: $!";
  print $fh join '',
    record(0x80, name('TEST.ASM')),
    record(0x88, pack('C2', 0, 0) . 'a comment'),
    record(0x96, name('') . name('CSEG') . name('CODESG') . name('CGROUP')),
    record(0x98, pack('C v C3', 0x28, 1, 2, 3, 1)),
    record(0x9A, pack('C C2', 4, 0xFF, 1)),
    record(0xA0, pack('C v', 1, 0) . "\x90"),
    @more,
    record(0x8A, "\0");
  close $fh or die;
  return eval { OMF::read_omf($path) } // $@;
}

my $obj = read_with();
is ref $obj, 'HASH', 'THEADR, COMENT, LNAMES, SEGDEF, GRPDEF, LEDATA and MODEND: read'
  or diag $obj;
is $obj->{segs}[1]{name}, 'CSEG', 'the segment';

like read_with(record(0x99, pack('C v C3', 0x28, 1, 2, 3, 1))), qr/a 32-bit record/,
  '32-bit SEGDEF: refused';
# COMDEF (B0h) defines communal symbols, LPUBDEF (B6h) local publics, COMDAT
# (C2h) data: each could change what the code is, so none is passed over.
for([ 0xB0 => 'COMDEF', name('X') . pack('C3', 0, 0x62, 2) ],
    [ 0xB6 => 'LPUBDEF', pack('C2', 0, 1) . name('X') . pack('v C', 0, 0) ],
    [ 0xC2 => 'COMDAT', pack('C3 v C2', 0, 0, 0, 0, 0, 1) . "\x90" ],
    [ 0x70 => 'an unknown type', 'x' ]) {
  my($type, $what, $body) = @$_;
  like read_with(record($type, $body)), qr/a record this reader does not handle/, "$what: refused";
}

done_testing;
