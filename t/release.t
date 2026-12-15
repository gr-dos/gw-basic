use 5.042;
use warnings;
use Test::More;
use FindBin;
use File::Temp qw( tempdir );
use JSON::PP ();
use lib "$FindBin::Bin/lib";
use Fake qw( checkout fake write_file read_file run );

# scripts/release against t/fake/release-gh, a stand-in for GitHub's
# releases (gh api) and origin's tags (git ls-remote).
my $co = checkout('release');
fake('release-gh', "$co/bin/gh");
write_file("$co/bin/git", "#!/bin/sh\nFAKE_AS=git exec \"\$(dirname \"\$0\")/gh\" \"\$@\"\n", 0755);
my $COMMIT = 'a' x 40;
my $dist = "$co/dist";
my %files = ('gwbasic-0.01-dos.zip' => "PK dos\x00", 'gwbasic-0.01-dos.zip.sha256' => "abc  gwbasic-0.01-dos.zip\n",
  'gwbasic-0.01-src.zip' => "PK src\xFF");
write_file("$dist/$_", $files{$_}) for keys %files;
write_file("$co/notes.md", "The notes.\n");

# A fresh GitHub and origin; scripts/release with FAIL injected.
my $gh;
sub fresh () { $gh = tempdir(CLEANUP => 1) }
sub release ($fail, @args) {
  run({ FAKE_RELEASE => $gh, FAKE_FAIL => $fail, GITHUB_REPOSITORY => 'gr-dos/gw-basic',
    RELEASE_GH => "$co/bin/gh", RELEASE_GIT => "$co/bin/git" }, "$co/scripts/release", @args);
}
sub publish ($fail = '') { release($fail, 'publish', '0.01', $COMMIT, $dist, "$co/notes.md") }
sub state_of ($fail = '') { release($fail, 'state', '0.01') }
sub github () { JSON::PP->new->decode(read_file("$gh/state.json")) }

subtest 'a version not released' => sub {
  fresh();
  my ($rc, $out) = state_of();
  is $rc, 0, 'state succeeds' or diag $out;
  is $out, "new\n", 'new';
};

subtest 'publish' => sub {
  fresh();
  my ($rc, $out) = publish();
  is $rc, 0, 'succeeds' or diag $out;
  like $out, qr/draft 1 of v0\.01.*uploaded .*assets are the release files.*v0\.01 published, tag at $COMMIT/s, 'says what it did';
  my $g = github();
  is $g->{tags}{'v0.01'}, $COMMIT, 'the tag, at the commit';
  my ($r) = $g->{releases}->@*;
  ok !$r->{draft}, 'the release, published';
  is $r->{body}, "The notes.\n", 'with the notes';
  is_deeply [ sort map { $_->{name} } $r->{assets}->@* ], [ sort keys %files ], 'and the three files';
  my @calls = split /\n/, read_file("$gh/calls");
  my ($create) = grep { / -X POST repos\/gr-dos\/gw-basic\/releases / } @calls;
  like $create, qr/draft=true/, 'made as a draft';
  my $i = 0;
  my %at = map { $_ => $i++ } @calls;
  my ($last_get) = grep { /Accept: application\/octet-stream/ } reverse @calls;
  my ($patch) = grep { /-X PATCH/ } @calls;
  ok $at{$last_get} < $at{$patch}, 'published only after every asset was read back';
  ($rc, $out) = state_of();
  is $out, "released\n", 'then state: released';
  ($rc, $out) = publish();
  isnt $rc, 0, 'and publish again fails';
  like $out, qr/v0\.01 is already released/, 'says so';
};

subtest 'a publication that does not finish' => sub {
  for my $case (
    [ 'an upload fails', 'upload:gwbasic-0.01-src.zip', qr/failed/, 0 ],
    [ 'an asset is stored wrong', 'corrupt:gwbasic-0.01-dos.zip', qr/draft 1: gwbasic-0\.01-dos\.zip is not /, 0 ],
    [ 'the draft is not published', 'publish', qr/failed .*PATCH/, 0 ],
    [ 'the tag is made elsewhere', 'tag-elsewhere', qr/tag v0\.01 is at f{40}, not $COMMIT: do not move it/, 1 ],
  ) {
    my ($what, $fail, $why, $tagged) = @$case;
    fresh();
    my ($rc, $out) = publish($fail);
    isnt $rc, 0, "$what: fails";
    like $out, $why, 'says why';
    my $g = github();
    if($tagged) {
      is $g->{tags}{'v0.01'}, 'f' x 40, 'the tag is left where it is';
    }
    else {
      ok !$g->{tags}{'v0.01'}, 'no tag';
      ok $g->{releases}[0]{draft}, 'only a draft';
    }
    ($rc, $out) = state_of();
    is $rc, 1, 'then state fails';
    like $out, $tagged ? qr/tag v0\.01 is at f{40}, but its release 1 is not complete|tag v0\.01 is at f{40}/
      : qr/v0\.01 has no tag, but GitHub has 1 release\(s\) of it, draft 1: a publication that did not finish/, 'says what it found';
    like $out, qr/README\.md, "Releasing"/, 'and where recovery is';
    ($rc, $out) = publish();
    isnt $rc, 0, 'and publish refuses to go on';
  }
};

subtest 'state' => sub {
  fresh();
  my ($rc, $out) = state_of('ls-remote');
  is $rc, 1, 'a tag lookup that fails: fails';
  like $out, qr/could not look up tag v0\.01 on origin \(git ls-remote status 128\)/, 'not taken as no tag';
  write_file("$gh/state.json", JSON::PP->new->encode({ releases => [], tags => { 'v0.01' => $COMMIT }, next => 1 }));
  ($rc, $out) = state_of();
  is $rc, 1, 'a tag with no release: fails';
  like $out, qr/tag v0\.01 is at $COMMIT, but there is no release of it/, 'says so';
  write_file("$gh/state.json", JSON::PP->new->encode({ tags => { 'v0.01' => $COMMIT }, next => 9, releases => [
    { id => 1, tag_name => 'v0.01', draft => JSON::PP::false, assets => [ map { { id => 2, name => $_, state => 'uploaded' } }
      'gwbasic-0.01-dos.zip', 'gwbasic-0.01-src.zip' ] } ] }));
  ($rc, $out) = state_of();
  is $rc, 1, 'an asset missing: fails';
  like $out, qr/its assets are gwbasic-0\.01-dos\.zip gwbasic-0\.01-src\.zip, not/, 'says so';
  for my $v ('1.0', '0.01; echo x', '') {
    ($rc, $out) = release('', 'state', $v);
    is $rc, 1, "VERSION '$v': fails";
    like $out, qr/VERSION: '\Q$v\E' is not a version such as 0\.01/, 'says so';
  }
  ($rc, $out) = run({ FAKE_RELEASE => $gh, GITHUB_REPOSITORY => 'x', RELEASE_GH => "$co/bin/gh", RELEASE_GIT => "$co/bin/git" },
    "$co/scripts/release", 'state', '0.01');
  like $out, qr/GITHUB_REPOSITORY is not OWNER\/NAME/, 'a repository that is not one: fails';
};

done_testing;
