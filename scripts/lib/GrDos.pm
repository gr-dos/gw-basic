package GrDos;

use 5.042;
use warnings;
use File::Basename qw( basename dirname );
use File::Spec;
use DosVM;
use Exporter qw( import );

our @EXPORT_OK = qw( boot_grdos save_screen grdos_image test_floppy hd_image hd_files mbr bpb @HD_CHS );

# ABSTRACT: Boot GR-DOS in QEMU, with files on drive B: or C:

=head1 SYNOPSIS

 my $vm = boot_grdos($outdir, 'build/GWBASIC.EXE');
 $vm->wait_for(qr/^A:\\>/m, 60);
 save_screen($outdir, '1-boot.txt', $vm->screen);

 my $a = test_floppy("$outdir/a.img", 'C:\RUN');
 hd_image("$outdir/c.img", [ 'RUN.BAT' => "$outdir/RUN.BAT" ]);
 my $vm = DosVM->new(dir => $outdir, floppy_a => $a, hd => "$outdir/c.img",
   hd_chs => \@HD_CHS, serial => "$outdir/serial.log");

=head1 DESCRIPTION

C<grdos_image> fetches GR-DOS's pinned 360 KB floppy
(C<scripts/fetch-grdos-image>) and returns its path.

C<boot_grdos> boots it, unchanged, as A: with a blank 1.44 MB floppy,
F<OUTDIR/b.img>, holding FILES as B:, and returns the L<DosVM>.

C<test_floppy> copies it to PATH, a floppy for tests only, whose
F<AUTOEXEC.BAT> sets the path to A:\ and then runs COMMAND, a DOS command
line. It returns PATH.

C<hd_image> makes a hard disk image at PATH, of geometry C<@HD_CHS>
(about 20 MB), with one FAT16 partition holding FILES. Each is
C<[DOSNAME =E<gt> LOCAL]>, or C<[DOSNAME =E<gt> LOCAL, readonly =E<gt> 1]>;
DOSNAME may name directories, C<T/SMOKE/SMOKE.BAS>, which are made. It
dies if two have the same DOSNAME.
C<mbr> is its master boot record; the partition takes the whole disk
from the second track. mformat formats it, then the boot sector's OEM
name is made C<MSDOS4.0>: GR-DOS's IO.SYS, like MS-DOS 4.0's, trusts the
boot sector's BPB only under an MS-DOS, PC DOS or OS/2 name of version
3.1 or later, and otherwise works the layout out for itself and looks
for the root directory in the wrong place (F<MSINIT.ASM>). It dies
unless the BPB's total and hidden sectors (C<bpb>) are the partition's:
given the disk's geometry and the hidden sectors, mformat sizes the file
system to the partition, not the disk.

C<hd_files> returns the files in a directory of such an image, DIR as in
DOSNAME, C<T/SMOKE>, as a hash of their DOS names to their contents.

Needs C<qemu-system-i386> and mtools.

C<save_screen> writes a screen, or any text, to F<OUTDIR/NAME>.

=cut

my $scripts = File::Spec->rel2abs(dirname(__FILE__) . '/..');

our @HD_CHS = (40, 16, 63);

sub must (@cmd) { system(@cmd) == 0 or die "$cmd[0] failed: @cmd\n" }

sub grdos_image () {
  chomp(my $img = qx{"$scripts/fetch-grdos-image"});
  die "fetch-grdos-image failed\n" if $? || !-f $img;
  return $img;
}

sub test_floppy ($path, $command) {
  must('cp', grdos_image(), $path);
  chmod 0644, $path or die "$path: $!\n";
  my $bat = "$path.AUTOEXEC.BAT";
  _spew($bat, join '', map { "$_\r\n" } '@ECHO OFF', 'PATH A:\\', $command);
  must('mcopy', '-o', '-i', $path, $bat, '::AUTOEXEC.BAT');
  unlink $bat;
  return $path;
}

# The master boot record for @HD_CHS: one active FAT16 (under 32 MB)
# partition, type 04h, from cylinder 0, head 1, sector 1 to the end.
sub mbr () {
  my ($c, $h, $s) = @HD_CHS;
  my $chs = sub ($lba) {
    my $cyl = int($lba / ($h * $s));
    pack 'CCC', int($lba / $s) % $h, (($cyl >> 2) & 0xC0) | ($lba % $s + 1), $cyl & 0xFF;
  };
  my $end = $c * $h * $s - 1;
  my $entry = pack('C', 0x80) . $chs->($s) . pack('C', 0x04) . $chs->($end) . pack('VV', $s, $end + 1 - $s);
  return ("\0" x 446) . $entry . ("\0" x 48) . "\x55\xAA";
}

