use 5.042;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/lib";
use Fake qw( checkout write_file read_file run fake );

# scripts/reference-build in a fake checkout: fetch-grdos prints a
# directory holding a fake MASM.EXE, and dosbox-x is t/fake/dosbox-x.
my $co = checkout('reference-build');
write_file("$co/scripts/fetch-grdos", "#!/bin/sh\necho '$co/grdos'\n", 0755);
write_file("$co/grdos/v4.0/src/TOOLS/MASM.EXE", 'masm');
fake('dosbox-x', "$co/bin/dosbox-x");
my %env = (PATH => "$co/bin:$ENV{PATH}");

my $src = "$co/build/src";
write_file("$src/$_", "; $_\r\n") for qw( A.ASM B.ASM X.H GIO86U MSDOSU );

sub build ($out, %more) { run({ %env, %more }, "$co/scripts/reference-build", $src, $out) }

my $out = "$co/build/masm";

subtest 'a good build' => sub {
  my ($status, $log) = build($out);
  is $status, 0, 'passes' or diag $log;
  like $log, qr/reference build: OK, 2 modules/, 'says so';
  is read_file("$out/OBJ/A.OBJ"), "obj:; A.ASM\r\n", 'objects written';
  like read_file("$out/manifest.sha256"), qr/A\.OBJ\n.*B\.OBJ\n/, 'manifest written';
};

subtest 'failures' => sub {
  my %fail = (
    'emulator hangs'     => [ { FAKE_DOSBOX_HANG => 1, M1_TIMEOUT => 1 }, qr/dosbox-x timed out after 1 s/ ],
    'emulator fails'     => [ { FAKE_DOSBOX_EXIT => 3 },   qr/dosbox-x exited with status 3/ ],
    'a module is missing' => [ { FAKE_DOSBOX_SKIP => 'B' }, qr/FAILED: B \(logs/ ],
    'a severe error'     => [ { FAKE_DOSBOX_SEVERE => 'A' }, qr/FAILED: A \(logs/ ],
  );
  for my $name (sort keys %fail) {
    my ($more, $re) = $fail{$name}->@*;
    my ($status, $log) = build($out, %$more);
    isnt $status, 0, "$name: fails";
    like $log, $re, "$name: says why";
    ok !-e "$out/manifest.sha256", "$name: no manifest";
  }
};

subtest 'unsafe output directories are refused' => sub {
  write_file("$co/upstream/GWMAIN.ASM", 'source');
  write_file("$co/build/mine/keep", 'mine');
  for([ $co, 'the checkout' ], [ "$co/upstream", 'upstream/' ],
      [ "$co/build/mine", 'an unmarked directory' ], [ $src, "prepare-tree's output" ]) {
    my ($dir, $name) = @$_;
    my ($status, $out) = build($dir);
    isnt $status, 0, "refuses $name";
    like $out, qr/^reference-build: /m, 'says so';
  }
  is read_file("$co/upstream/GWMAIN.ASM"), 'source', 'upstream untouched';
  is read_file("$co/build/mine/keep"), 'mine', 'unmarked directory untouched';
  ok -e "$src/A.ASM", "prepare-tree's output untouched";
};

done_testing;
