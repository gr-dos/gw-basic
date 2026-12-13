package DosVM;

use 5.042;
use warnings;
use IO::Select;
use IO::Socket::UNIX;
use JSON::PP;
use POSIX qw( WNOHANG );
use Snap;
use Time::HiRes qw( sleep time );

# ABSTRACT: Drive a DOS session in headless QEMU: type keys, read the screen

=head1 SYNOPSIS

 my $vm = DosVM->new(dir => $tmp, floppy_a => $grdos, floppy_b => $disk);
 $vm->wait_for(qr/^A:\\>/m, 30);
 $vm->type("B:\nGWBASIC\n");
 $vm->press('ctrl', 'c');
 say $vm->screen;

=head1 DESCRIPTION

Boots QEMU (C<qemu-system-i386>, PC machine, 640 KB, no display) from
FLOPPY_A, opened read-only so the image is never changed. Optionally,
FLOPPY_B is drive B:, HD a raw hard disk image, the first IDE disk, of
geometry HD_CHS (cylinders, heads, sectors; the BIOS reports it
untranslated), and COM1's output is written to the file SERIAL. It is driven over QMP,
QEMU's JSON control protocol, through a socket in DIR. QEMU's own
messages go to F<DIR/qemu.log>.

Every exchange with QEMU has a deadline, C<timeout> seconds (default 10):
the greeting, each command and its reply. If QEMU misses one, the call
dies, QEMU is killed and reaped, and every later call dies too. QEMU is
also killed when the object is destroyed, or when the program exits.

=over 4

=item C<screen>

The 80x25 text screen, read from video memory at B800:0000 with
C<pmemsave>: 25 lines, trailing blanks removed, control and non-ASCII
characters shown as blanks. It assumes a colour text mode (CGA); the
monochrome adapter's memory at B000:0000 is not read. In the CGA's
graphics modes, 4 to 6 by the BIOS's mode byte at 0040:0049, the text
GW-BASIC drew there, by C<Snap::screen_text> with the BIOS's 8x8 font
(at the vector of INT 43h, or F000:FA6E if that is 0).

=item C<cursor>

The cursor's row and column, from 0, on the active display page, as the
BIOS keeps them (its data area at 0040:0050 and 0040:0062).

=item C<peek(ADDRESS, SIZE)>

SIZE bytes of the guest's memory from physical ADDRESS.

=item C<wait_for(REGEX, SECONDS)>

Polls the screen until REGEX matches it and returns the screen, or dies
with the last screen after SECONDS.

=item C<type(TEXT)>

Sends TEXT as key presses. Lower-case letters and digits are typed
unshifted and capitals with Shift; "\n" is Enter.

=item C<press(KEY, ...)>

Presses the named keys together and releases them, as QEMU names them
(qcodes): C<press('ctrl', 'c')>, C<press('backspace')>.

=item C<exited>

True once QEMU has exited, by itself or by C<stop>.

=back

Each C<send-key> gives QEMU an explicit hold time, C<key_hold> seconds
(default 0.02). QEMU waits that long after each press and each release:
a key alone takes three hold times, Shift and a key five. The next keys
are sent only C<key_gap> seconds (default 0.02) after that, so they never
overlap the last ones' release, and what has been sent has been typed.

=cut

my %live;
END { local $?; kill 'KILL', $_ for keys %live; waitpid $_, 0 for keys %live }   # keep the exit status

