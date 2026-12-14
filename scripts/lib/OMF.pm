package OMF;

use 5.042;
use warnings;
use Exporter qw( import );

our @EXPORT_OK = qw( read_omf );

# ABSTRACT: Read the parts of a 16-bit OMF object that scripts/check-8086 needs

=head1 SYNOPSIS

 my $obj = read_omf('build/8086/ms/GWMAIN.OBJ');
 for my $line ($obj->{lines}->@*) {
   say "$obj->{segs}[$line->{seg}]{name} line $line->{line} at $line->{offset}";
 }

=head1 DESCRIPTION

C<read_omf($path)> reads an object file as JWasm writes it for 16-bit DOS
and returns:

=over 4

=item C<segs>

its segments, by SEGDEF index from 1: C<name>, C<class>, C<length>;

=item C<pubs>

its public symbols in a segment: C<name>, C<seg>, C<offset>;

=item C<absolutes>

the names of its public symbols in no segment (an C<EQU> made public);

=item C<data>

its LEDATA records: C<seg>, C<offset>, C<bytes>;

=item C<fixups>

the places its FIXUPP records patch, which the linker fills in: C<seg>,
C<offset>, C<size> in bytes, C<loc> (the location type: 0 low byte, 1
offset, 2 segment, 3 far pointer, 4 high byte, 5 offset), C<self> (true if
relative to the instruction, as in a near jump), and C<target>: C<kind>
(C<seg>, C<grp>, C<ext> or C<frame>), C<index> (of the SEGDEF, GRPDEF or
EXTDEF, or the frame number) and C<disp>, the displacement given, if any;

=item C<extdefs>

its external names, by EXTDEF index from 1;

=item C<lines>

