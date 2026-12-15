package Zip;

use 5.042;
use warnings;
use Compress::Raw::Zlib qw( crc32 MAX_WBITS Z_OK Z_STREAM_END );
use Exporter qw( import );

our @EXPORT_OK = qw( read_zip );

# ABSTRACT: Read a ZIP archive whole, refusing anything but a plain, intact one

=head1 SYNOPSIS

 use Zip qw( read_zip );
 my @entries = read_zip($path);    # dies, saying why, if it is not plain and intact
 # each { name => 'GWBASIC/README.TXT', method => 8, data => '...' }, in order

=head1 DESCRIPTION

Reads the archive from its central directory, as GR-DOS's dist16 reads a
package (its F<docs/games.md>, "How the distribution gets them"), and
refuses it unless it is a plain ZIP:

=over

=item *

the end record is the last 22 bytes (no comment, nothing after it), on
one disk, and the central directory is exactly the length it gives,
ending where the end record starts;

=item *

each entry is stored or deflated, not encrypted, and has no data
descriptor; its local header says what the central directory does
(flags, method, CRC, sizes, name), and the local entries follow one
another from the start of the file to the central directory, with
nothing between;

=item *

each entry's data inflates to exactly its declared size, using exactly
its compressed size, and its CRC-32 is the declared one;

=item *

no name is there twice.

=back

=cut

sub read_zip ($path) {
  open my $fh, '<:raw', $path or die "$path: $!\n";
  my $zip = do { local $/; <$fh> } // '';
  close $fh;
  my $bad = sub ($why) { die "$path: $why\n" };
  length $zip >= 22 or $bad->('not a zip: too short for an end record');
  my $end = length($zip) - 22;
  my ($sig, $disk, $cddisk, $ndisk, $ntotal, $cdsize, $cdoff, $clen) = unpack 'V v4 V V v', substr $zip, $end;
  $sig == 0x06054b50 or $bad->('not a zip: no end record in its last 22 bytes (a comment, or data after it)');
  $disk == 0 && $cddisk == 0 && $ndisk == $ntotal or $bad->('more than one disk');
  $clen == 0 or $bad->('a comment');
  $cdoff + $cdsize == $end or $bad->('the central directory is not the length the end record gives');

  my (@entries, %seen);
  my $at = $cdoff;
  my $next_local = 0;
  for my $i (1 .. $ntotal) {
    $at + 46 <= $end or $bad->("the central directory ends before entry $i");
    my ($csig, undef, undef, $flags, $method, undef, undef, $crc, $csize, $usize, $nlen, $xlen, $comlen, undef, undef,
      undef, $local) = unpack 'V v6 V V V v5 V V', substr $zip, $at, 46;
    $csig == 0x02014b50 or $bad->("entry $i: not a central directory header");
    $at + 46 + $nlen + $xlen + $comlen <= $end or $bad->("entry $i: runs past the central directory");
    my $name = substr $zip, $at + 46, $nlen;
    $at += 46 + $nlen + $xlen + $comlen;
    $seen{$name}++ and $bad->("$name: twice");
    $flags & 1 and $bad->("$name: encrypted");
    $flags & 8 and $bad->("$name: has a data descriptor");
    $method == 0 || $method == 8 or $bad->("$name: compressed by method $method, not stored or deflated");

    $local == $next_local or $bad->("$name: its local header is not where the last entry ends");
    $local + 30 <= $cdoff or $bad->("$name: its local header is past the central directory");
    my ($lsig, undef, $lflags, $lmethod, undef, undef, $lcrc, $lcsize, $lusize, $lnlen, $lxlen) =
      unpack 'V v5 V V V v v', substr $zip, $local, 30;
    $lsig == 0x04034b50 or $bad->("$name: no local header where the central directory says");
    my $lname = substr $zip, $local + 30, $lnlen;
    $lname eq $name && $lflags == $flags && $lmethod == $method && $lcrc == $crc && $lcsize == $csize && $lusize == $usize
      or $bad->("$name: its local header does not say what the central directory does");
    my $start = $local + 30 + $lnlen + $lxlen;
    $start + $csize <= $cdoff or $bad->("$name: its data runs into the central directory");
    my $raw = substr $zip, $start, $csize;
    $next_local = $start + $csize;

    my $data;
    if($method == 0) {
      $csize == $usize or $bad->("$name: stored, but its sizes differ");
      $data = $raw;
    }
    else {
      my ($z, $st) = Compress::Raw::Zlib::Inflate->new(-WindowBits => -MAX_WBITS, -Bufsize => $usize || 1,
        -LimitOutput => 0, -ConsumeInput => 1);
      $st == Z_OK or $bad->("$name: inflate: $st");
      my $in = $raw;
      $st = $z->inflate($in, $data);
      $st == Z_STREAM_END or $bad->("$name: the deflate stream does not end within its compressed size");
      length $in == 0 or $bad->("$name: data after the end of its deflate stream");
      length $data == $usize or $bad->("$name: inflates to " . length($data) . " bytes, not $usize");
    }
    crc32($data) == $crc or $bad->("$name: its CRC-32 is not the one declared");
    push @entries, { name => $name, method => $method, data => $data };
  }
  $at == $end or $bad->('the central directory holds more than its entries');
  $next_local == $cdoff or $bad->('data between the last entry and the central directory');
  return @entries;
}

1;
