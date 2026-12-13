use 5.042;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/../scripts/lib";
use Harness qw( run_bat results );

# scripts/lib/Harness.pm: RUN.BAT, and reading its markers back from COM1.

subtest 'RUN.BAT' => sub {
  my $bat = run_bat(qw( SMOKE FILEIO ));
  unlike $bat, qr/(?<!\r)\n/, 'CR LF lines';
  my @l = split /\r\n/, $bat;
  is_deeply [ @l[0 .. 2] ], [ '@ECHO OFF', 'C:', 'CD \\' ], 'from C:\\';
  is_deeply [ @l[3 .. 9] ], [
    'ECHO GWB-START SMOKE>AUX',
    'IF EXIST RESULT.TXT DEL RESULT.TXT',
    'GWBASIC SMOKE.BAS',
    'IF EXIST RESULT.TXT ECHO GWB-RESULT SMOKE>AUX',
    'IF EXIST RESULT.TXT TYPE RESULT.TXT>AUX',
    'IF EXIST RESULT.TXT ECHO GWB-END SMOKE>AUX',
    'IF NOT EXIST RESULT.TXT ECHO GWB-NO-RESULT SMOKE>AUX',
  ], 'a test: markers, its result, all to AUX';
  is $l[10], 'ECHO GWB-START FILEIO>AUX', 'then the next';
  is $l[-1], 'ECHO GWB-DONE>AUX', 'then done';
  ok !eval { run_bat('smoke'); 1 }, 'a name DOS would not keep';
  like $@, qr/'smoke' is not a DOS name/, 'says so';
};

subtest 'results' => sub {
  my $log = join '', map { "$_\r\n" } 'GWB-START A', 'GWB-RESULT A', ' 4 ', 'GWB-END A',
    'GWB-START B', 'GWB-NO-RESULT B', 'GWB-START C', 'GWB-RESULT C';
  $log .= "no newline at the endGWB-END C\r\nGWB-START D\r\n";
  my $r = results($log, qw( A B C D E ));
  is_deeply $r->{tests}, { A => { text => " 4 \n" }, B => { missing => 1 },
    C => { text => 'no newline at the end' } }, 'texts, CR LF made LF; a missing file';
  is $r->{running}, 'D', 'D started and has not reported';
  ok !$r->{done}, 'not done';

  $r = results($log . "GWB-END D\r\n", qw( D ));
  is $r->{running}, 'D', 'an END without its RESULT is not a report';

  $r = results("GWB-START A\r\nGWB-NO-RESULT A\r\nGWB-DONE\r\n", 'A');
  ok $r->{done}, 'done';
  is $r->{running}, undef, 'nothing running';

  $r = results("GWB-START AB\r\nGWB-RESULT AB\r\nx\r\nGWB-END AB\r\n", 'A');
  is_deeply $r->{tests}, {}, 'A is not AB';
};

done_testing;
