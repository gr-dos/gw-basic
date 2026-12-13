use 5.042;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/../scripts/lib";
use GrDos qw( mbr @HD_CHS );

# scripts/lib/GrDos.pm's master boot record for the C: image. Making the
# image needs mtools; scripts/run-tests boots it.

subtest 'master boot record' => sub {
  my $m = mbr();
  is length $m, 512, 'a sector';
  is substr($m, 510), "\x55\xAA", 'signature';
  my ($boot, $h0, $s0, $c0, $type, $h1, $s1, $c1, $lba, $n) = unpack 'C8 V V', substr $m, 446, 16;
  my ($c, $h, $s) = @HD_CHS;
  is_deeply [ $boot, $type ], [ 0x80, 0x04 ], 'active, FAT16 under 32 MB';
  is_deeply [ $c0 | ($s0 & 0xC0) << 2, $h0, $s0 & 0x3F ], [ 0, 1, 1 ], 'starts at 0/1/1';
  is_deeply [ $c1 | ($s1 & 0xC0) << 2, $h1, $s1 & 0x3F ], [ $c - 1, $h - 1, $s ], 'ends at the last sector';
  is_deeply [ $lba, $n ], [ $s, $c * $h * $s - $s ], 'LBA start and size';
  is substr($m, 462, 48), "\0" x 48, 'no other partition';
};

done_testing;
