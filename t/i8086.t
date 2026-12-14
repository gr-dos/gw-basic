use 5.042;
use warnings;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/../scripts/lib";
use I8086 qw( decode );

sub d ($hex, $pos = 0, $base = 0) { return decode(pack('H*', $hex), $pos, $base) }

subtest 'lengths' => sub {
  my @cases = (
    [ 'C3',           1, 'RET' ],
    [ 'B80100',       3, 'MOV AX,imm16' ],
    [ 'B001',         2, 'MOV AL,imm8' ],
    [ '8BC3',         2, 'MOV AX,BX' ],
    [ '8B07',         2, 'MOV AX,[BX]' ],
    [ '8B4702',       3, 'MOV AX,[BX+2]: disp8' ],
    [ '8B870001',     4, 'MOV AX,[BX+100h]: disp16' ],
    [ '8B060001',     4, 'MOV AX,[100h]: mod 0, r/m 6' ],
    [ 'C606000101',   5, 'MOV BYTE PTR [100h],1' ],
    [ 'C70600010100', 6, 'MOV WORD PTR [100h],1' ],
    [ '81C30001',     4, 'ADD BX,imm16' ],
    [ '83C301',       3, 'ADD BX,imm8, sign-extended' ],
    [ 'F6C301',       3, 'TEST BL,imm8' ],
    [ 'F7C30100',     4, 'TEST BX,imm16' ],
    [ 'F7DA',         2, 'NEG DX: no immediate' ],
    [ 'A10001',       3, 'MOV AX,[moffs]' ],
    [ '2E8A07',       3, 'CS: MOV AL,[BX]' ],
    [ 'F3A4',         2, 'REP MOVSB' ],
    [ '9A00000000',   5, 'CALL far' ],
    [ 'CD21',         2, 'INT 21h' ],
    [ 'D40A',         2, 'AAM' ],
    [ 'E460',         2, 'IN AL,60h' ],
    [ 'FF36E905',     4, 'PUSH [5E9h]' ],
    [ '8CDA',         2, 'MOV DX,DS' ],
  );
  for my $c (@cases) {
    my $i = d($c->[0]);
    is $i->{len}, $c->[1], "$c->[2]: $c->[1] bytes";
    ok !$i->{bad}, "$c->[2]: 8086" or diag $i->{bad};
  }
};

subtest 'flow and targets' => sub {
  my $i = d('90EB02', 1);
  is_deeply [ @$i{qw( len flow target )} ], [ 2, 'jump', 5 ], 'JMP SHORT +2';
  $i = d('74FE');
  is_deeply [ @$i{qw( flow target )} ], [ 'cond', 0 ], 'JZ to itself';
  $i = d('E2FE');
  is $i->{flow}, 'cond', 'LOOP';
  $i = d('E8FDFF');
  is_deeply [ @$i{qw( len flow target )} ], [ 3, 'call', 0 ], 'CALL back to itself';
  $i = d('E90000');
  is_deeply [ @$i{qw( flow target )} ], [ 'jump', 3 ], 'JMP near';
  is d('C3')->{flow}, 'end', 'RET';
  is d('C20200')->{flow}, 'end', 'RET n';
  is d('CB')->{flow}, 'end', 'RETF';
  is d('CF')->{flow}, 'end', 'IRET';
  is d('FFE3')->{flow}, 'end', 'JMP BX';
  is d('FF27')->{flow}, 'end', 'JMP [BX]';
  is d('FFD3')->{flow}, 'call', 'CALL BX';
  ok !defined d('FFD3')->{target}, 'with no target known';
  ok d($_)->{indirect}, "$_: indirect" for qw( FFE3 FF27 FFD3 FF1F FF2F );
  ok !d($_)->{indirect}, "$_: not indirect" for qw( E8FDFF EB00 C3 FF07 );
  $i = d('EA34120100');
  is_deeply [ @$i{qw( len flow target far )} ], [ 5, 'jump', 0x1234 + 0x10, 1 ], 'JMP far 0001:1234';
  $i = d('9A0500B00B');
  is_deeply [ @$i{qw( len flow target far )} ], [ 5, 'call', 0xBB05, 1 ], 'CALL far 0BB0:0005';
  is d('40')->{flow}, 'next', 'INC AX';
  # Within a segment that starts at 10h, offsets wrap at 64 KB.
  $i = d(('90' x 16) . 'EBFE', 16, 16);
  is $i->{target}, 16, 'in a segment not at 0';
  $i = d(('90' x 16) . 'E9FCFF', 16, 16);
  is $i->{target}, 16 + 0xFFFF, 'wraps at 64 KB';
};

