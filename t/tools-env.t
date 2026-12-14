use 5.042;
use warnings;
use Test::More;
use File::Copy qw( copy );
use File::Temp qw( tempdir );
use FindBin;

# scripts/tools-env in a fake checkout whose fetch scripts print the paths
# of stub tools, so a tool can be replaced at the same path.
my $co = tempdir(CLEANUP => 1);
mkdir $_ for "$co/scripts", "$co/tools", "$co/tools/watcom", "$co/tools/watcom/binl64";
copy("$FindBin::Bin/../scripts/tools-env", "$co/scripts/tools-env") or die $!;
chmod 0755, "$co/scripts/tools-env" or die $!;

sub script ($path, $text) {
  open my $fh, '>', $path or die "$path: $!";
  print $fh "#!/bin/sh\n$text";
  close $fh or die;
  chmod 0755, $path or die;
}

my $jwasm = "$co/tools/jwasm";
my $wlink = "$co/tools/watcom/binl64/wlink";
script("$co/scripts/fetch-jwasm",  "echo $jwasm\n");
script("$co/scripts/fetch-watcom", "echo $co/tools/watcom\n");
my $grdos = "$co/tools/gr-dos";
script("$co/scripts/fetch-grdos", "echo $grdos\n");
mkdir $_ for $grdos, "$grdos/scripts";
# GR-DOS's Perl scripts, as stubs that compile.
sub perl_script ($path, $text) {
  open my $fh, '>', $path or die "$path: $!";
  print $fh "#!/usr/bin/env perl\n$text";
  close $fh or die;
  chmod 0755, $path or die;
}
perl_script("$grdos/scripts/$_", "1;\n") for qw( mslink-layout msexe );
# The perl on PATH, as a wrapper that can be replaced.
my $bin = "$co/bin";
mkdir $bin;
my $real_perl = $^X;
script("$bin/perl", "exec '$real_perl' \"\$@\"\n");
$ENV{PATH} = "$bin:$ENV{PATH}";
# Like the real one, the stub would take options from JWASM: it fails if set.
my $jwasm_stub = "[ -z \"\${JWASM+set}\" ] || exit 1\necho 'JWasm v2.20'\n";
script($jwasm, $jwasm_stub);
script($wlink, "echo 'Open Watcom Linker Version 2.0'\n");

my $env = "$co/build/tools.env";

sub run () { system("$co/scripts/tools-env", $env) == 0 or die "tools-env failed: $?" }

sub env_file () {
  open my $fh, '<', $env or die "$env: $!";
  local $/;
  return scalar <$fh>;
}

run();
my $first = env_file();
like $first, qr/^JWASM_EXE=\Q$jwasm\E$/m,       'JWASM_EXE';
like $first, qr/^GRDOS=\Q$grdos\E$/m,            'GRDOS';
like $first, qr/^export JWASM_EXE WATCOM GRDOS$/m, 'exported';
unlike $first, qr/^JWASM=/m, 'not JWASM, which JWasm reads options from';
like $first, qr/^WATCOM=\Q$co\E\/tools\/watcom$/m, 'WATCOM';
like $first, qr/^JWASM_SHA256=[0-9a-f]{64}$/m,   'JWASM_SHA256';
like $first, qr/^WLINK_SHA256=[0-9a-f]{64}$/m,   'WLINK_SHA256';
like $first, qr/^MSEXE_SHA256=[0-9a-f]{64}$/m,   'MSEXE_SHA256';
like $first, qr/^MSLINK_LAYOUT_SHA256=[0-9a-f]{64}$/m, 'MSLINK_LAYOUT_SHA256';
like $first, qr/^PERL=\Q$bin\E\/perl$/m,         'PERL, the one on PATH';
like $first, qr/^PERL_SHA256=[0-9a-f]{64}$/m,    'PERL_SHA256';

# Unchanged tools: the file is left alone (same inode, so the same mtime).
my $inode = (stat $env)[1];
run();
is env_file(), $first, 'unchanged tools: same contents';
is +(stat $env)[1], $inode, 'unchanged tools: file not replaced';

# A JWASM variable of the caller's does not reach jwasm.
{
  local $ENV{JWASM} = '-Zf';
  run();
  is env_file(), $first, 'JWASM set: jwasm still runs, same contents';
}

# A different assembler at the same path changes the file.
script($jwasm, "$jwasm_stub# rebuilt with another patch set\n");
run();
my $second = env_file();
isnt $second, $first, 'replaced jwasm at the same path: contents change';
isnt +(stat $env)[1], $inode, 'replaced jwasm: file replaced';
is +($second =~ /^JWASM_EXE=(.*)$/m)[0], $jwasm, 'path is the same';

# Likewise for the linker.
script($wlink, "echo 'Open Watcom Linker Version 2.0'\n# another snapshot\n");
run();
isnt env_file(), $second, 'replaced wlink at the same path: contents change';

# Likewise for GR-DOS's scripts, and the perl that runs them.
for my $s (qw( msexe mslink-layout )) {
  my $was = env_file();
  perl_script("$grdos/scripts/$s", "1;\n# changed in place\n");
  run();
  isnt env_file(), $was, "replaced $s at the same path: contents change";
}
{
  my $was = env_file();
  script("$bin/perl", "exec '$real_perl' \"\$@\"\n# another perl\n");
  run();
  isnt env_file(), $was, 'replaced perl at the same path: contents change';
}

# A GR-DOS checkout without msexe, or with one that is not executable or
# does not compile, is an error, and the old file stays.
my $before = env_file();
unlink "$grdos/scripts/msexe" or die;
isnt system("$co/scripts/tools-env $env 2>/dev/null"), 0, 'no msexe fails';
is env_file(), $before, 'and leaves tools.env as it was';
perl_script("$grdos/scripts/msexe", "1;\n");
chmod 0644, "$grdos/scripts/msexe" or die;
isnt system("$co/scripts/tools-env $env 2>/dev/null"), 0, 'msexe not executable fails';
perl_script("$grdos/scripts/msexe", "this is not perl (\n");
isnt system("$co/scripts/tools-env $env 2>/dev/null"), 0, 'msexe that does not compile fails';
is env_file(), $before, 'and leaves tools.env as it was';
perl_script("$grdos/scripts/msexe", "1;\n");

# A tool that does not run is an error, and the old file stays.
script($jwasm, "exit 1\n");
isnt system("$co/scripts/tools-env $env 2>/dev/null"), 0, 'broken jwasm fails';
is env_file(), $before, 'and leaves tools.env as it was';
ok !-e "$env.tmp", 'no temporary file left';

done_testing;