sub hd_image ($path, @files) {
  my %seen;
  $seen{ uc $_->[0] }++ and die "$path: '$_->[0]' twice\n" for @files;
  my ($c, $h, $s) = @HD_CHS;
  open my $fh, '>:raw', $path or die "$path: $!\n";
  print $fh mbr() or die;
  truncate $fh, $c * $h * $s * 512 or die "$path: $!\n";
  close $fh or die "$path: $!\n";
  my $part = "$path\@\@" . $s * 512;
  must('mformat', '-i', $part, '-t', $c, '-h', $h, '-s', $s, '-H', $s, '::');
  open $fh, '+<:raw', $path or die "$path: $!\n";
  sysseek $fh, $s * 512 + 3, 0 or die;
  syswrite $fh, 'MSDOS4.0' or die "$path: $!\n";
  close $fh or die "$path: $!\n";
  my $b = bpb($path);
  my (undef, undef, undef, undef, undef, undef, undef, undef, $start, $size) = unpack 'C8 V V', substr mbr(), 446, 16;
  die "$path: the boot sector says $b->{sectors} sectors from $b->{hidden}, the partition $size from $start\n"
    unless $b->{sectors} == $size && $b->{hidden} == $start;
  my %dir;
  for my $f (@files) {
    my ($name, $local, %opt) = @$f;
    my @parts = split m{/}, $name;
    for my $i (0 .. $#parts - 1) {
      my $d = join '/', @parts[0 .. $i];
      must('mmd', '-i', $part, "::$d") unless $dir{$d}++;
    }
    must('mcopy', '-i', $part, $local, "::$name");
    must('mattrib', '-i', $part, '+r', "::$name") if $opt{readonly};
  }
  return $path;
}

sub hd_files ($path, $dir) {
  my $part = "$path\@\@" . $HD_CHS[2] * 512;
  open my $fh, '-|', 'mdir', '-b', '-i', $part, "::$dir" or die "mdir: $!\n";
  my @names = map { chomp; m{([^/]+)\z} ? $1 : () } <$fh>;
  close $fh or die "mdir failed: ::$dir\n";
  my $tmp = "$path.get";
  my %files;
  for my $n (@names) {
    unlink $tmp;
    must('mcopy', '-n', '-i', $part, "::$dir/$n", $tmp);
    open my $f, '<:raw', $tmp or die "$tmp: $!\n";
    local $/;
    $files{$n} = scalar(<$f>) // '';
  }
  unlink $tmp;
  return \%files;
}

# The C: image's partition's boot sector: its BPB's total and hidden sectors.
sub bpb ($path) {
  open my $fh, '<:raw', $path or die "$path: $!\n";
  sysseek $fh, $HD_CHS[2] * 512, 0 or die;
  sysread($fh, my $boot, 512) == 512 or die "$path: short read\n";
  my ($oem, $small, $hidden, $large) = unpack 'x3 a8 x8 v x7 V V', $boot;
  return { oem => $oem, sectors => $small || $large, hidden => $hidden };
}

sub _spew ($path, $data) {
  open my $fh, '>:raw', $path or die "$path: $!\n";
  print $fh $data or die;
  close $fh or die "$path: $!\n";
}

sub boot_grdos ($out, @files) {
  my $floppy_a = grdos_image();

  my $floppy_b = "$out/b.img";
  system('mformat', '-C', '-f', 1440, '-i', $floppy_b, '::') == 0 or die "mformat failed\n";
  for my $f (@files) {
    system('mcopy', '-i', $floppy_b, $f, '::' . uc basename $f) == 0 or die "mcopy $f failed\n";
  }
  return DosVM->new(dir => $out, floppy_a => $floppy_a, floppy_b => $floppy_b);
}

sub save_screen ($out, $name, $text) {
  open my $fh, '>', "$out/$name" or die "$out/$name: $!\n";
  print $fh "$text\n" or die;
  close $fh or die;
}

1;
