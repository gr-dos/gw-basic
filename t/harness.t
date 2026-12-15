use 5.042;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/../scripts/lib";
use Harness qw( dos_program run_bat results run_id watch );

# scripts/lib/Harness.pm: RUN.BAT, reading its markers back from COM1,
# and watching a run, against a stand-in VM and clock.

my $ID = 'GWB-0123ABCD';
sub log_of (@lines) { join '', map { "$_\r\n" } @lines }

subtest 'run id' => sub {
  like run_id(), qr/\AGWB-[0-9A-F]{8}\z/, 'GWB- and 8 hex digits';
  isnt run_id(), run_id(), 'a new one each run';
};

subtest 'a program as DOS holds it' => sub {
  is dos_program("10 PRINT 1\n20 END\n"), "10 PRINT 1\r\n20 END\r\n", 'text: LF made CR LF';
  is dos_program("10 PRINT 1\r\n20 END\r\n"), "10 PRINT 1\r\n20 END\r\n", 'text: CR LF kept';
  is dos_program("10 PRINT 1"), "10 PRINT 1", 'text: no line end added';
  # Tokenised and protected programs, whose bytes include 0Ah and 0Dh.
  my $tok = "\xFF\x0A\x0D\x0A\x00\x91\x20\x0F\x0A\x00\x00\x00";
  is dos_program($tok), $tok, 'tokenised (FF): byte for byte';
  my $pro = "\xFE\x0D\x0A\x0A\x5E\x0A\x0D\x00";
  is dos_program($pro), $pro, 'protected (FE): byte for byte';
  is dos_program(''), '', 'empty';
};

subtest 'RUN.BAT' => sub {
  my $bat = run_bat($ID, 'C:\\GWBASIC', qw( SMOKE FILEIO ));
  unlike $bat, qr/(?<!\r)\n/, 'CR LF lines';
  my @l = split /\r\n/, $bat;
  is_deeply [ @l[0 .. 1] ], [ '@ECHO OFF', 'C:' ], 'on C:';
  is_deeply [ @l[2 .. 17] ], [
    "ECHO $ID START SMOKE>AUX",
    'CD \\T\\SMOKE',
    'IF EXIST RESULT.TXT DEL RESULT.TXT',
    'IF EXIST RESULT.TXT GOTO S1',
    'C:\\GWBASIC SMOKE.BAS',
    'IF NOT EXIST RESULT.TXT GOTO M1',
    "ECHO $ID RESULT SMOKE>AUX",
    'TYPE RESULT.TXT>AUX',
    "ECHO $ID END SMOKE>AUX",
    'GOTO E1',
    ':M1',
    "ECHO $ID NO-RESULT SMOKE>AUX",
    'GOTO E1',
    ':S1',
    "ECHO $ID STALE SMOKE>AUX",
    ':E1',
  ], 'a test: in its own directory, markers and its result to AUX; a stale result stops it';
  is $l[18], "ECHO $ID START FILEIO>AUX", 'then the next';
  ok((grep { $_ eq ':E2' } @l), 'with its own labels');
  is_deeply [ @l[-2, -1] ], [ 'CD \\', "ECHO $ID DONE>AUX" ], 'then done';
  ok !eval { run_bat($ID, 'C:\\GWBASIC', 'smoke'); 1 }, 'a name DOS would not keep';
  like $@, qr/'smoke' is not a DOS name/, 'says so';
  ok !eval { run_bat('GWB', 'C:\\GWBASIC', 'SMOKE'); 1 }, 'not a run id';
  my @p = split /\r\n/, run_bat($ID, 'C:\\LANG\\GWBASIC\\GWBASIC', 'SMOKE');
  is $p[6], 'C:\\LANG\\GWBASIC\\GWBASIC SMOKE.BAS', 'GW-BASIC run by the full name given';
  for my $bad ('GWBASIC', 'C:\\LANG\\GW BASIC', 'C:\\lang\\GWBASIC', 'C:\\', 'C:\\GWBASIC.EXE\\X\\') {
    ok !eval { run_bat($ID, $bad, 'SMOKE'); 1 }, "not a full DOS name: $bad";
    like $@, qr/is not a program's full DOS name/, 'says so';
  }
};

