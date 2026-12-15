use 5.042;
use warnings;
use Test::More;
use FindBin;
use File::Temp qw( tempdir );
use lib "$FindBin::Bin/lib", "$FindBin::Bin/../scripts/lib";
use Fake qw( write_file read_file );
use IO::Compress::Zip qw( $ZipError );
use Zip qw( read_zip );

# Zip::read_zip on archives written by Info-ZIP, as scripts/dist writes
# them, and on the same archives damaged.
my $dir = tempdir(CLEANUP => 1);
my %files = ('A/ONE.TXT' => "one\r\n" x 50, 'A/TWO.EXE' => join('', map { chr } 0 .. 255));

# A zip of %files, A/ONE.TXT then A/TWO.EXE, stored (-0) or deflated.
sub zip_of ($level) {
  write_file("$dir/in/$_", $files{$_}) for keys %files;
  my $zip = "$dir/test-$level.zip";
  unlink $zip;
  system('sh', '-c', 'cd "$1" && shift && zip -q -X -D "$@"', 'sh', "$dir/in", $zip, "-$level", 'A/ONE.TXT', 'A/TWO.EXE') == 0
    or die "zip failed\n";
  return read_file($zip);
}

# read_zip on these bytes: its entries, or why not.
sub attempt ($bytes) {
  my $path = "$dir/try.zip";
  write_file($path, $bytes);
  my @e = eval { read_zip($path) };
  return $@ ? $@ =~ s/\A\Q$path\E: //r =~ s/\n\z//r : \@e;
}

# Where things are in a zip: [ local header offset, name length ] of each
# entry, and the central directory's offset, from the end record.
sub layout ($z) {
  my $end = length($z) - 22;
  my ($cdoff) = unpack 'V', substr $z, $end + 16, 4;
  my (@local, @central);
  my $at = $cdoff;
  while($at < $end) {
    my ($nlen, $xlen, $clen) = unpack 'v3', substr $z, $at + 28, 6;
    push @central, $at;
    push @local, unpack 'V', substr $z, $at + 42, 4;
    $at += 46 + $nlen + $xlen + $clen;
  }
  return { end => $end, cd => $cdoff, local => \@local, central => \@central };
}

# The bytes with $len bytes at $at replaced by $new.
sub poke ($z, $at, $new) { substr($z, $at, length $new) = $new; return $z }

for my $level (0, 6) {
  my $z = zip_of($level);
  my $l = layout($z);
  my $what = $level ? 'deflated' : 'stored';
  # TWO.EXE does not compress, so zip stores it at either level.
  is_deeply attempt($z), [ map { { name => $_, method => $level && /ONE/ ? 8 : 0, data => $files{$_} } } 'A/ONE.TXT', 'A/TWO.EXE' ],
    "$what: its entries, in order";
  my $c1 = $l->{central}[0];
  my $l1 = $l->{local}[0];
  my @cases = (
    [ 'cut short', substr($z, 0, -1), qr/no end record in its last 22 bytes/ ],
    [ 'data after the end', "$z!", qr/no end record in its last 22 bytes/ ],
    [ 'a comment', poke($z, $l->{end} + 20, "\x01\x00") . 'x', qr/no end record/ ],
    [ 'a central directory longer than it says', poke($z, $l->{end} + 12, pack 'V', unpack('V', substr $z, $l->{end} + 12, 4) - 1),
      qr/central directory is not the length/ ],
    [ 'a wrong CRC in both headers', poke(poke($z, $c1 + 16, "\0\0\0\0"), $l1 + 14, "\0\0\0\0"), qr{A/ONE\.TXT: its CRC-32 is not the one declared} ],
    [ 'a CRC the local header does not share', poke($z, $l1 + 14, "\0\0\0\0"), qr{A/ONE\.TXT: its local header does not say what the central directory does} ],
    [ 'a size the local header does not share', poke($z, $l1 + 22, "\0\0\0\0"), qr{its local header does not say} ],
    [ 'a data descriptor', poke(poke($z, $c1 + 8, "\x08\x00"), $l1 + 6, "\x08\x00"), qr{A/ONE\.TXT: has a data descriptor} ],
    [ 'encrypted', poke(poke($z, $c1 + 8, "\x01\x00"), $l1 + 6, "\x01\x00"), qr{A/ONE\.TXT: encrypted} ],
    [ 'another method', poke(poke($z, $c1 + 10, "\x0C\x00"), $l1 + 8, "\x0C\x00"), qr{compressed by method 12} ],
    [ 'a local header elsewhere', poke($z, $c1 + 42, pack 'V', 1), qr{A/ONE\.TXT: its local header is not where the last entry ends} ],
    [ 'a name twice', poke(poke($z, $l->{central}[1] + 46 + 2, 'ONE.TXT'), $l->{local}[1] + 30 + 2, 'ONE.TXT'),
      qr{A/ONE\.TXT: twice} ],
  );
  if($level) {
    my ($csize) = unpack 'V', substr $z, $c1 + 20, 4;
    push @cases,
      [ 'a deflate stream cut short', poke(poke($z, $c1 + 20, pack 'V', $csize - 1), $l1 + 18, pack 'V', $csize - 1),
        qr{(?:does not end within its compressed size|its local header is not where)} ],
      [ 'inflating to another size', poke(poke($z, $c1 + 24, pack 'V', 999), $l1 + 22, pack 'V', 999), qr{inflates to 250 bytes, not 999} ];
  }
  else {
    push @cases, [ 'damaged data', poke($z, $l1 + 30 + 9, 'X'), qr{A/ONE\.TXT: its CRC-32 is not the one declared} ];
  }
  for my $c (@cases) {
    my ($name, $bytes, $why) = @$c;
    like attempt($bytes), $why, "$what: $name: refused";
  }
}

subtest 'a zip written as a stream' => sub {
  my $path = "$dir/stream.zip";
  my $z = IO::Compress::Zip->new($path, Name => 'A/ONE.TXT', Stream => 1) or die $ZipError;
  $z->print('one');
  $z->close or die $ZipError;
  like attempt(read_file($path)), qr{A/ONE\.TXT: has a data descriptor}, 'refused: data descriptors';
};

is_deeply attempt("PK\x05\x06" . "\x00" x 18), [], 'a zip of nothing: no entries, not an error';
like attempt(''), qr/too short/, 'empty: refused';
like attempt('x' x 100), qr/no end record/, 'not a zip: refused';

done_testing;
