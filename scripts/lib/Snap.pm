package Snap;

use 5.042;
use warnings;
use Compress::Zlib qw( compress uncompress );
use Exporter qw( import );

our @EXPORT_OK = qw( bsave_data check_screens render png_write png_read compare diff_image screen_text );

# ABSTRACT: Screens saved by a test: CGA video memory to a picture, and PNG

=head1 SYNOPSIS

 my $scr = bsave_data(slurp('BOXES.SCR'), 0xB800, 0, 0x4000);
 my $vid = bsave_data(slurp('BOXES.VID'), 0x40, 0x49, 30);
 my $img = render($scr, $vid);                # { w, h, rgb }
 png_write('BOXES.png', $img);
 my $want = png_read('tests/bas/LINES-BOXES.png');
 my $diff = compare($want, $img);             # undef if the same

 my @why = check_screens('LINES', { 'BOXES.SCR' => ..., 'BOXES.VID' => ... },
   { BOXES => 'tests/bas/LINES-BOXES.png' }, $outdir);

=head1 DESCRIPTION

A graphics test saves the screen with C<BSAVE>: video memory from
B800:0000, 16384 bytes (F<NAME.SCR>), and the BIOS's video state from
0040:0049, 30 bytes (F<NAME.VID>), which holds the mode (0040:0049) and the
CGA colour select register as last set (0040:0066). C<bsave_data($file,
$seg, $off, $len)> returns a C<BSAVE> file's data, after its 7-byte header
(FDh, segment, offset, length); it dies unless the header names that
segment, offset and length, so that a screen saved from anywhere else
cannot pass. GW-BASIC pads the file to whole records.

C<check_screens($name, $files, $golden, $outdir)> checks the screens test
NAME saved: C<$files> holds the files left in its directory (DOS name to
contents), C<$golden> its goldens (SNAP to path). Each SNAP needs both
F<SNAP.SCR> and F<SNAP.VID>, each from its own address. It is drawn as
F<OUTDIR/NAME-SNAP.png>, and must match its golden; if not,
F<OUTDIR/NAME-SNAP-diff.png> shows where. A golden needs its screen. It
returns why the screens fail, as a list, empty if they pass.

C<render> draws the screen in modes 4 and 5 (320x200, 4 colours) and 6
(640x200, 2), as a CGA shows it, 640x400: each pixel two rows high, and in
320x200 two columns wide too. Its colours are the CGA's 16, from the
colour select register: in mode 4, colour 0 is the background (bits 0-3),
and 1-3 are green, red and brown, or with bit 5 cyan, magenta and white,
bright with bit 4; mode 5 uses cyan, red and white. In mode 6, 1 is the
colour in bits 0-3 and 0 black. Any other mode dies.

C<screen_text($scr, $mode, $font)> reads the text on a graphics screen, as
GW-BASIC draws it: 25 rows of 8x8 cells, 40 columns in modes 4 and 5 and
80 in mode 6. A cell is the character of C<$font> (128 glyphs of 8 bytes,
from the BIOS) whose glyph is set where the cell's pixels are not 0, or
where they are 0 (reverse video); a space if it is blank or none
matches. Rows are joined with newlines, trailing blanks removed.

C<png_write> and C<png_read> write and read 8-bit RGB PNGs, as C<render>
makes them; C<png_read> takes any filter, but no other kind of PNG.
C<compare> returns undef if two pictures are the same, else how many
pixels differ and the rectangle that holds them, as text; it says so if
their sizes differ. C<diff_image($want, $got)>, for two of the same
size, is C<$got> with the pixels that match C<$want> dimmed to a third
and those that do not in pure red.

=cut

my @RGBI = map { pack 'C3', map { hex } /(..)(..)(..)/ }
  qw( 000000 0000AA 00AA00 00AAAA AA0000 AA00AA AA5500 AAAAAA
      555555 5555FF 55FF55 55FFFF FF5555 FF55FF FFFF55 FFFFFF );

sub bsave_data ($file, $seg, $off, $len) {
  die "not a BSAVE file\n" unless length $file >= 7 && ord $file == 0xFD;
  my ($s, $o, $l) = unpack 'x v v v', $file;
  die sprintf "BSAVE of %04X:%04X, %d bytes, not %04X:%04X, %d bytes\n", $s, $o, $l, $seg, $off, $len
    unless $s == $seg && $o == $off && $l == $len;
  die "BSAVE file: short\n" if length $file < 7 + $len;
  return substr $file, 7, $len;
}