subtest 'results' => sub {
  my $log = log_of("$ID START A", "$ID RESULT A", ' 4 ', "$ID END A", "$ID START B", "$ID NO-RESULT B",
    "$ID START C", "$ID RESULT C") . "no newline at the end$ID END C\r\n"
    . log_of("$ID START D", "$ID STALE D", "$ID START E");
  my $r = results($log, $ID, qw( A B C D E F ));
  is_deeply $r->{tests}, { A => { text => " 4 \n" }, B => { missing => 1 },
    C => { text => 'no newline at the end' }, D => { stale => 1 } },
    'texts, CR LF made LF; a missing file; a stale one';
  is $r->{running}, 'E', 'E started and has not reported';
  is $r->{error}, undef, 'not malformed';
  ok !$r->{done}, 'not done';

  $r = results(log_of("$ID START A", "$ID NO-RESULT A", "$ID DONE"), $ID, 'A');
  ok $r->{done}, 'done';
  is $r->{running}, undef, 'nothing running';

  for my $cut (1, 5, 13, 20, 40) {
    my $full = log_of("$ID START A", "$ID NO-RESULT A", "$ID DONE");
    $r = results(substr($full, 0, length($full) - $cut), $ID, 'A');
    ok !$r->{done} && !$r->{error}, "cut $cut bytes short: still coming";
  }
  $r = results(log_of("$ID START A", "$ID RESULT A", 'half') . "$ID EN", $ID, 'A');
  is_deeply [ $r->{running}, $r->{error}, $r->{tests} ], [ 'A', undef, {} ], 'partway through END';
};

subtest 'results: markers in a result' => sub {
  my $log = log_of("$ID START A", "$ID RESULT A", 'GWB-END A', 'GWB-DONE', "GWB-FFFFFFFF END A",
    "$ID ENDING A", "$ID END B", "$ID END A", "$ID START B", "$ID NO-RESULT B", "$ID DONE");
  my $r = results($log, $ID, qw( A B ));
  is $r->{tests}{A}{text}, join('', map { "$_\n" } 'GWB-END A', 'GWB-DONE', 'GWB-FFFFFFFF END A',
    "$ID ENDING A", "$ID END B"), 'only its own END ends it';
  ok $r->{done}, 'and only the run\'s DONE ends the run';
};

