use 5.042;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/lib", "$FindBin::Bin/../scripts/lib";
use File::Temp qw( tempdir );
use JSON::PP;
use Time::HiRes qw( time );
use Fake qw( write_file read_file fake );

# Every signal DosVM sends, as "SIGNAL PID", to show none goes to a child
# already reaped, whose pid may be another process's by then.
my @signals;
BEGIN { *CORE::GLOBAL::kill = sub ($sig, @pids) { push @signals, map { "$sig $_" } @pids; CORE::kill($sig, @pids) } }
use DosVM;

# scripts/lib/DosVM.pm against t/fake/qemu-system-i386, first on PATH.
my $bin = tempdir(CLEANUP => 1);
fake('qemu-system-i386', "$bin/qemu-system-i386");
local $ENV{PATH} = "$bin:$ENV{PATH}";

# A new VM in a fresh directory, with FAKE_QEMU_* from %env; returns the
# VM, or undef and the error, and the fake's pid.
sub start (%env) {
  my $dir = tempdir(CLEANUP => 1);
  local %ENV = (%ENV, FAKE_QEMU_PID => "$dir/pid", FAKE_QEMU_KEYS => "$dir/keys", %env);
  my $vm = eval { DosVM->new(dir => $dir, floppy_a => '/dev/null', timeout => 1, key_hold => 0.01, key_gap => 0.01) };
  my $err = $@;
  my $pid = -f "$dir/pid" ? read_file("$dir/pid") : undef;
  return ($vm, $err, $pid, $dir);
}

sub gone ($pid) { !kill 0, $pid }    # a zombie still counts as there

subtest 'types, presses and reads the screen' => sub {
  my ($vm, $err, $pid, $dir) = start(FAKE_QEMU_TEXT => 'Ok' . (' ' x 78) . 'B:\\>');
  ok $vm, 'started' or return diag $err;
  is $vm->screen, "Ok\nB:\\>" . ("\n" x 23), 'screen: lines, trailing blanks dropped';
  is length $vm->peek(0x400, 16), 16, 'peek';
  # The fake's memory is character, attribute 7, ...: at 0040:0050, page
  # 0's column is 'O' and its row 7; at 0040:0062, the page, ' ' & 7 = 0.
  is_deeply [ $vm->cursor ], [ 7, ord 'O' ], 'cursor: row, column of the active page';
  my $t = time;
  $vm->type("Aa1\n");
  $vm->press('ctrl', 'c');
  # 0.01 s held after each press and release, then 0.01 s: 2 keys 0.06 s,
  # 1 key 0.04 s.
  cmp_ok time - $t, '>=', 0.06 + 3 * 0.04 + 0.06, 'waits for each release';
  my @keys = map { decode_json($_) } split /\n/, read_file("$dir/keys");
  is_deeply [ map { join '+', map { $_->{data} } @{ $_->{keys} } } @keys ],
    [ 'shift+a', 'a', '1', 'ret', 'ctrl+c' ], 'keys: capitals shifted, one send-key each';
  is_deeply [ map { $_->{'hold-time'} } @keys ], [ (10) x 5 ], 'explicit hold time';
  $vm->stop;
  ok gone($pid), 'stop kills and reaps qemu';
};

subtest 'drives and COM1' => sub {
  my $dir = tempdir(CLEANUP => 1);
  local $ENV{FAKE_QEMU_ARGS} = "$dir/args";
  my $vm = DosVM->new(dir => $dir, floppy_a => 'a.img', floppy_b => 'b.img', hd => 'c.img',
    hd_chs => [ 40, 16, 63 ], serial => "$dir/com1.log", timeout => 1);
  my $args = join ' ', split /\n/, read_file("$dir/args");
  like $args, qr/-drive if=floppy,index=0,format=raw,readonly=on,file=a\.img /, 'A: read-only';
  like $args, qr/-drive if=floppy,index=1,format=raw,file=b\.img /, 'B:';
  like $args, qr/-drive if=none,id=hd0,format=raw,file=c\.img -device ide-hd,drive=hd0,bus=ide\.0,cyls=40,heads=16,secs=63,bios-chs-trans=none /,
    'C: with its geometry, untranslated';
  like $args, qr/-serial file:\Q$dir\E\/com1\.log /, 'COM1 to a file';
  $vm->stop;
};

