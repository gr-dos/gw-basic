package Fake;

use 5.042;
use warnings;
use Exporter qw( import );
use File::Basename qw( dirname );
use File::Copy qw( copy );
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use FindBin;

our @EXPORT_OK = qw( checkout write_file read_file run fake );

# ABSTRACT: Fake checkouts and stand-in tools for testing the build scripts

my $repo = "$FindBin::Bin/..";

# A temporary checkout holding copies of the named scripts (paths under
# scripts/), plus what every script needs: reset-outdir and lib/OutDir.pm.
sub checkout (@scripts) {
  my $co = tempdir(CLEANUP => 1);
  for my $s (@scripts, 'reset-outdir', 'lib/OutDir.pm') {
    make_path(dirname("$co/scripts/$s"));
    copy("$repo/scripts/$s", "$co/scripts/$s") or die "$s: $!";
    chmod 0755, "$co/scripts/$s" or die;
  }
  return $co;
}

sub write_file ($path, $data, $mode = 0644) {
  make_path(dirname($path));
  open my $fh, '>:raw', $path or die "$path: $!";
  print $fh $data;
  close $fh or die "$path: $!";
  chmod $mode, $path or die;
}

sub read_file ($path) {
  open my $fh, '<:raw', $path or die "$path: $!";
  local $/;
  return scalar <$fh>;
}

# Install the stand-in t/fake/NAME as $path.
sub fake ($name, $path) {
  write_file($path, read_file("$repo/t/fake/$name"), 0755);
}

# Run a command with extra environment variables; return its exit status
# and its combined output.
sub run ($env, @cmd) {
  local %ENV = (%ENV, %$env);
  delete $ENV{$_} for grep { !defined $ENV{$_} } keys %ENV;
  my $cmd = join ' ', map { "'" . s/'/'\\''/gr . "'" } @cmd;
  my $out = qx{$cmd 2>&1};
  return ($? >> 8, $out);
}

1;
