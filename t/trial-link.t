use 5.042;
use warnings;
use Test::More;
use FindBin;

require "$FindBin::Bin/../scripts/trial-link";

my $expected = <<'END';
Error! E2028: SETC is an undefined reference
Error! E2028: UPC is an undefined reference
file ADVGRP.OBJ(ADVGRP.OBJ): undefined symbol SETC
Warning! W1014: stack segment not found
END

is_deeply [ parse_link(1 << 8, $expected) ], [qw( SETC UPC )],
  'undefined references, a detail line and W1014';
is_deeply [ parse_link(0, "Warning! W1014: stack segment not found\n") ], [],
  'clean link';

my %bad = (
  'another error'           => [ 1 << 8, $expected . "Error! E2021: size of group DGROUP exceeds 64k by 12 bytes\n", qr/unexpected linker output:\n  Error! E2021/ ],
  'another warning'         => [ 1 << 8, $expected . "Warning! W1027: file X.OBJ: redefinition of FOO ignored\n", qr/unexpected linker output/ ],
  'detail without E2028'    => [ 1 << 8, $expected . "file A.OBJ(A.OBJ): undefined symbol ZAP\n", qr/without an E2028 error: ZAP/ ],
  'status 0 with errors'    => [ 0,      $expected, qr/status 0, expected 1/ ],
  'status 1 without errors' => [ 1 << 8, '',        qr/status 1, expected 0/ ],
  'status 2'                => [ 2 << 8, $expected, qr/status 2, expected 1/ ],
  'signal'                  => [ 9,      $expected, qr/signal 9/ ],
);
for my $name (sort keys %bad) {
  my ($status, $output, $re) = $bad{$name}->@*;
  eval { parse_link($status, $output) };
  like $@, $re, "fails on $name";
}

done_testing;