subtest 'not the 8086' => sub {
  my @cases = (
    [ '60',     qr/186 or later/,    'PUSHA' ],
    [ '6A01',   qr/186 or later/,    'PUSH imm8' ],
    [ '66',     qr/186 or later/,    'operand-size prefix' ],
    [ 'C1E002', qr/186 shift/,       'SHL AX,2' ],
    [ 'C80000', qr/ENTER/,           'ENTER' ],
    [ 'C9',     qr/LEAVE/,           'LEAVE' ],
    [ '0FB6C0', qr/POP CS/,          '0Fh: MOVZX on a 386' ],
    [ 'D6',     qr/SALC/,            'SALC' ],
    [ 'F1',     qr/undefined/,       'F1h' ],
    [ '8200',   qr/alias of 80h/,    '82h' ],
    [ 'D9C0',   qr/8087/,            'FLD ST(0)' ],
    [ 'D1F0',   qr/SAL alias/,       'D1h /6' ],
    [ 'F6C8',   qr/TEST alias/,      'F6h /1' ],
    [ 'FEF0',   qr/undefined/,       'FEh /6' ],
    [ 'FFF8',   qr/undefined/,       'FFh /7' ],
    [ '8FC8',   qr/undefined/,       '8Fh /1' ],
    [ 'C6C800', qr/undefined/,       'C6h /1' ],
    [ '8DC0',   qr/memory operand/,  'LEA AX,AX' ],
    [ 'FFD8',   qr/memory operand/,  'CALL FAR AX' ],
    [ '8EE0',   qr/segment register/, 'MOV FS,AX' ],
    [ '8CE0',   qr/segment register/, 'MOV AX,FS' ],
    [ '8EC8',   qr/MOV CS/,          'MOV CS,AX' ],
    [ '8E0E3412', qr/MOV CS/,        'MOV CS,[1234h]' ],
    [ 'D40C',   qr/base other than 10/, 'AAM 12' ],
    [ 'D510',   qr/base other than 10/, 'AAD 16' ],
    [ 'F340',   qr/repeat prefix/,   'REP INC AX' ],
    [ 'F22E8B07', qr/repeat prefix/, 'REPNE CS: MOV AX,[BX]' ],
    [ '2E66',   qr/186 or later/,    'after a prefix' ],
  );
  for my $c (@cases) {
    my $i = d($c->[0]);
    like $i->{bad} // '', $c->[1], $c->[2];
  }
  for my $ok ([ '8ED8', 'MOV DS,AX' ], [ '8ED0', 'MOV SS,AX' ], [ '8CC8', 'MOV AX,CS' ],
              [ 'D40A', 'AAM' ], [ 'D50A', 'AAD' ], [ 'F3A4', 'REP MOVSB' ],
              [ 'F32EA5', 'REP CS: MOVSW' ], [ 'F2AE', 'REPNE SCASB' ], [ 'F0FE07', 'LOCK INC BYTE [BX]' ]) {
    is d($ok->[0])->{bad}, undef, "$ok->[1] is 8086";
  }
};

subtest 'runs past the end' => sub {
  like d('B801')->{bad}, qr/past the end/, 'immediate cut short';
  like d('8B87')->{bad}, qr/past the end/, 'displacement cut short';
  like d('2E')->{bad}, qr/past the end/, 'a prefix and nothing';
  like d('E8')->{bad}, qr/past the end/, 'CALL cut short';
};

done_testing;
