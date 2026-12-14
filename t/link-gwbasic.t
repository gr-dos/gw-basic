use 5.042;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/lib";
use Fake qw( checkout write_file read_file run fake );

# scripts/link-gwbasic in a fake checkout, with t/fake/wlink as the linker:
# its "executable" is the listed objects concatenated, and its map a copy
# of the directives. GR-DOS's mslink-layout and msexe are t/fake's too:
# the executable written is "LINK(" wlink's ")", with the layout beside it.
my $co = checkout('link-gwbasic', 'lib/link-order.sh');
fake('wlink', "$co/watcom/binl64/wlink");
fake($_, "$co/gr-dos/scripts/$_") for qw( mslink-layout msexe );
my %env = (WATCOM => "$co/watcom", GRDOS => "$co/gr-dos");

# A space and a wildcard in a path: each object is still one argument.
my $ms  = "$co/build/ms dir*";
my $oem = "$co/build/oem";
write_file("$ms/$_.OBJ", "<$_>") for qw( BIBOOT GWDATA GWMAIN ITSA86 ADVGRP );
write_file("$oem/$_.OBJ", "<$_>") for qw( OEMSCN OEMDEV );
my $exe = "$co/build/out/GWBASIC.EXE";

sub link_exe (%more) {
  unlink $exe, "$co/build/out/GWBASIC.MAP";
  run({ %env, %more }, "$co/scripts/link-gwbasic", $exe, $ms, $oem);
}

subtest 'links in start-up order' => sub {
  my ($status, $out) = link_exe();
  is $status, 0, 'pass' or diag $out;
  is read_file($exe), 'LINK(<GWDATA><ADVGRP><GWMAIN><OEMDEV><OEMSCN><ITSA86><BIBOOT>)',
    'GWDATA, the rest by name, ours by name, ITSA86, BIBOOT; rewritten by msexe';
  like read_file("$co/build/out/GWBASIC.MAP"), qr/^option .*packcode=0, packdata=0/m,
    'map written; segments not packed';
  like $out, qr/GWBASIC\.EXE: 62 bytes/, 'reports the size';
  ok !-e "$exe.layout", 'only the executable and its map';
};

subtest 'the layout is of the objects linked, in order' => sub {
  write_file("$co/gr-dos/scripts/msexe",
    read_file("$co/gr-dos/scripts/msexe") =~ s{"\$out\.layout"}{"$co/layout"}r, 0755);
  my ($status, $out) = link_exe();
  is $status, 0, 'pass' or diag $out;
  is read_file("$co/layout"),
    join('', map { "segment $_\n" } "$ms/GWDATA.OBJ", "$ms/ADVGRP.OBJ", "$ms/GWMAIN.OBJ",
      "$oem/OEMDEV.OBJ", "$oem/OEMSCN.OBJ", "$ms/ITSA86.OBJ", "$ms/BIBOOT.OBJ"),
    'mslink-layout --segments of each object';
};

subtest 'mslink-layout or msexe fails' => sub {
  for([ FAKE_MSLINK_LAYOUT_FAIL => qr/not an object.*\n.*mslink-layout failed/s ],
      [ FAKE_MSEXE_FAIL => qr/no stack segment.*\n.*msexe failed/s ]) {
    my($var, $why) = @$_;
    my ($status, $out) = link_exe($var => 1);
    isnt $status, 0, "$var: fails";
    like $out, $why, 'shows why';
    ok !-e $exe, 'no executable';
  }
};

subtest 'needs GRDOS' => sub {
  my ($status, $out) = link_exe(GRDOS => undef);
  isnt $status, 0, 'fails';
  like $out, qr/GRDOS.*tools\.env/, 'says so';
};

subtest 'the missing-stack warning is expected' => sub {
  my ($status, $out) = link_exe(FAKE_WLINK_SAY => 'Warning! W1014: stack segment not found');
  is $status, 0, 'pass' or diag $out;
  unlike $out, qr/W1014/, 'and not shown';
};

subtest 'any other message fails' => sub {
  my ($status, $out) = link_exe(FAKE_WLINK_SAY => 'Warning! W1027: file X.OBJ: redefinition of Y ignored');
  isnt $status, 0, 'fail';
  like $out, qr/W1027.*\n.*unexpected linker messages/s, 'shows it';
  ok !-e $exe, 'no executable';
};

subtest 'a failed link' => sub {
  my ($status, $out) = link_exe(FAKE_WLINK_FAIL => 1);
  isnt $status, 0, 'fails';
  like $out, qr/E2028.*\n.*link failed/s, 'shows why';
  ok !-e $exe, 'no executable';
};

subtest 'required modules' => sub {
  for my $m (qw( GWDATA ITSA86 BIBOOT )) {
    rename "$ms/$m.OBJ", "$ms/$m.X" or die;
    my ($status, $out) = link_exe();
    isnt $status, 0, "without $m: fails";
    like $out, qr/no $m module/, 'says which';
    rename "$ms/$m.X", "$ms/$m.OBJ" or die;
  }
  my $empty = "$co/build/empty";
  mkdir $empty;
  my ($status, $out) = run(\%env, "$co/scripts/link-gwbasic", $exe, $ms, $empty);
  isnt $status, 0, 'no OEM objects: fails';
  like $out, qr/no OEM modules/, 'says so';
};

subtest 'a path with a quote' => sub {
  my $q = "$co/build/o'q";
  write_file("$q/$_.OBJ", "<$_>") for qw( OEMSCN );
  my ($status, $out) = run(\%env, "$co/scripts/link-gwbasic", $exe, $ms, $q);
  isnt $status, 0, 'fails, as wlink could not read it';
  like $out, qr/a path with ' in it/, 'says so';
};

done_testing;
