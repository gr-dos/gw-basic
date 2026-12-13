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