sub check_screens ($n, $files, $golden, $out) {
  my %snap;
  for(keys %$files) { $snap{$1}{$2} = 1 if /^([A-Z0-9_]+)\.(SCR|VID)\z/ }
  my @why;
  for my $s (sort keys %snap) {
    my @miss = grep { !$snap{$s}{$_} } qw( SCR VID );
    if(@miss) {
      push @why, "$n: saved $s." . ($miss[0] eq 'SCR' ? 'VID' : 'SCR') . " without $s.$miss[0]";
      next;
    }
    my $img = eval {
      render(bsave_data($files->{"$s.SCR"}, 0xB800, 0, 0x4000), bsave_data($files->{"$s.VID"}, 0x40, 0x49, 30));
    } // do { push @why, "$n: screen $s: $@" =~ s/\n\z//r; next };
    my $png = "$out/$n-$s.png";
    png_write($png, $img);
    my $gold = $golden->{$s} // do { push @why, "$n: screen $s has no golden $n-$s.png (see $png)"; next };
    my $want = png_read($gold);
    my $diff = compare($want, $img) // next;
    png_write("$out/$n-$s-diff.png", diff_image($want, $img)) if $want->{w} == $img->{w} && $want->{h} == $img->{h};
    push @why, "$n: screen $s differs from $n-$s.png: $diff (see $png and $n-$s-diff.png)";
  }
  push @why, map { "$n: saved no screen $_ for its golden $n-$_.png" } grep { !$snap{$_} } sort keys %$golden;
  return @why;
}

sub render ($scr, $vid) {
  die "video memory: ", length $scr, " bytes, not 16384\n" unless length $scr == 16384;
  die "BIOS video state: ", length $vid, " bytes, not 30\n" unless length $vid == 30;
  my $mode = ord substr $vid, 0, 1;
  my $sel = ord substr $vid, 0x66 - 0x49, 1;
  my ($bpp, @pal);
  if($mode == 4 || $mode == 5) {
    my $bright = $sel & 0x10 ? 8 : 0;
    my @c = $mode == 5 ? (3, 4, 7) : $sel & 0x20 ? (3, 5, 7) : (2, 4, 6);
    ($bpp, @pal) = (2, $RGBI[ $sel & 15 ], map { $RGBI[ $_ + $bright ] } @c);
  }
  elsif($mode == 6) {
    ($bpp, @pal) = (1, $RGBI[0], $RGBI[ $sel & 15 ]);
  }
  else { die "video mode $mode: not a CGA graphics mode\n" }
  my $per = 8 / $bpp;
  my $rgb = '';
  for my $y (0 .. 199) {
    my $row = substr $scr, ($y & 1) * 0x2000 + ($y >> 1) * 80, 80;
    my $line = '';
    for my $byte (unpack 'C*', $row) {
      for my $i (reverse 0 .. $per - 1) {
        my $c = $pal[ ($byte >> ($i * $bpp)) & ((1 << $bpp) - 1) ];
        $line .= $bpp == 2 ? $c x 2 : $c;
      }
    }
    $rgb .= $line x 2;
  }
  return { w => 640, h => 400, rgb => $rgb };
}

sub screen_text ($scr, $mode, $font) {
  my $bpp = $mode == 6 ? 1 : $mode == 4 || $mode == 5 ? 2 : die "video mode $mode: not a CGA graphics mode\n";
  my $cols = $bpp == 2 ? 40 : 80;
  my %glyph;
  for my $c (32 .. 126) {    # the first wins: a blank cell is a space
    my $g = substr $font, $c * 8, 8;
    $glyph{$g} //= chr $c;
    $glyph{ ~.$g } //= chr $c;
  }
  my @rows;
  for my $row (0 .. 24) {
    my $line = '';
    for my $col (0 .. $cols - 1) {
      my $cell = '';
      for my $y ($row * 8 .. $row * 8 + 7) {
        my $off = ($y & 1) * 0x2000 + ($y >> 1) * 80 + $col * $bpp;
        my $bits = $bpp == 1 ? ord substr $scr, $off, 1 : do {
          my $w = unpack 'n', substr $scr, $off, 2;
          my $b = 0;
          $b = $b << 1 | (($w >> (14 - 2 * $_)) & 3 ? 1 : 0) for 0 .. 7;
          $b;
        };
        $cell .= chr $bits;
      }
      $line .= $glyph{$cell} // ' ';
    }
    push @rows, $line =~ s/\s+\z//r;
  }
  return join "\n", @rows;
}

sub _chunk ($type, $data) {
  return pack('N', length $data) . $type . $data . pack 'N', _crc($type . $data);
}

my @CRC = map { my $c = $_; $c = $c & 1 ? 0xEDB88320 ^ ($c >> 1) : $c >> 1 for 1 .. 8; $c } 0 .. 255;
sub _crc ($s) {
  my $c = 0xFFFFFFFF;
  $c = $CRC[ ($c ^ $_) & 0xFF ] ^ ($c >> 8) for unpack 'C*', $s;
  return $c ^ 0xFFFFFFFF;
}

