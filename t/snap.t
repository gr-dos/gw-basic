use 5.042;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/../scripts/lib";
use File::Temp qw( tempdir );
use Compress::Zlib qw( compress );
use Snap qw( bsave_data check_screens render png_write png_read compare diff_image screen_text );

# scripts/lib/Snap.pm: a screen a test saved, drawn as scripts/run-tests
# compares it with its golden.

my $dir = tempdir(CLEANUP => 1);

# A BSAVE file of DATA, padded to a record as GW-BASIC writes it.
sub bsave ($seg, $off, $data) {
  my $f = pack('C v v v', 0xFD, $seg, $off, length $data) . $data;
  return $f . "\x1A" x (-length($f) % 128);
}

# The BIOS video state from 0040:0049, mode MODE and colour select SEL.
sub vid ($mode, $sel) { my $v = "\0" x 30; substr($v, 0, 1) = chr $mode; substr($v, 0x1D, 1) = chr $sel; $v }

# Video memory with BYTES at pixel row Y's start.
sub scr (%rows) {
  my $s = "\0" x 0x4000;
  substr($s, ($_ & 1) * 0x2000 + ($_ >> 1) * 80, length $rows{$_}) = $rows{$_} for keys %rows;
  return $s;
}

# The colour of picture pixel X, Y.
sub px ($img, $x, $y) { unpack 'H6', substr $img->{rgb}, ($y * $img->{w} + $x) * 3, 3 }

subtest 'BSAVE data' => sub {
  is bsave_data(bsave(0xB800, 0, 'abc'), 0xB800, 0, 3), 'abc', 'as long as the header says';
  ok !eval { bsave_data('abc', 0, 0, 3); 1 }, 'not a BSAVE file';
  ok !eval { bsave_data(pack('C v v v', 0xFD, 0, 0, 10) . 'abc', 0, 0, 10); 1 }, 'short';
  for([ 0xB000, 0, 3, 'segment' ], [ 0xB800, 1, 3, 'offset' ], [ 0xB800, 0, 2, 'length' ]) {
    my ($seg, $off, $len, $what) = @$_;
    ok !eval { bsave_data(bsave($seg, $off, 'abc' x 2), 0xB800, 0, 3); 1 }, "another $what";
    like $@, qr/BSAVE of \w{4}:\w{4}, \d+ bytes, not B800:0000, 3 bytes/, 'says so';
  }
};

subtest 'check_screens' => sub {
  my $scr = bsave(0xB800, 0, scr(0 => "\x1B"));
  my $vid = bsave(0x40, 0x49, vid(4, 0x30));
  my $out = tempdir(CLEANUP => 1);
  my %one = ('ONE.SCR' => $scr, 'ONE.VID' => $vid, 'T.BAS' => '', 'RESULT.TXT' => '');
  my @why = check_screens('T', \%one, {}, $out);
  is_deeply \@why, ["T: screen ONE has no golden T-ONE.png (see $out/T-ONE.png)"], 'no golden';
  ok -s "$out/T-ONE.png", 'the picture is written';
  png_write("$dir/T-ONE.png", png_read("$out/T-ONE.png"));
  is_deeply [ check_screens('T', \%one, { ONE => "$dir/T-ONE.png" }, $out) ], [], 'the golden matches';
  is_deeply [ check_screens('T', {}, { ONE => "$dir/T-ONE.png" }, $out) ],
    ['T: saved no screen ONE for its golden T-ONE.png'], 'a golden without its screen';
  is_deeply [ check_screens('T', { 'ONE.VID' => $vid }, {}, $out) ], ['T: saved ONE.VID without ONE.SCR'], 'no .SCR';
  is_deeply [ check_screens('T', { 'ONE.SCR' => $scr }, {}, $out) ], ['T: saved ONE.SCR without ONE.VID'], 'no .VID';
  my %wrong = (%one, 'ONE.SCR' => bsave(0xB000, 0, scr()));
  like join('', check_screens('T', \%wrong, { ONE => "$dir/T-ONE.png" }, $out)),
    qr/^T: screen ONE: BSAVE of B000:0000, 16384 bytes, not B800:0000/, 'saved from elsewhere';
  my %other = (%one, 'ONE.SCR' => bsave(0xB800, 0, scr(0 => "\x1F")));
  my ($why) = check_screens('T', \%other, { ONE => "$dir/T-ONE.png" }, $out);
  like $why, qr/^T: screen ONE differs from T-ONE\.png: 4 pixels differ, in \(4,0\)-\(5,1\)/, 'a screen that differs';
  ok -s "$out/T-ONE-diff.png", 'and where';
};