subtest 'results: malformed' => sub {
  my %bad = (
    'no START' => [ [ "$ID RESULT A", 'x', "$ID END A", "$ID DONE" ], qr/byte 0: expected \Q$ID\E START A/ ],
    'out of order' => [ [ "$ID START B" ], qr/expected \Q$ID\E START A, got '\Q$ID\E START B/ ],
    'a duplicate' => [ [ "$ID START A", "$ID NO-RESULT A", "$ID START A" ], qr/expected \Q$ID\E START B/ ],
    'START twice' => [ [ "$ID START A", "$ID START A" ], qr/expected \Q$ID\E RESULT, NO-RESULT or STALE A/ ],
    'END without RESULT' => [ [ "$ID START A", "$ID END A" ], qr/RESULT, NO-RESULT or STALE A/ ],
    'DONE too soon' => [ [ "$ID START A", "$ID NO-RESULT A", "$ID DONE" ], qr/expected \Q$ID\E START B/ ],
    'junk before' => [ [ 'hello', "$ID START A" ], qr/byte 0/ ],
    'junk after DONE' => [ [ "$ID START A", "$ID NO-RESULT A", "$ID START B", "$ID NO-RESULT B", "$ID DONE", 'x' ],
      qr/expected nothing after DONE/ ],
    'another run' => [ [ 'GWB-FFFFFFFF START A' ], qr/byte 0/ ],
    'a name that only starts the same' => [ [ "$ID START AB" ], qr/byte 0/ ],
  );
  for my $what (sort keys %bad) {
    my ($lines, $re) = $bad{$what}->@*;
    my $r = results(log_of(@$lines), $ID, qw( A B ));
    like $r->{error}, $re, $what;
    ok !$r->{done}, "$what: not done";
  }
};

# A stand-in VM: a screen, the keys typed, and hooks on each.
package FakeVM {
  sub new ($class, %a) { bless { screen => '', cursor => [ 0, 0 ], exited => 0, keys => [], %a }, $class }
  sub screen ($self) { $self->{on_screen} && $self->{on_screen}->($self); die "gone\n" if $self->{dead}; $self->{screen} }
  sub cursor ($self) { $self->{on_cursor} && $self->{on_cursor}->($self); $self->{cursor}->@* }
  sub press ($self, @k) { push $self->{keys}->@*, join '+', @k; $self->{on_press} && $self->{on_press}->($self) }
  sub type ($self, $t) { push $self->{keys}->@*, $t; $self->{on_type} && $self->{on_type}->($self) }
  sub exited ($self) { $self->{exited} }
}

# Watch tests A and B with a fake clock; $log is COM1 so far. Returns the
# result and the saved screens.
my $log;
sub run_watch ($vm, %a) {
  my ($t, %saved) = (0);
  my $w = watch(vm => $vm, read => sub { $log }, id => $ID, names => [qw( A B )], test_secs => 20,
    limit => 100, save => sub ($f, $text) { $saved{$f} = $text }, now => sub { $t },
    nap => sub ($s) { $t += $s; $a{tick} && $a{tick}->($t) });
  return ($w, \%saved);
}
# The prompt a break leaves, the cursor under it.
my $BREAK = "LOOPING\n\nBreak in 20\nOk\n\n1LIST   2RUN";
my @UNDER = (4, 0);
sub at_break ($vm) { $vm->{screen} = $BREAK; $vm->{cursor} = [@UNDER] }
my $REST = log_of("$ID NO-RESULT A", "$ID START B", "$ID RESULT B", 'x', "$ID END B", "$ID DONE");

subtest 'watch: all report' => sub {
  $log = log_of("$ID START A", "$ID NO-RESULT A", "$ID START B", "$ID NO-RESULT B", "$ID DONE");
  my $vm = FakeVM->new;
  my ($w, $saved) = run_watch($vm);
  ok $w->{results}{done}, 'done';
  is $w->{stopped}, undef, 'not stopped';
  is_deeply [ $vm->{keys}, $w->{hung}, $saved ], [ [], {}, {} ], 'nothing typed, nothing hung';
};

subtest 'watch: a hung test is stopped, and the rest run' => sub {
  $log = log_of("$ID START A");
  my $vm = FakeVM->new(screen => 'LOOPING', on_press => \&at_break, on_type => sub ($vm) { $log .= $REST });
  my ($w, $saved) = run_watch($vm);
  is_deeply $vm->{keys}, [ 'ctrl+c', "SYSTEM\n" ], 'Ctrl-C, then SYSTEM at Ok';
  is_deeply $w->{hung}, { A => 1 }, 'A hung';
  is $saved->{'A-hung.txt'}, 'LOOPING', 'its screen saved first';
  ok $w->{results}{done}, 'B ran, and the run is done';
  is_deeply $w->{results}{tests}{B}, { text => "x\n" }, 'B reported';
  is $w->{stopped}, undef, 'not stopped';
};

subtest 'watch: a slow test that reports while its screen is saved' => sub {
  $log = log_of("$ID START A");
  my $vm = FakeVM->new(on_screen => sub ($vm) { $log .= $REST });
  my ($w) = run_watch($vm);
  is_deeply $vm->{keys}, [], 'nothing typed';
  is_deeply $w->{hung}, {}, 'not hung';
  ok $w->{results}{done}, 'done';
};

subtest 'watch: the test ends just as Ctrl-C is sent' => sub {
  $log = log_of("$ID START A");
  my $vm = FakeVM->new(screen => 'LOOPING', on_press => sub ($vm) { $log .= log_of("$ID NO-RESULT A", "$ID START B") });
  my ($w) = run_watch($vm);
  is_deeply $vm->{keys}, [ 'ctrl+c' ], 'no SYSTEM: Ctrl-C may have gone to B, or DOS';
  like $w->{stopped}, qr/^A did not end within 20 s, and stopping it failed: COM1 moved on after Ctrl-C/,
    'stopped, saying why';
  is_deeply $w->{hung}, { A => 1 }, 'A hung';
  is $w->{results}{running}, 'B', 'results as they stand';
};

subtest 'watch: no Ok after Ctrl-C' => sub {
  $log = log_of("$ID START A");
  my $vm = FakeVM->new(screen => 'Terminate batch job (Y/N)?');
  my ($w) = run_watch($vm);
  is_deeply $vm->{keys}, [ 'ctrl+c' ], 'no SYSTEM';
  like $w->{stopped}, qr/no new Break and Ok from BASIC within 10 s of Ctrl-C/, 'stopped';
};

subtest 'watch: an old Break and Ok, already there before Ctrl-C' => sub {
  $log = log_of("$ID START A");
  my $vm = FakeVM->new;
  at_break($vm);
  my ($w) = run_watch($vm);
  is_deeply $vm->{keys}, [ 'ctrl+c' ], 'no SYSTEM: Ctrl-C changed nothing';
  like $w->{stopped}, qr/no new Break and Ok/, 'stopped';
};

subtest 'watch: a Break and Ok the program printed, the cursor elsewhere' => sub {
  $log = log_of("$ID START A");
  my $vm = FakeVM->new(screen => 'LOOPING',
    on_press => sub ($vm) { $vm->{screen} = "Break in 20\nOk\nLOOPING"; $vm->{cursor} = [ 3, 0 ] });
  my ($w) = run_watch($vm);
  is_deeply $vm->{keys}, [ 'ctrl+c' ], 'no SYSTEM';
  like $w->{stopped}, qr/no new Break and Ok/, 'stopped';
};

subtest 'watch: COM1 moves on just as the prompt comes' => sub {
  $log = log_of("$ID START A");
  my $vm = FakeVM->new(screen => 'LOOPING', on_press => \&at_break, on_cursor => sub ($vm) {
    $log .= log_of("$ID NO-RESULT A") if $vm->{keys}->@* });
  my ($w) = run_watch($vm);
  is_deeply $vm->{keys}, [ 'ctrl+c' ], 'no SYSTEM';
  like $w->{stopped}, qr/COM1 moved on after Ctrl-C/, 'stopped';
};

subtest 'watch: QEMU exits' => sub {
  $log = log_of("$ID START A");
  my $vm = FakeVM->new;
  my ($w) = run_watch($vm, tick => sub ($t) { $vm->{exited} = 1 if $t > 3 });
  is $w->{stopped}, 'QEMU exited before DONE', 'stopped';
  is_deeply $vm->{keys}, [], 'nothing typed';
};

subtest 'watch: QEMU dies while a test is stopped' => sub {
  $log = log_of("$ID START A");
  my $vm = FakeVM->new(screen => 'LOOPING', on_press => sub ($vm) { $vm->{dead} = 1 });
  my ($w) = run_watch($vm);
  like $w->{stopped}, qr/stopping it failed: screen: gone/, 'stopped';
};

subtest 'watch: a malformed log' => sub {
  $log = log_of("$ID START B");
  my ($w) = run_watch(FakeVM->new);
  like $w->{stopped}, qr/expected \Q$ID\E START A/, 'stopped at once';
};

subtest 'watch: the whole run\'s limit' => sub {
  $log = '';
  my ($w) = run_watch(FakeVM->new);
  is $w->{stopped}, 'no DONE on COM1 within 100 s', 'stopped';
};

done_testing;