sub new ($class, %args) {
  my $dir = $args{dir} // die "dir required\n";
  die "hd needs hd_chs, [cylinders, heads, sectors]\n" if $args{hd} && @{ $args{hd_chs} // [] } != 3;
  my $sock = "$dir/qmp.sock";
  unlink $sock;
  my @cmd = ('qemu-system-i386', '-M', 'pc', '-m', '1', '-display', 'none',
    '-drive', "if=floppy,index=0,format=raw,readonly=on,file=$args{floppy_a}",
    ($args{floppy_b} ? ('-drive', "if=floppy,index=1,format=raw,file=$args{floppy_b}") : ()),
    ($args{hd} ? ('-drive', "if=none,id=hd0,format=raw,file=$args{hd}", '-device',
      'ide-hd,drive=hd0,bus=ide.0,' . join(',', map { "$_->[0]=$_->[1]" } [ cyls => $args{hd_chs}[0] ],
        [ heads => $args{hd_chs}[1] ], [ secs => $args{hd_chs}[2] ]) . ',bios-chs-trans=none') : ()),
    ($args{serial} ? ('-serial', "file:$args{serial}") : ()),
    '-boot', 'a', '-qmp', "unix:$sock,server=on,wait=off");
  open my $log, '>', "$dir/qemu.log" or die "$dir/qemu.log: $!";
  my $pid = fork // die "fork: $!";
  if(!$pid) {
    open STDOUT, '>&', $log or die;
    open STDERR, '>&', $log or die;
    exec @cmd or die "qemu-system-i386: $!\n";
  }
  $live{$pid} = 1;
  my $self = bless { dir => $dir, pid => $pid, json => JSON::PP->new, buf => '',
    timeout => $args{timeout} // 10, key_hold => $args{key_hold} // 0.02,
    key_gap => $args{key_gap} // 0.02 }, $class;

  my $end = time + $self->{timeout};
  until(-S $sock) {
    $self->_fail('qemu did not start') if time > $end || $self->exited;    # exited: reaped, never killed
    sleep 0.05;
  }
  $self->{qmp} = IO::Socket::UNIX->new(Peer => $sock) or $self->_fail("$sock: $!");
  $self->{qmp}->blocking(0);
  $self->_reply('the greeting');
  $self->qmp('qmp_capabilities');
  return $self;
}

# Stop QEMU, say why, and refuse any further use.
sub _fail ($self, $why) {
  $self->{failed} = $why;
  $self->stop;
  die "$why (see $self->{dir}/qemu.log)\n";
}

sub _reply ($self, $what) {
  my $end = time + $self->{timeout};
  my $sel = IO::Select->new($self->{qmp});
  while(1) {
    while($self->{buf} =~ s/\A([^\n]*)\n//) {
      my $msg = eval { $self->{json}->decode($1) } // $self->_fail("qmp: bad reply to $what");
      return $msg if exists $msg->{return} || exists $msg->{error} || exists $msg->{QMP};
    }
    my $left = $end - time;
    $self->_fail("qemu did not answer $what within $self->{timeout} s")
      if $left <= 0 || !$sel->can_read($left);
    my $n = sysread $self->{qmp}, $self->{buf}, 65536, length $self->{buf};
    next if !defined $n && $!{EAGAIN};
    $self->_fail("qemu closed qmp during $what") unless $n;
  }
}

sub qmp ($self, $cmd, %args) {
  die "qemu has been stopped: $self->{failed}\n" if $self->{failed};
  my $out = $self->{json}->encode({ execute => $cmd, (%args ? (arguments => \%args) : ()) }) . "\n";
  my $end = time + $self->{timeout};
  my $sel = IO::Select->new($self->{qmp});
  local $SIG{PIPE} = 'IGNORE';    # a closed socket: syswrite fails, EPIPE
  while(length $out) {
    my $left = $end - time;
    $self->_fail("qemu did not take qmp $cmd within $self->{timeout} s")
      if $left <= 0 || !$sel->can_write($left);
    my $n = syswrite $self->{qmp}, $out;
    next if !defined $n && $!{EAGAIN};
    $self->_fail("qmp $cmd: $!") unless defined $n;
    substr($out, 0, $n) = '';
  }
  my $r = $self->_reply("qmp $cmd");
  die "qmp $cmd: $r->{error}{desc}\n" if $r->{error};
  return $r->{return};
}

sub peek ($self, $addr, $size) {
  my $file = "$self->{dir}/peek.bin";
  unlink $file;
  $self->qmp('pmemsave', val => $addr, size => $size, filename => $file);
  open my $fh, '<:raw', $file or die "$file: $!\n";
  local $/;
  my $mem = <$fh> // '';
  die "$file: short read\n" unless length $mem == $size;
  return $mem;
}

sub screen ($self) {
  my $mode = ord $self->peek(0x449, 1);
  if($mode >= 4 && $mode <= 6) {
    my ($off, $seg) = unpack 'vv', $self->peek(0x43 * 4, 4);
    my $font = $self->peek($off || $seg ? $seg * 16 + $off : 0xFFA6E, 1024);
    return Snap::screen_text($self->peek(0xB8000, 0x4000), $mode, $font);
  }
  my $mem = $self->peek(0xB8000, 4000);
  my $text = join '', map { substr($mem, $_ * 2, 1) } 0 .. 1999;
  $text =~ tr/\x00-\x1f\x7f-\xff/ /;
  return join "\n", map { substr($text, $_ * 80, 80) =~ s/\s+\z//r } 0 .. 24;
}

sub cursor ($self) {
  my $bda = $self->peek(0x450, 0x13);
  my $page = ord substr $bda, 0x12, 1;
  my ($col, $row) = unpack 'CC', substr $bda, 2 * ($page & 7), 2;
  return ($row, $col);
}

sub wait_for ($self, $re, $secs) {
  my $end = time + $secs;
  while(1) {
    my $s = $self->screen;
    return $s if $s =~ $re;
    die "timed out after $secs s waiting for $re; screen:\n$s\n" if time > $end;
    sleep 0.2;
  }
}

my %qcode = (' ' => ['spc'], "\n" => ['ret'], ':' => ['shift', 'semicolon'],
  '+' => ['shift', 'equal'], '-' => ['minus'], '=' => ['equal'], '.' => ['dot'],
  ',' => ['comma'], '"' => ['shift', 'apostrophe'], "'" => ['apostrophe'],
  '\\' => ['backslash'], '*' => ['shift', '8'], '(' => ['shift', '9'],
  ')' => ['shift', '0'], '$' => ['shift', '4'], '/' => ['slash'],
  ';' => ['semicolon'], '<' => ['shift', 'comma'], '>' => ['shift', 'dot'],
  '?' => ['shift', 'slash'], '!' => ['shift', '1'], '#' => ['shift', '3'],
  '%' => ['shift', '5'], '&' => ['shift', '7']);

sub type ($self, $text) {
  for my $c (split //, $text) {
    my $keys = $qcode{$c} // ($c =~ /^[a-z0-9]$/ ? [$c] : $c =~ /^[A-Z]$/ ? ['shift', lc $c]
      : die "type: no key for '$c'\n");
    $self->press(@$keys);
  }
}

sub press ($self, @keys) {
  my $hold = int($self->{key_hold} * 1000 + 0.5);
  $self->qmp('send-key', 'hold-time' => $hold, keys => [ map { { type => 'qcode', data => $_ } } @keys ]);
  sleep $self->{key_hold} * (2 * @keys + 1) + $self->{key_gap};
}

# Whether QEMU has exited (or been stopped).
sub exited ($self) {
  return 1 unless $live{ $self->{pid} };
  local $?;
  return 0 unless waitpid($self->{pid}, WNOHANG) == $self->{pid};
  delete $live{ $self->{pid} };
  return 1;
}

# Kill QEMU and reap it. Safe to call more than once.
sub stop ($self) {
  return unless $self->{pid} && delete $live{$self->{pid}};
  local $?;    # waitpid sets it; an exiting program's status must stand
  close $self->{qmp} if $self->{qmp};
  kill 'KILL', $self->{pid};
  waitpid $self->{pid}, 0;
}

sub DESTROY ($self) { $self->stop }

1;
