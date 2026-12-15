package Harness;

use 5.042;
use warnings;
use Exporter qw( import );
use Time::HiRes ();

our @EXPORT_OK = qw( dos_program run_bat results run_id watch );

# ABSTRACT: The DOS side of the test harness: RUN.BAT, what it sends to COM1, and watching it

=head1 SYNOPSIS

 my $id = run_id();                           # e.g. 'GWB-3F9A01C7'
 my $bat = run_bat($id, 'C:\GWBASIC', qw( SMOKE FILEIO ));  # RUN.BAT, CRLF lines
 my $r = results($serial, $id, qw( SMOKE FILEIO ));
 # $r->{done}, $r->{running} (a name or undef), $r->{error} (or undef),
 # $r->{tests}{SMOKE} = { text => " 4 \n" } or { missing => 1 }
 #   or { stale => 1 } or undef

 my $w = watch(vm => $vm, read => sub { slurp($serial) }, id => $id,
   names => [ @names ], test_secs => 20, limit => 140,
   save => sub ($file, $text) { ... });
 # $w->{results}, $w->{hung} = { NAME => 1 }, $w->{stopped} (a reason or undef)

=head1 DESCRIPTION

C<run_bat> writes the batch file the harness runs from C:\ (docs/DESIGN.md,
"Harness"). Each test NAME has its own directory, C<C:\T\NAME>, holding
F<NAME.BAS> and any fixtures, so no test sees another's files. For each
test, in order, it sends C<ID START NAME>, goes to the test's directory and
deletes F<RESULT.TXT>. If the file is still there (read-only, say), it
sends C<ID STALE NAME> and does not run the test. Otherwise it runs
GW-BASIC by the full name it is given, C<C:\GWBASIC NAME.BAS> say, which
must write F<RESULT.TXT> and end with
C<SYSTEM>, and then sends

 ID RESULT NAME
 ...RESULT.TXT, as TYPE shows it...
 ID END NAME

or C<ID NO-RESULT NAME> if there is no file. A marker after a test shows
that C<SYSTEM> returned to the batch file. After the last test it sends
C<ID DONE>. Everything goes to COM1 through DOS's C<AUX> device, never
through GW-BASIC.

ID is the run's own marker, C<GWB-> and eight random hex digits
(C<run_id>), so that a result cannot end its own report, or the run, by
holding a line that looks like a marker: a test cannot know the ID, which
is only in F<C:\RUN.BAT>. A result may end without a line end: C<ID END>
need not start a line.

The transport is text: TYPE stops at the first Ctrl-Z, which GW-BASIC
writes after a file's text, and pads to nothing. A result is compared as
text with CR LF made LF, and so cannot hold a Ctrl-Z, nor show a file's
exact length or bytes. A test that needs those can print them, in hex say.

C<results> reads that back from the COM1 log, in order: each test must
report C<START>, then C<RESULT>, its text and C<END>, or C<NO-RESULT>, or
C<STALE>; then the next test; then C<DONE>, and nothing after it. A log
that has stopped partway through one of those is still coming (C<running>
names the test that started and has not reported); anything else is
malformed (C<error> says where), and nothing after it is read. It returns
whether C<DONE> came (C<done>), and each reported test's text with CR LF
made LF (C<text>), or C<missing> if it wrote no file, or C<stale> if an old
one could not be removed. A test that never reported is left out.

