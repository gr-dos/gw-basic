package OutDir;

use 5.042;
use warnings;
use Cwd qw( abs_path );
use Exporter qw( import );
use File::Basename qw( basename dirname );
use File::Path qw( make_path remove_tree );
use File::Spec;

our @EXPORT_OK = qw( canonical check_outdir reset_outdir );

# ABSTRACT: Safe handling of output directories that a tool deletes and rewrites

=head1 SYNOPSIS

 use OutDir qw( reset_outdir );
 my $abs = reset_outdir($dir, 'prepare-tree');

=head1 DESCRIPTION

Every script that deletes and rewrites an output directory goes through
C<reset_outdir>, so none of them can be pointed at source by mistake.

The directory must not be the checkout itself or one of its ancestors, and
inside the checkout it must be under C<build/>. If it exists it must be a
directory that is empty or carries the tool's marker file, C<.TOOL> (for
example C<.prepare-tree>), which C<reset_outdir> writes into every
directory it makes. So a tool only ever deletes a directory that it made
itself. Anything else is refused and nothing is deleted.

=cut

my $default_checkout = abs_path(dirname(__FILE__) . '/../..');

# The canonical absolute form of $path, which need not exist yet.
sub canonical ($path) {
  my $p = File::Spec->rel2abs($path) =~ s{(?<=.)/+\z}{}r;
  my @tail;
  until(-e $p || -l $p) {
    my $base = basename($p);
    die "$path: '.' and '..' are not allowed below a missing directory\n"
      if $base eq '.' || $base eq '..';
    unshift @tail, $base;
    $p = dirname($p);
  }
  my $abs = abs_path($p) // die "$path: $!\n";
  return join '/', $abs eq '/' ? '' : $abs, @tail;
}

# Die unless $dir is safe for $tool to delete and rewrite; return its
# canonical path.
sub check_outdir ($dir, $tool, $checkout = $default_checkout) {
  my $abs = canonical($dir);
  my $top = canonical($checkout);
  die "$dir: refusing to overwrite the checkout or a directory above it\n"
    if $abs eq $top || index("$top/", "$abs/") == 0 || $abs eq '';
  die "$dir: inside the checkout, an output directory must be under build/\n"
    if index($abs, "$top/") == 0 && index($abs, "$top/build/") != 0;
  return $abs unless -e $abs || -l $abs;
  die "$dir: not a directory\n" if -l $abs || !-d $abs;
  opendir my $dh, $abs or die "$dir: $!\n";
  my @entries = grep { $_ ne '.' && $_ ne '..' } readdir $dh;
  die "$dir: not empty and not made by $tool (no .$tool); refusing to delete it\n"
    if @entries && !-f "$abs/.$tool";
  return $abs;
}

# Check $dir, then delete it and make it again, empty but for $tool's
# marker. Returns its canonical path.
sub reset_outdir ($dir, $tool, $checkout = $default_checkout) {
  my $abs = check_outdir($dir, $tool, $checkout);
  if(-e $abs) {
    remove_tree($abs, { error => \my $err });
    die "$dir: cannot delete: " . join(', ', map { values %$_ } @$err) . "\n"
      if $err && @$err;
  }
  make_path($abs);
  open my $fh, '>', "$abs/.$tool" or die "$abs/.$tool: $!\n";
  print $fh "Made by scripts/$tool, which deletes and rewrites this directory.\n"
    or die "$abs/.$tool: $!\n";
  close $fh or die "$abs/.$tool: $!\n";
  return $abs;
}

1;
