use 5.042;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/lib";
use Fake qw( checkout write_file read_file run fake );

# scripts/reference-build in a fake checkout: fetch-grdos prints a
# directory holding a fake MASM.EXE and LINK.EXE, and dosbox-x is
# t/fake/dosbox-x.
my $co = checkout('reference-build', 'lib/link-order.sh');
write_file("$co/scripts/fetch-grdos", "#!/bin/sh\necho '$co/grdos'\n", 0755);
write_file("$co/grdos/v4.0/src/TOOLS/MASM.EXE", 'masm');
write_file("$co/grdos/v4.0/src/TOOLS/LINK.EXE", 'link');
fake('dosbox-x', "$co/bin/dosbox-x");
my %env = (PATH => "$co/bin:$ENV{PATH}");

# Microsoft's modules, as few as the link order allows, and two of ours.
my $src = "$co/build/src";
write_file("$src/$_", "<$_>") for qw( GWDATA.ASM B.ASM ITSA86.ASM BIBOOT.ASM X.H GIO86U MSDOSU );
my $oem = "$co/src/oem";
write_file("$oem/$_", "<$_>") for qw( OEMB.ASM OEMA.ASM );

sub build ($out, %more) { run({ %env, %more }, "$co/scripts/reference-build", $src, $oem, $out) }

my $out = "$co/build/masm";

subtest 'a good build' => sub {
  my ($status, $log) = build($out);
  is $status, 0, 'passes' or diag $log;
  like $log, qr/reference build: OK, 4 \+ 2 modules, GWBASIC\.EXE \d+ bytes/, 'says so';
  is read_file("$out/OBJ/B.OBJ"), "obj:<B.ASM>", "Microsoft's objects written";
  is read_file("$out/OEMOBJ/OEMA.OBJ"), "obj:<OEMA.ASM>", 'ours written';
  is read_file("$out/GWBASIC.EXE"),
    join('', map { "obj:<$_.ASM>" } qw( GWDATA B OEMA OEMB ITSA86 BIBOOT )), 'linked in order';
  like read_file("$out/manifest.sha256"),
    qr/OEM\/OEMA\.ASM\n(?:.*\n)*.*  OBJ\/B\.OBJ\n(?:.*\n)*.*  OEMOBJ\/OEMB\.OBJ\n.*  GWBASIC\.EXE\n\z/,
    'manifest: inputs, objects, executable';
};

sub check () { run({ %env }, "$co/scripts/reference-build", '--check', $src, $oem, $out) }

subtest '--check' => sub {
  my ($status, $log) = build($out);
  is $status, 0, 'build' or diag $log;
  ($status, $log) = check();
  is $status, 0, 'a fresh build passes' or diag $log;
  like $log, qr/complete and current/, 'says so';

  my $tools = "$co/grdos/v4.0/src/TOOLS";
  my %stale = (
    'an object changed'   => [ sub { write_file("$out/OBJ/B.OBJ", 'bad') },  qr/outputs are missing or do not match/ ],
    'an object deleted'   => [ sub { unlink "$out/OBJ/B.OBJ" },              qr/outputs are missing or do not match/ ],
    'one of ours deleted' => [ sub { unlink "$out/OEMOBJ/OEMA.OBJ" },        qr/outputs are missing or do not match/ ],
    'the executable changed' => [ sub { write_file("$out/GWBASIC.EXE", 'bad') }, qr/outputs are missing or do not match/ ],
    'the manifest deleted' => [ sub { unlink "$out/manifest.sha256" },        qr/no manifest/ ],
    'an object unlisted'  => [ sub { edit_manifest(sub { s/^.*OBJ\/B\.OBJ\n//m }) }, qr/not those of the modules/ ],
    'the executable unlisted' => [ sub { edit_manifest(sub { s/^.*GWBASIC\.EXE\n//m }) }, qr/not those of the modules/ ],
    'a source changed'    => [ sub { write_file("$src/B.ASM", 'new') },      qr/inputs have changed/ ],
    'a header changed'    => [ sub { write_file("$src/X.H", 'new') },        qr/inputs have changed/ ],
    'a module added'      => [ sub { write_file("$src/C.ASM", 'new') },      qr/inputs have changed/ ],
    'one of ours changed' => [ sub { write_file("$oem/OEMA.ASM", 'new') },   qr/inputs have changed/ ],
    'one of ours added'   => [ sub { write_file("$oem/OEMC.ASM", 'new') },   qr/inputs have changed/ ],
    'MASM.EXE changed'    => [ sub { write_file("$tools/MASM.EXE", 'masm2') }, qr/inputs have changed/ ],
    'LINK.EXE changed'    => [ sub { write_file("$tools/LINK.EXE", 'link2') }, qr/inputs have changed/ ],
    'the link order changed' => [ sub { write_file("$co/scripts/lib/link-order.sh",
                                    read_file("$co/scripts/lib/link-order.sh") . "\n") }, qr/inputs have changed/ ],
  );
  for my $name (sort keys %stale) {
    my ($break, $re) = $stale{$name}->@*;
    my %saved = map { $_ => read_file($_) } "$src/B.ASM", "$src/X.H", "$oem/OEMA.ASM",
      "$tools/MASM.EXE", "$tools/LINK.EXE", "$co/scripts/lib/link-order.sh";
    ($status, $log) = build($out);
    is $status, 0, "$name: build" or diag $log;
    $break->();
    ($status, $log) = check();
    isnt $status, 0, "$name: --check fails";
    like $log, $re, "$name: says why";
    write_file($_, $saved{$_}) for keys %saved;
    unlink "$src/C.ASM", "$oem/OEMC.ASM";
  }
};

sub edit_manifest ($fn) {
  local $_ = read_file("$out/manifest.sha256");
  $fn->();
  write_file("$out/manifest.sha256", $_);
}

subtest 'failures' => sub {
  my %fail = (
    'emulator hangs'     => [ { FAKE_DOSBOX_HANG => 1, M1_TIMEOUT => 1 }, qr/dosbox-x timed out after 1 s/ ],
    'emulator fails'     => [ { FAKE_DOSBOX_EXIT => 3 },   qr/dosbox-x exited with status 3/ ],
    'a module is missing' => [ { FAKE_DOSBOX_SKIP => 'B' }, qr/FAILED: B \(logs/ ],
    'a severe error'     => [ { FAKE_DOSBOX_SEVERE => 'B' }, qr/FAILED: B \(logs/ ],
    'one of ours fails'  => [ { FAKE_DOSBOX_SEVERE => 'OEMA' }, qr/FAILED: OEMA \(logs/ ],
    'LINK fails'         => [ { FAKE_DOSBOX_LINK => 'fail' }, qr/L2029.*\n.*FAILED, LINK/s ],
    'LINK warns'         => [ { FAKE_DOSBOX_LINK => 'warn' }, qr/L4051.*\n.*FAILED, LINK/s ],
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
  ok -e "$src/B.ASM", "prepare-tree's output untouched";
};

done_testing;
