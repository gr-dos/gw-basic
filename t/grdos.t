use 5.042;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/../scripts/lib";
use File::Temp qw( tempdir );
use GrDos qw( mbr bpb hd_image hd_files @HD_CHS );

# scripts/lib/GrDos.pm's master boot record for the C: image, and the
# image (with mtools); scripts/run-tests boots it.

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

subtest 'C: image' => sub {
  plan skip_all => 'needs mtools' unless grep { -x "$_/mformat" } split /:/, $ENV{PATH};
  my $dir = tempdir(CLEANUP => 1);
  open my $fh, '>', "$dir/x" or die; print $fh "x\r\n"; close $fh;
  my $img = hd_image("$dir/c.img", [ 'A.TXT' => "$dir/x" ], [ 'T/B/B.TXT' => "$dir/x", readonly => 1 ]);
  my ($c, $h, $s) = @HD_CHS;
  is -s $img, $c * $h * $s * 512, 'the whole disk';
  my $b = bpb($img);
  is $b->{oem}, 'MSDOS4.0', 'an OEM name IO.SYS trusts';
  is_deeply [ $b->{hidden}, $b->{sectors} ], [ $s, $c * $h * $s - $s ], 'the BPB is the partition';
  my $part = "$img\@\@" . $s * 512;
  like scalar(qx{mdir -b -i $part ::T/B}), qr{^::/T/B/B\.TXT$}m, 'in a directory';
  like scalar(qx{mattrib -i $part ::T/B/B.TXT}), qr/^[^:]*R/, 'read-only';
  unlike scalar(qx{mattrib -i $part ::A.TXT}), qr/^[^:]*R/, 'others are not';
  ok !eval { hd_image("$dir/d.img", [ 'T/A.TXT' => "$dir/x" ], [ 't/a.txt' => "$dir/x" ]); 1 }, 'a name twice';
  like $@, qr{'t/a\.txt' twice}, 'says so';
  ok !-e "$dir/d.img", 'before making anything';
  is_deeply hd_files($img, 'T/B'), { 'B.TXT' => "x\r\n" }, 'files read back from a directory';
};

done_testing;