sub png_write ($path, $img) {
  my ($w, $h) = @$img{qw( w h )};
  my $raw = join '', map { "\0" . substr $img->{rgb}, $_ * $w * 3, $w * 3 } 0 .. $h - 1;
  open my $fh, '>:raw', $path or die "$path: $!\n";
  print $fh "\x89PNG\r\n\x1A\n", _chunk('IHDR', pack 'NNCCCCC', $w, $h, 8, 2, 0, 0, 0),
    _chunk('IDAT', compress($raw, 9)), _chunk('IEND', '') or die "$path: $!\n";
  close $fh or die "$path: $!\n";
}

sub png_read ($path) {
  open my $fh, '<:raw', $path or die "$path: $!\n";
  my $png = do { local $/; <$fh> };
  substr($png, 0, 8, '') eq "\x89PNG\r\n\x1A\n" or die "$path: not a PNG\n";
  my ($w, $h, $idat);
  while(length $png >= 12) {
    my ($len, $type) = unpack 'N a4', $png;
    my $data = substr $png, 8, $len;
    substr $png, 0, 12 + $len, '';
    if($type eq 'IHDR') {
      my ($depth, $colour, $interlace);
      ($w, $h, $depth, $colour, undef, undef, $interlace) = unpack 'NNCCCCC', $data;
      die "$path: not 8-bit RGB without interlace\n" unless $depth == 8 && $colour == 2 && !$interlace;
    }
    elsif($type eq 'IDAT') { $idat .= $data }
  }
  defined $w && defined $idat or die "$path: no IHDR or IDAT\n";
  my $raw = uncompress($idat) // die "$path: bad IDAT\n";
  my $stride = $w * 3;
  die "$path: IDAT is ", length $raw, " bytes, not ", ($stride + 1) * $h, "\n" unless length $raw == ($stride + 1) * $h;
  my ($rgb, @prev) = ('', (0) x $stride);
  for my $y (0 .. $h - 1) {
    my ($filter, @cur) = unpack 'C*', substr $raw, $y * ($stride + 1), $stride + 1;
    for my $i (0 .. $stride - 1) {
      my $a = $i >= 3 ? $cur[ $i - 3 ] : 0;
      my ($b, $c) = ($prev[$i], $i >= 3 ? $prev[ $i - 3 ] : 0);
      my $p = $filter == 0 ? 0 : $filter == 1 ? $a : $filter == 2 ? $b : $filter == 3 ? ($a + $b) >> 1
        : $filter == 4 ? _paeth($a, $b, $c) : die "$path: filter $filter\n";
      $cur[$i] = ($cur[$i] + $p) & 0xFF;
    }
    $rgb .= pack 'C*', @cur;
    @prev = @cur;
  }
  return { w => $w, h => $h, rgb => $rgb };
}

sub _paeth ($a, $b, $c) {
  my $p = $a + $b - $c;
  my ($pa, $pb, $pc) = (abs($p - $a), abs($p - $b), abs($p - $c));
  return $pa <= $pb && $pa <= $pc ? $a : $pb <= $pc ? $b : $c;
}

sub diff_image ($want, $got) {
  my $rgb = '';
  for my $i (0 .. $got->{w} * $got->{h} - 1) {
    my $g = substr $got->{rgb}, $i * 3, 3;
    $rgb .= $g eq substr($want->{rgb}, $i * 3, 3) ? pack('C3', map { $_ / 3 } unpack 'C3', $g) : "\xFF\0\0";
  }
  return { %$got, rgb => $rgb };
}

sub compare ($want, $got) {
  return "size $got->{w}x$got->{h}, not $want->{w}x$want->{h}"
    unless $want->{w} == $got->{w} && $want->{h} == $got->{h};
  return undef if $want->{rgb} eq $got->{rgb};
  my ($n, $x0, $y0, $x1, $y1) = (0, $want->{w}, $want->{h}, -1, -1);
  for my $y (0 .. $want->{h} - 1) {
    my $off = $y * $want->{w} * 3;
    next if substr($want->{rgb}, $off, $want->{w} * 3) eq substr($got->{rgb}, $off, $want->{w} * 3);
    for my $x (0 .. $want->{w} - 1) {
      next if substr($want->{rgb}, $off + $x * 3, 3) eq substr($got->{rgb}, $off + $x * 3, 3);
      $n++;
      $x0 = $x if $x < $x0;
      $x1 = $x if $x > $x1;
      $y0 = $y if $y < $y0;
      $y1 = $y if $y > $y1;
    }
  }
  return "$n pixels differ, in ($x0,$y0)-($x1,$y1)";
}

1;