subtest '320x200' => sub {
  my $s = scr(0 => "\x1B", 1 => "\xC0");    # 0, 1, 2, 3; then 3
  my $img = render($s, vid(4, 0x11));
  is_deeply [ @$img{qw( w h )} ], [ 640, 400 ], '640x400';
  is px($img, 0, 0), '0000aa', 'colour 0: the background, blue';
  is_deeply [ map { px($img, $_, 0) } 2, 4, 6 ], [qw( 55ff55 ff5555 ffff55 )], 'palette 0, bright';
  is_deeply [ map { px($img, $_, 1) } 1, 2, 3 ], [qw( 0000aa 55ff55 55ff55 )], 'two by two';
  is px($img, 0, 2), 'ffff55', 'an odd row from the second bank';
  my $p1 = render($s, vid(4, 0x20));
  is_deeply [ map { px($p1, $_, 0) } 0, 2, 4, 6 ], [qw( 000000 00aaaa aa00aa aaaaaa )], 'palette 1, not bright';
  my $bw = render($s, vid(5, 0x00));
  is_deeply [ map { px($bw, $_, 0) } 2, 4, 6 ], [qw( 00aaaa aa0000 aaaaaa )], 'mode 5';
};

subtest '640x200' => sub {
  my $img = render(scr(0 => "\x81"), vid(6, 0x3F));
  is_deeply [ map { px($img, $_, 0) } 0, 1, 6, 7 ], [qw( ffffff 000000 000000 ffffff )], 'a pixel a bit';
  is px($img, 7, 1), 'ffffff', 'two rows high';
  is px(render(scr(0 => "\x80"), vid(6, 0x0E)), 0, 0), 'ffff55', 'the foreground from the colour select';
};

subtest 'not a graphics screen' => sub {
  ok !eval { render(scr(), vid(3, 0)); 1 }, 'text mode';
  like $@, qr/video mode 3/, 'says so';
  ok !eval { render('x', vid(4, 0)); 1 }, 'short video memory';
};

subtest 'PNG' => sub {
  my $img = render(scr(0 => "\x1B", 9 => "\xE4"), vid(4, 0x30));
  png_write("$dir/a.png", $img);
  is_deeply png_read("$dir/a.png"), $img, 'written and read back';
  # A 2x5 picture, each row 10 20 30, 40 60 80: unfiltered, then with
  # each filter, from the row above.
  my @row = ([ 1, 10, 20, 30, 30, 40, 50 ], [ 2, (0) x 6 ], [ 3, 5, 10, 15, 15, 20, 25 ], [ 4, (0) x 6 ]);
  my $raw = pack 'C*', 0, 10, 20, 30, 40, 60, 80, map {@$_} @row;
  my $chunk = sub ($t, $d) { pack('N', length $d) . $t . $d . "\0\0\0\0" };
  open my $fh, '>:raw', "$dir/f.png" or die;
  print $fh "\x89PNG\r\n\x1A\n", $chunk->('IHDR', pack 'NNCCCCC', 2, 5, 8, 2, 0, 0, 0),
    $chunk->('IDAT', compress($raw)), $chunk->('IEND', '');
  close $fh;
  my $f = png_read("$dir/f.png");
  is unpack('H*', $f->{rgb}), '0a141e283c50' x 5, 'filters none, sub, up, average, Paeth';
  ok !eval { png_read("$dir/nowhere.png"); 1 }, 'no file';
};

subtest 'compare' => sub {
  my $a = render(scr(0 => "\xFF"), vid(6, 0x3F));
  my $b = render(scr(0 => "\xFE"), vid(6, 0x3F));
  is compare($a, $a), undef, 'the same';
  is compare($a, $b), '2 pixels differ, in (7,0)-(7,1)', 'how many, and where';
  like compare($a, { w => 1, h => 1, rgb => '...' }), qr/size 1x1, not 640x400/, 'sizes';
  my $d = diff_image($a, $b);
  is_deeply [ px($d, 7, 1), px($d, 0, 0), px($d, 8, 0) ], [qw( ff0000 555555 000000 )], 'red where they differ, else dimmed';
};

subtest 'text on a graphics screen' => sub {
  my $font = "\0" x 1024;
  substr($font, ord('A') * 8, 8) = "\x18\x3C\x66\x66\x7E\x66\x66\0";
  substr($font, ord('B') * 8, 8) = "\xFC\x66\x66\x7C\x66\x66\xFC\0";
  my %rows;
  for my $y (0 .. 7) {
    my $a = ord substr $font, ord('A') * 8 + $y, 1;
    my $b = ord substr $font, ord('B') * 8 + $y, 1;
    $rows{$y} = chr($a) . chr(~$b & 0xFF);              # 640x200: A, reverse B
    $rows{ 8 + $y } = pack 'n', _wide($a);              # 320x200: A in colour 2
  }
  my $s = scr(%rows);
  like screen_text($s, 6, $font), qr/\AAB\n/, '640x200, reverse video too';
  my @rows = split /\n/, screen_text($s, 6, $font), -1;
  is scalar @rows, 25, '25 rows';
  like screen_text($s, 4, $font), qr/\A[^\n]*\nA\n/, '320x200';
};

# A row of 8 pixels in colour 2, 2 bits each.
sub _wide ($bits) { my $w = 0; $w = $w << 2 | ($bits >> (7 - $_) & 1 ? 2 : 0) for 0 .. 7; $w }

done_testing;