C<watch> polls the log until C<DONE> comes. A test that has not reported
C<test_secs> after its C<START> has hung: its screen is saved as
F<NAME-hung.txt> and it is stopped, so that the rest can run. Keys are
typed only while the test is still running: Ctrl-C, then, once BASIC
waits at the prompt a break leaves, C<SYSTEM>. That prompt must be new:
the screen or cursor (C<DosVM>'s C<cursor>) must have changed since
before Ctrl-C, and the cursor must be at the start of the line under
C<Break in N> and C<Ok>, so that an old prompt, or one the program
printed, does not count. If the test reports meanwhile, nothing is typed
and it is not hung. If the log moves on after Ctrl-C, up to the moment
before C<SYSTEM>, or the prompt does not come within 10 seconds, the keys
may have gone elsewhere, and the run stops there. It stops too if the log
is malformed, QEMU exits, or C<limit> seconds pass; C<stopped> says why.

=cut

my $MARK = qr/GWB-[0-9A-F]{8}/;

sub run_id () { sprintf 'GWB-%08X', int rand 2**32 }

# A BASIC program as DOS should hold it: one saved as text gets CR LF line
# ends; one saved tokenised (first byte FFh) or protected (FEh) is binary,
# and is kept byte for byte.
sub dos_program ($data) {
  return $data if $data =~ /\A[\xFE\xFF]/;
  return $data =~ s/\r?\n/\r\n/gr;
}

sub run_bat ($id, $gwbasic, @names) {
  $id =~ /\A$MARK\z/ or die "run_bat: '$id' is not a run id\n";
  $gwbasic =~ /\A[A-Z]:(?:\\[A-Z0-9_]{1,8})+\z/ or die "run_bat: '$gwbasic' is not a program's full DOS name\n";
  my @lines = ('@ECHO OFF', 'C:');
  my $i = 0;
  for my $n (@names) {
    $n =~ /^[A-Z0-9_]{1,8}\z/ or die "run_bat: '$n' is not a DOS name\n";
    $i++;
    push @lines,
      "ECHO $id START $n>AUX",
      "CD \\T\\$n",
      'IF EXIST RESULT.TXT DEL RESULT.TXT',
      "IF EXIST RESULT.TXT GOTO S$i",
      "$gwbasic $n.BAS",
      "IF NOT EXIST RESULT.TXT GOTO M$i",
      "ECHO $id RESULT $n>AUX",
      'TYPE RESULT.TXT>AUX',
      "ECHO $id END $n>AUX",
      "GOTO E$i",
      ":M$i",
      "ECHO $id NO-RESULT $n>AUX",
      "GOTO E$i",
      ":S$i",
      "ECHO $id STALE $n>AUX",
      ":E$i";
  }
  push @lines, 'CD \\', "ECHO $id DONE>AUX";
  return join '', map { "$_\r\n" } @lines;
}

sub results ($serial, $id, @names) {
  my %r = (done => 0, running => undef, error => undef, tests => {});
  my $pos = 0;
  # Which of these lines is next: its index, or -1 if the log stops
  # partway through one, or undef if it is none of them.
  my $next = sub (@want) {
    my $partial;
    for my $i (0 .. $#want) {
      my $w = "$want[$i]\r\n";
      my $have = substr $serial, $pos, length $w;
      if($have eq $w) { $pos += length $w; return $i }
      $partial = 1 if length $have < length $w && substr($w, 0, length $have) eq $have;
    }
    return $partial ? -1 : undef;
  };
  my $bad = sub ($want) {
    my $got = substr($serial, $pos, 40) =~ s/\r\n/\\r\\n/gr;
    $r{error} = "COM1 log, byte $pos: expected $want, got '$got'";
    return \%r;
  };
  for my $n (@names) {
    my $i = $next->("$id START $n") // return $bad->("$id START $n");
    return \%r if $i < 0;
    $r{running} = $n;
    $i = $next->("$id RESULT $n", "$id NO-RESULT $n", "$id STALE $n")
      // return $bad->("$id RESULT, NO-RESULT or STALE $n");
    return \%r if $i < 0;
    if($i == 0) {
      my $end = index $serial, "$id END $n\r\n", $pos;
      return \%r if $end < 0;
      $r{tests}{$n} = { text => substr($serial, $pos, $end - $pos) =~ s/\r\n/\n/gr };
      $pos = $end + length "$id END $n\r\n";
    }
    else {
      $r{tests}{$n} = { $i == 1 ? 'missing' : 'stale' => 1 };
    }
    $r{running} = undef;
  }
  my $i = $next->("$id DONE") // return $bad->("$id DONE");
  return \%r if $i < 0;
  return $bad->('nothing after DONE') if $pos < length $serial;
  $r{done} = 1;
  return \%r;
}

sub watch (%a) {
  my ($vm, $read, $id, $names) = @a{qw( vm read id names )};
  my $now = $a{now} // \&Time::HiRes::time;
  my $nap = $a{nap} // \&Time::HiRes::sleep;
  my $test_secs = $a{test_secs} // 20;
  my $end = $now->() + $a{limit};
  my (%w, $current, $since) = (hung => {});
  while(1) {
    $nap->(0.5);
    my $r = $w{results} = results($read->(), $id, @$names);
    return \%w if $r->{done};
    return { %w, stopped => $r->{error} } if $r->{error};
    return { %w, stopped => 'QEMU exited before DONE' } if $vm->exited;
    return { %w, stopped => "no DONE on COM1 within $a{limit} s" } if $now->() > $end;
    my $running = $r->{running} // '';
    ($current, $since) = ($running, $now->()) if $running ne ($current // '');
    next unless $running && !$w{hung}{$running} && $now->() - $since > $test_secs;
    my $why = _stop_test(\%a, $running, $now, $nap);
    next if $why eq 'reported';
    $w{hung}{$running} = 1;
    next if $why eq 'stopped';
    $w{results} = results($read->(), $id, @$names);
    return { %w, stopped => "$running did not end within $test_secs s, and stopping it failed: $why" };
  }
}

# Stop a hung test: 'stopped', 'reported' (it ended after all, and no
# key was typed), or why it could not be done.
sub _stop_test ($a, $n, $now, $nap) {
  my ($vm, $read) = @$a{qw( vm read )};
  my $screen = eval { $vm->screen } // "(no screen: $@)";
  $a->{save}->("$n-hung.txt", $screen);
  my $log = $read->();
  return 'reported' if (results($log, $a->{id}, @{ $a->{names} })->{running} // '') ne $n;
  my $before = eval { join "\n", $vm->screen, $vm->cursor } // return "screen: $@";
  eval { $vm->press('ctrl', 'c'); 1 } or return "Ctrl-C: $@";
  my $until = $now->() + 10;
  while(1) {
    $nap->(0.25);
    return 'COM1 moved on after Ctrl-C' if $read->() ne $log;
    my ($screen, $row, $col) = eval { ($vm->screen, $vm->cursor) } or return "screen: $@";
    last if join("\n", $screen, $row, $col) ne $before && _at_break($screen, $row, $col);
    return 'no new Break and Ok from BASIC within 10 s of Ctrl-C' if $now->() > $until;
  }
  return 'COM1 moved on after Ctrl-C' if $read->() ne $log;
  eval { $vm->type("SYSTEM\n"); 1 } or return "SYSTEM: $@";
  return 'stopped';
}

# Whether BASIC waits at the prompt a break leaves: the cursor at the
# start of the line under "Break in N" and "Ok".
sub _at_break ($screen, $row, $col) {
  my @line = split /\n/, $screen, -1;
  return $col == 0 && $row >= 2 && ($line[ $row - 1 ] // '') eq 'Ok'
    && ($line[ $row - 2 ] // '') =~ /\ABreak in \d+\z/;
}

1;
