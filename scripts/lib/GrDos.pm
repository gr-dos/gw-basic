package GrDos;

use 5.042;
use warnings;
use File::Basename qw( basename dirname );
use File::Spec;
use DosVM;
use Exporter qw( import );

our @EXPORT_OK = qw( boot_grdos save_screen );

# ABSTRACT: Boot GR-DOS in QEMU with files on drive B:

=head1 SYNOPSIS

 my $vm = boot_grdos($outdir, 'build/GWBASIC.EXE');
 $vm->wait_for(qr/^A:\\>/m, 60);
 save_screen($outdir, '1-boot.txt', $vm->screen);

=head1 DESCRIPTION

C<boot_grdos> fetches GR-DOS's pinned 360 KB floppy
(C<scripts/fetch-grdos-image>) and boots it, unchanged, as A: with a blank
1.44 MB floppy, F<OUTDIR/b.img>, holding FILES as B:, and returns the
L<DosVM>. Needs C<qemu-system-i386> and mtools.

C<save_screen> writes a screen, or any text, to F<OUTDIR/NAME>.

=cut

my $scripts = File::Spec->rel2abs(dirname(__FILE__) . '/..');

sub boot_grdos ($out, @files) {
  chomp(my $floppy_a = qx{"$scripts/fetch-grdos-image"});
  die "fetch-grdos-image failed\n" if $? || !-f $floppy_a;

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
