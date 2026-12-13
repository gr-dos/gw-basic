use 5.042;
use warnings;
use Test::More;
use File::Temp qw( tempdir );
use FindBin;

require "$FindBin::Bin/../scripts/symbol-report";

# One OMF record: type, 16-bit length, body, checksum.
sub rec ($type, $body) {
  my $r = pack('C v', $type, length($body) + 1) . $body;
  return $r . chr((256 - unpack('%8C*', $r)) % 256);
}

sub name ($s) { chr(length $s) . $s }

my $theadr = rec(0x80, name('T.ASM'));
my $extdef = rec(0x8C, name('FOO') . "\0" . name('BAR') . "\0");
my $pubdef = rec(0x90, "\0\1" . name('BAZ') . "\x10\0" . "\0");
my $modend = rec(0x8A, "\0");

sub parse ($obj) { parse_omf('T.OBJ', $obj) }

subtest 'well-formed object' => sub {
  my ($ext, $pub) = parse($theadr . $extdef . $pubdef . $modend);
  is_deeply $ext, [qw( FOO BAR )], 'EXTDEF';
  is_deeply $pub, ['BAZ'],         'PUBDEF';

  ($ext, $pub) = parse($theadr . rec(0x90, "\0\0\0\0" . name('ABS') . "\1\0\0") . $modend);
  is_deeply $pub, ['ABS'], 'PUBDEF with a frame (segment 0)';

  ($ext) = parse($theadr . rec(0x8C, name('X') . "\x81\x02") . $modend);
  is_deeply $ext, ['X'], 'two-byte index';

  my $zero = substr($extdef, 0, -1) . "\0";
  ($ext) = parse($zero . $modend);
  is_deeply $ext, [qw( FOO BAR )], 'checksum byte 0 means unchecked';

  ok eval { parse($theadr . $modend . "\0\0\0"); 1 }, 'NUL padding after MODEND';
};

subtest 'malformed objects fail' => sub {
  my %bad = (
    'no MODEND'               => [ $theadr . $extdef,                       qr/no MODEND/ ],
    'empty file'              => [ '',                                      qr/no MODEND/ ],
    'truncated header'        => [ $theadr . "\x8C\x05",                    qr/truncated record header/ ],
    'record past end of file' => [ $theadr . substr($extdef, 0, -2),        qr/runs past the end of the file/ ],
    'zero length'             => [ $theadr . "\x8C\0\0" . $modend,          qr/length 0/ ],
    'bad checksum'            => [ substr($extdef, 0, -1) . "\x55" . $modend, qr/bad checksum/ ],
    'name past record'        => [ rec(0x8C, "\x09FOO") . $modend,          qr/0x8C.*name runs past/ ],
    'missing type index'      => [ rec(0x8C, name('FOO')) . $modend,        qr/index field runs past/ ],
    'two-byte index cut off'  => [ rec(0x8C, name('FOO') . "\x81") . $modend, qr/two-byte index/ ],
    'PUBDEF offset cut off'   => [ rec(0x90, "\0\1" . name('BAZ') . "\x10") . $modend, qr/public offset/ ],
    'PUBDEF frame cut off'    => [ rec(0x90, "\0\0\1") . $modend,           qr/frame/ ],
    'COMDEF'                  => [ rec(0xB0, name('C') . "\0\x62\1") . $modend, qr/COMDEF not supported/ ],
    'data after MODEND'       => [ $modend . $extdef,                       qr/bytes after MODEND/ ],
  );
  for my $name (sort keys %bad) {
    my ($obj, $re) = $bad{$name}->@*;
    eval { parse($obj) };
    like $@, qr/^T\.OBJ: /, "$name names the file";
    like $@, $re, $name;
  }
};

subtest 'classify' => sub {
  is classify('F', 'NEAR'),  'routine';
  is classify('F', 'FAR'),   'routine';
  is classify('D', 'BYTE'),  'data (BYTE)';
  is classify('D', 'ABS'),   'data (ABS)';
  eval { classify('X', undef) };
  like $@, qr/^X: no EXTRN declaration/, 'no declaration fails';
  eval { classify('X', 'NAER') };
  like $@, qr/^X: unknown EXTRN type 'NAER'/, 'unknown type fails';
};

subtest 'main fails on an unclassifiable symbol' => sub {
  my $tmp = tempdir(CLEANUP => 1);
  mkdir "$tmp/$_" for qw( src obj );
  for([ 'A.ASM', "\tEXTRN\tFOO:NEAR\r\n" ], [ 'B.ASM', "; mentions BAR only in a comment\r\n" ]) {
    open my $fh, '>', "$tmp/src/$_->[0]" or die; print $fh $_->[1]; close $fh or die;
  }
  open my $fh, '>:raw', "$tmp/obj/A.OBJ" or die;
  print $fh $theadr . $extdef . $modend;
  close $fh or die;

  my $out = '';
  open my $stdout, '>', \$out or die;
  my $old = select $stdout;
  eval { main("$tmp/src", "$tmp/obj") };
  select $old;
  like $@, qr/cannot classify.*BAR: no EXTRN declaration/s, 'dies naming BAR';
  is $out, '', 'and prints no report';
};

done_testing;