subtest 'no greeting' => sub {
  my $t = time;
  my ($vm, $err, $pid, $dir) = start(FAKE_QEMU => 'silent');
  ok !$vm, 'new fails';
  like $err, qr/^qemu did not answer the greeting within 1 s \(see \Q$dir\E\/qemu\.log\)/, 'says why';
  cmp_ok time - $t, '<', 5, 'promptly';
  ok gone($pid), 'qemu killed and reaped';
};

subtest 'no reply to a command' => sub {
  my ($vm, $err, $pid) = start(FAKE_QEMU => 'mute');
  ok $vm, 'started' or return diag $err;
  my $t = time;
  ok !eval { $vm->screen; 1 }, 'screen fails';
  like $@, qr/^qemu did not answer qmp pmemsave within 1 s/, 'says why';
  cmp_ok time - $t, '<', 5, 'promptly';
  ok gone($pid), 'qemu killed and reaped';
  ok !eval { $vm->screen; 1 }, 'later calls fail too';
  like $@, qr/^qemu has been stopped: qemu did not answer qmp pmemsave/, 'saying why';
};

subtest 'qemu hangs up' => sub {
  my ($vm, $err, $pid) = start(FAKE_QEMU => 'hang-up');
  ok $vm, 'started' or return diag $err;
  ok !$vm->exited, 'running';
  ok !eval { $vm->type('a'); 1 }, 'send-key fails';
  ok $vm->exited, 'exited';
  like $@, qr/^qemu closed qmp during qmp send-key/, 'says why';
  ok gone($pid), 'qemu reaped';
};

subtest 'qemu exits by itself' => sub {
  my ($vm, $err, $pid) = start(FAKE_QEMU => 'exit');
  ok $vm, 'started' or return diag $err;
  ok !$vm->exited, 'running';
  my $t = time;
  sleep 0.1 until $vm->exited || time - $t > 5;
  ok $vm->exited, 'then exited';
  ok gone($pid), 'and reaped';
};

subtest 'qemu exits before its socket' => sub {
  @signals = ();
  my $t = time;
  my ($vm, $err, $pid, $dir) = start(FAKE_QEMU => 'exit-early');
  ok !$vm, 'new fails';
  like $err, qr/^qemu did not start \(see \Q$dir\E\/qemu\.log\)/, 'says why';
  cmp_ok time - $t, '<', 5, 'promptly';
  is_deeply [ grep { !/^0 / } @signals ], [], 'reaped, so never killed';
};

subtest 'qemu closes qmp before a write' => sub {
  my ($vm, $err, $pid) = start(FAKE_QEMU => 'close');
  ok $vm, 'started' or return diag $err;
  sleep 0.5;    # it exits at once; unreaped, so gone() cannot tell
  ok !eval { $vm->type('a'); 1 }, 'send-key fails, without SIGPIPE killing us';
  like $@, qr/^(qmp send-key: Broken pipe|qemu closed qmp during qmp send-key)/, 'says why';
  ok $vm->exited, 'qemu stopped';
};

subtest 'exit status kept' => sub {
  # QEMU still running at exit: END kills and reaps it, which must not
  # change the program's exit status.
  my $dir = tempdir(CLEANUP => 1);
  local $ENV{FAKE_QEMU_PID} = "$dir/pid";
  system($^X, "-I$FindBin::Bin/../scripts/lib", '-MDosVM', '-e',
    'our $vm = DosVM->new(dir => shift, floppy_a => "/dev/null", timeout => 1); exit 3', $dir);
  is $? >> 8, 3, 'exit 3';
  ok gone(read_file("$dir/pid")), 'qemu killed and reaped';
};

subtest 'unknown key' => sub {
  my ($vm, $err) = start();
  ok $vm, 'started' or return diag $err;
  ok !eval { $vm->type('~'); 1 }, 'type fails';
  like $@, qr/^type: no key for '~'/, 'says which';
};

done_testing;