its line numbers (LINNUM, written with JWasm's C<-Zd>): C<seg>, C<line>,
C<offset>, one for each source line that assembles to an instruction, at
the instruction's first byte. A macro's expansion has one, for the line
that calls it.

=item C<iterated>

where its LIDATA records (C<DUP>) start, C<seg> and C<offset>; their
contents are not read.

=back

It dies on a record it cannot read, on 32-bit records, and on any record
but those above and THEADR, LHEADR, COMENT, MODEND and GRPDEF, which hold
nothing these need: a COMDEF, LPUBDEF or COMDAT, say, would define symbols
or data this does not read.

=cut

sub slurp ($path) {
  open my $fh, '<:raw', $path or die "unable to read $path: $!\n";
  local $/;
  return scalar <$fh>;
}

# A record's fields, read in order from $r->{body} at $r->{pos}.
sub byte ($r) {
  die "$r->{where}: record too short\n" if $r->{pos} + 1 > length $r->{body};
  return ord substr $r->{body}, $r->{pos}++, 1;
}

sub word ($r) {
  die "$r->{where}: record too short\n" if $r->{pos} + 2 > length $r->{body};
  my $w = unpack 'v', substr $r->{body}, $r->{pos}, 2;
  $r->{pos} += 2;
  return $w;
}

sub index_field ($r) {
  my $b = byte($r);
  return $b < 0x80 ? $b : (($b & 0x7F) << 8) | byte($r);
}

sub name ($r) {
  my $n = byte($r);
  die "$r->{where}: record too short\n" if $r->{pos} + $n > length $r->{body};
  my $s = substr $r->{body}, $r->{pos}, $n;
  $r->{pos} += $n;
  return $s;
}

sub more ($r) { return $r->{pos} < length $r->{body} }

# The records that hold nothing a check of the code needs: the module's
# name, comments, its end, and groups (which only name segments together).
# Any other record not read here is refused, so that nothing that defines
# symbols, data or fixups is passed over.
my %IGNORED = map { $_ => 1 } 0x80, 0x82, 0x88, 0x8A, 0x9A;   # THEADR LHEADR COMENT MODEND GRPDEF

# The bytes a fixup's location covers, by its type.
my %LOCSIZE = (0 => 1, 1 => 2, 2 => 2, 3 => 4, 4 => 1, 5 => 2);

sub read_omf ($path) {
  my $file = slurp($path);
  my(@lnames, @segs, @pubs, @data, @fixups, @lines, @iterated, @extdefs, @absolutes);
  my $last;           # the last LEDATA, which a FIXUPP refers to
  my @target_thread;  # the targets set by THREAD subrecords, by number
  my $pos = 0;
  while($pos < length $file) {
    die "$path: record at $pos runs past the end\n" if $pos + 3 > length $file;
    my($type, $len) = unpack 'C v', substr $file, $pos, 3;
    die "$path: record at $pos runs past the end\n" if $pos + 3 + $len > length $file;
    # The body leaves out the checksum byte.
    my $r = { body => substr($file, $pos + 3, $len - 1), pos => 0,
              where => sprintf('%s: record %02Xh at %d', $path, $type, $pos) };
    $pos += 3 + $len;

    if($type == 0x96) {                         # LNAMES
      push @lnames, name($r) while more($r);
    }
    elsif($type == 0x98) {                      # SEGDEF
      my $acbp = byte($r);
      if(($acbp >> 5) == 0) { word($r); byte($r) }   # absolute: frame, offset
      my $length = word($r);
      $length = 0x10000 if $acbp & 2;
      my $segname = index_field($r);
      my $class = index_field($r);
      push @segs, { name => $lnames[$segname - 1] // '', class => $lnames[$class - 1] // '',
                    length => $length };
    }
    elsif($type == 0x90) {                      # PUBDEF
      index_field($r);                          # group
      my $seg = index_field($r);
      word($r) if $seg == 0;                    # frame
      while(more($r)) {
        my $n = name($r);
        my $offset = word($r);
        index_field($r);                        # type
        push @pubs, { name => $n, seg => $seg, offset => $offset } if $seg;
        push @absolutes, $n unless $seg;
      }
    }
    elsif($type == 0xA0) {                      # LEDATA
      my $seg = index_field($r);
      my $offset = word($r);
      $last = { seg => $seg, offset => $offset, bytes => substr $r->{body}, $r->{pos} };
      push @data, $last;
    }
    elsif($type == 0x9C) {                      # FIXUPP
      while(more($r)) {
        my $b = byte($r);
        if(!($b & 0x80)) {                      # THREAD, frame or target
          my $method = ($b >> 2) & 7;
          my $index;
          $index = index_field($r) if $method < 3;
          $index = word($r) if $method == 3;
          $target_thread[$b & 3] = { method => $method & 3, index => $index } unless $b & 0x40;
          next;
        }
        my $locat = ($b << 8) | byte($r);
        my $loc = ($locat >> 10) & 0xF;
        my $at = $locat & 0x3FF;
        my $size = $LOCSIZE{$loc} // die "$r->{where}: fixup location type $loc\n";
        die "$r->{where}: FIXUPP with no LEDATA before it\n" unless $last;
        my $fix = byte($r);
        unless($fix & 0x80) {                   # frame given here
          my $frame = ($fix >> 4) & 7;
          index_field($r) if $frame < 3;
          word($r) if $frame == 3;
        }
        my $target;
        if($fix & 0x08) {                       # target from a thread
          $target = $target_thread[$fix & 3] // die "$r->{where}: target thread $fix unset\n";
        }
        else {                                  # target given here
          my $method = $fix & 3;
          my $index;
          $index = index_field($r) if $method < 3;
          $index = word($r) if $method == 3;
          $target = { method => $method, index => $index };
        }
        my $disp = $fix & 0x04 ? 0 : word($r);
        push @fixups, { seg => $last->{seg}, offset => $last->{offset} + $at, size => $size,
          loc => $loc, self => !($locat & 0x4000),
          target => { kind => (qw( seg grp ext frame ))[$target->{method}], index => $target->{index},
                      disp => $disp } };
      }
    }
    elsif($type == 0x8C) {                      # EXTDEF
      while(more($r)) {
        push @extdefs, name($r);
        index_field($r);                        # type
      }
    }
    elsif($type == 0x94) {                      # LINNUM
      index_field($r);                          # group
      my $seg = index_field($r);
      while(more($r)) {
        my $line = word($r);
        push @lines, { seg => $seg, line => $line, offset => word($r) };
      }
    }
    elsif($type == 0xA2) {                      # LIDATA: where only
      my $seg = index_field($r);
      push @iterated, { seg => $seg, offset => word($r) };
      undef $last;
    }
    elsif($type & 1 && $type >= 0x88) {
      die "$r->{where}: a 32-bit record\n";
    }
    elsif(!$IGNORED{$type}) {
      die "$r->{where}: a record this reader does not handle\n";
    }
  }
  return { segs => [ undef, @segs ], pubs => \@pubs, data => \@data,
           fixups => \@fixups, lines => \@lines, iterated => \@iterated,
           extdefs => [ undef, @extdefs ], absolutes => \@absolutes };
}

1;
