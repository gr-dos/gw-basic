package Harness;

use 5.042;
use warnings;
use Exporter qw( import );

our @EXPORT_OK = qw( run_bat results $DONE );

# ABSTRACT: The DOS side of the test harness: RUN.BAT and what it sends to COM1

=head1 SYNOPSIS

 my $bat = run_bat(qw( SMOKE FILEIO ));      # RUN.BAT, CRLF lines
 my $r = results($serial, qw( SMOKE FILEIO ));
 # $r->{done}, $r->{running} (a name or undef),
 # $r->{tests}{SMOKE} = { text => " 4 \n" } or { missing => 1 } or undef

=head1 DESCRIPTION

C<run_bat> writes the batch file the harness runs from C:\ (docs/DESIGN.md,
"Harness"). For each test NAME it sends C<GWB-START NAME>, deletes
F<RESULT.TXT>, runs C<GWBASIC NAME.BAS>, which must write F<RESULT.TXT>
and end with C<SYSTEM>, and then sends

 GWB-RESULT NAME
 ...RESULT.TXT, as TYPE shows it...
 GWB-END NAME

or C<GWB-NO-RESULT NAME> in place of the file if there is none. A marker
after a test shows that C<SYSTEM> returned to the batch file. After the
last test it sends C<GWB-DONE>. Everything goes to COM1 through DOS's
C<AUX> device, never through GW-BASIC.

C<results> reads that back from the COM1 log: whether C<GWB-DONE> came
(C<done>); the test that has started and not reported (C<running>); and
for each test that reported, its text with CR LF made LF (C<text>), or
C<missing> if it wrote no file. A test that never reported is left out.

=cut

our $DONE = 'GWB-DONE';

sub run_bat (@names) {
  my @lines = ('@ECHO OFF', 'C:', 'CD \\');
  for my $n (@names) {
    $n =~ /^[A-Z0-9_]{1,8}\z/ or die "run_bat: '$n' is not a DOS name\n";
    push @lines,
      "ECHO GWB-START $n>AUX",
      'IF EXIST RESULT.TXT DEL RESULT.TXT',
      "GWBASIC $n.BAS",
      "IF EXIST RESULT.TXT ECHO GWB-RESULT $n>AUX",
      'IF EXIST RESULT.TXT TYPE RESULT.TXT>AUX',
      "IF EXIST RESULT.TXT ECHO GWB-END $n>AUX",
      "IF NOT EXIST RESULT.TXT ECHO GWB-NO-RESULT $n>AUX";
  }
  push @lines, "ECHO $DONE>AUX";
  return join '', map { "$_\r\n" } @lines;
}

sub results ($serial, @names) {
  my %r = (done => $serial =~ /^\Q$DONE\E\r\n/m ? 1 : 0, running => undef, tests => {});
  for my $n (@names) {
    if($serial =~ /^GWB-RESULT \Q$n\E\r\n(.*?)GWB-END \Q$n\E\r\n/ms) {
      $r{tests}{$n} = { text => $1 =~ s/\r\n/\n/gr };
    }
    elsif($serial =~ /^GWB-NO-RESULT \Q$n\E\r\n/m) {
      $r{tests}{$n} = { missing => 1 };
    }
    elsif($serial =~ /^GWB-START \Q$n\E\r\n/m) {
      $r{running} = $n;
    }
  }
  return \%r;
}

1;
