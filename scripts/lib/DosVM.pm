package DosVM;

use 5.042;
use warnings;
use IO::Socket::UNIX;
use JSON::PP;
use Time::HiRes qw( sleep time );

# ABSTRACT: Drive a DOS session in headless QEMU: type keys, read the screen

=head1 SYNOPSIS

 my $vm = DosVM->new(dir => $tmp, floppy_a => $grdos, floppy_b => $disk);
 $vm->wait_for(qr/^A:\\>/m, 30);
 $vm->type("B:\nGWBASIC\n");
 say $vm->screen;

=head1 DESCRIPTION

Boots QEMU (C<qemu-system-i386>, PC machine, 640 KB, no display) from
FLOPPY_A, opened read-only so the image is never changed, with FLOPPY_B as
drive B:. It is driven over QMP, QEMU's JSON control protocol, through a
socket in DIR:

=over 4

=item C<screen>

The 80x25 text screen, read from video memory at B800:0000 with
C<pmemsave>: 25 lines, trailing blanks removed, control and non-ASCII
characters shown as blanks. It assumes a colour text mode (CGA); the
monochrome adapter's memory at B000:0000 is not read.

=item C<wait_for(REGEX, SECONDS)>

Polls the screen until REGEX matches it and returns the screen, or dies
with the last screen after SECONDS.

=item C<type(TEXT)>

Sends TEXT as key presses. Letters are typed unshifted (DOS and BASIC
upper-case them as needed); "\n" is Enter.

=back

QEMU is killed when the object is destroyed, or when the program exits.

=cut

my %live;
END { kill 'KILL', $_ for keys %live; waitpid $_, 0 for keys %live }

sub new ($class, %args) {
  my $dir = $args{dir} // die "dir required\n";
  my $sock = "$dir/qmp.sock";
  unlink $sock;
  my @cmd = ('qemu-system-i386', '-M', 'pc', '-m', '1', '-display', 'none',
    '-drive', "if=floppy,index=0,format=raw,readonly=on,file=$args{floppy_a}",
    ($args{floppy_b} ? ('-drive', "if=floppy,index=1,format=raw,file=$args{floppy_b}") : ()),
    '-boot', 'a', '-qmp', "unix:$sock,server=on,wait=off");
  open my $log, '>', "$dir/qemu.log" or die "$dir/qemu.log: $!";
  my $pid = fork // die "fork: $!";
  if(!$pid) {
    open STDOUT, '>&', $log or die;
    open STDERR, '>&', $log or die;
    exec @cmd or die "qemu-system-i386: $!\n";
  }
  $live{$pid} = 1;
  my $self = bless { dir => $dir, pid => $pid, json => JSON::PP->new }, $class;

  my $end = time + 10;
  until(-S $sock) {
    die "qemu did not start (see $dir/qemu.log)\n" if time > $end || waitpid($pid, 1) == $pid;
    sleep 0.05;
  }
  $self->{qmp} = IO::Socket::UNIX->new(Peer => $sock) or die "$sock: $!\n";
  $self->_reply;                     # greeting
  $self->qmp('qmp_capabilities');
  return $self;
}

sub _reply ($self) {
  my $fh = $self->{qmp};
  while(my $line = <$fh>) {
    my $msg = $self->{json}->decode($line);
    return $msg if exists $msg->{return} || exists $msg->{error} || exists $msg->{QMP};
  }
  die "qemu exited (see $self->{dir}/qemu.log)\n";
}

sub qmp ($self, $cmd, %args) {
  print { $self->{qmp} } $self->{json}->encode({ execute => $cmd, (%args ? (arguments => \%args) : ()) }), "\n";
  my $r = $self->_reply;
  die "qmp $cmd: $r->{error}{desc}\n" if $r->{error};
  return $r->{return};
}

sub screen ($self) {
  my $file = "$self->{dir}/screen.bin";
  unlink $file;
  $self->qmp('pmemsave', val => 0xB8000, size => 4000, filename => $file);
  open my $fh, '<:raw', $file or die "$file: $!\n";
  local $/;
  my $mem = <$fh>;
  my $text = join '', map { substr($mem, $_ * 2, 1) } 0 .. 1999;
  $text =~ tr/\x00-\x1f\x7f-\xff/ /;
  return join "\n", map { substr($text, $_ * 80, 80) =~ s/\s+\z//r } 0 .. 24;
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
  ',' => ['comma'], '"' => ['shift', 'apostrophe'], '\\' => ['backslash'],
  '*' => ['shift', '8'], '(' => ['shift', '9'], ')' => ['shift', '0'],
  '$' => ['shift', '4'], '/' => ['slash'], ';' => ['semicolon']);

sub type ($self, $text) {
  for my $c (split //, $text) {
    my $keys = $qcode{$c} // ($c =~ /^[A-Za-z0-9]$/ ? [lc $c] : die "type: no key for '$c'\n");
    $self->qmp('send-key', keys => [ map { { type => 'qcode', data => $_ } } @$keys ]);
    sleep 0.03;
  }
}

sub DESTROY ($self) {
  return unless $self->{pid} && delete $live{$self->{pid}};
  kill 'KILL', $self->{pid};
  waitpid $self->{pid}, 0;
}

1;
