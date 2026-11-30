#!/usr/bin/perl
use strict;
use warnings;
use JSON::PP;
use File::Copy qw(copy);
use Text::ParseWords qw(shellwords);

my ($mode, $steam_dir, $pfx, $opts_file, $enable_hud) = @ARGV;
$enable_hud //= '0';

die "usage: vdf-launch-options.pl apply|restore STEAM_DIR PFX LAUNCH_OPTS_FILE [0|1]\n"
  unless defined $mode && $mode =~ /^(apply|restore)$/
      && defined $steam_dir && defined $pfx && defined $opts_file;

sub read_file {
  my ($f) = @_;
  open my $fh, '<', $f or die "$f: $!\n";
  local $/;
  my $c = <$fh>;
  close $fh;
  return $c;
}

sub write_atomic {
  my ($f, $content) = @_;
  my $tmp = "$f.fh6-fanless-new";
  open my $out, '>', $tmp or die "$tmp: $!\n";
  print {$out} $content or die "$tmp: $!\n";
  close $out or die "$tmp: $!\n";
  my $perm = (stat($f))[2];
  chmod($perm & 07777, $tmp) if defined $perm;
  rename $tmp, $f or die "rename $tmp -> $f: $!\n";
}

sub decode_vdf {
  my ($s) = @_;
  $s =~ s/\\([\\"])/$1/g;
  return $s;
}

sub encode_vdf {
  my ($s) = @_;
  $s =~ s/([\\"])/\\$1/g;
  return '"' . $s . '"';
}

sub locate_launch_options {
  my ($text) = @_;
  my @stack;
  my $pending;
  my @matches;
  my $insert;
  my $target_path = 'userlocalconfigstore/software/valve/steam/apps/2483190';

  pos($text) = 0;
  while ($text =~ /\G(?:\s+|\/\/[^\n]*(?:\n|$)|("(?:\\.|[^"\\])*"|[{}]))/gc) {
    next unless defined $1;
    my $token = $1;
    my $start = $-[1];
    my $end   = $+[1];
    if ($token eq '{') {
      die "Malformed Steam config (unexpected '{')\n" unless defined $pending;
      push @stack, lc $pending;
      undef $pending;
      next;
    }
    if ($token eq '}') {
      die "Malformed Steam config (unexpected '}')\n" if defined $pending || !@stack;
      if (join('/', @stack) eq $target_path) {
        $insert = $start;
      }
      pop @stack;
      next;
    }
    my $value = decode_vdf(substr($token, 1, -1));
    if (!defined $pending) {
      $pending = $value;
      next;
    }
    if (join('/', @stack) eq $target_path && lc($pending) eq 'launchoptions') {
      push @matches, [$start, $end, $value];
    }
    undef $pending;
  }

  die "Ambiguous or malformed Steam config\n"
    if @stack || defined $pending || @matches > 1 || substr($text, pos($text) // 0) =~ /\S/;

  return $matches[0] if @matches;
  return defined($insert) ? [$insert, $insert, ''] : undef;
}

sub parse_repo_options {
  my ($path, $hud) = @_;
  my $raw = read_file($path);
  chomp $raw;
  my @words = shellwords($raw);
  my %overrides;
  my %defaults;
  my @override_order;
  my @default_order;

  # Repo tuning keys force their values; MacGameFix keys are treated as defaults if absent.
  my %forced_keys = map { $_ => 1 } qw(
    STEAM_DYLD_INSERT_LIBRARIES
    NOTPROTON_ENV_WINENCPU
    NOTPROTON_ENV_WINEDEBUG
    D3DM_MAX_FPS
    MGF_FH6_ROSETTA_PACER
    NOTPROTON_RAW_CONTROLLERS
  );

  if ($hud eq '1') {
    $overrides{MTL_HUD_ENABLED} = '1';
    push @override_order, 'MTL_HUD_ENABLED';
  }

  for my $w (@words) {
    last if $w eq '%command%';
    next unless $w =~ /^([A-Za-z_][A-Za-z0-9_]*)=(.*)$/s;
    my ($k, $v) = ($1, $2);
    if ($forced_keys{$k}) {
      push @override_order, $k unless exists $overrides{$k};
      $overrides{$k} = $v;
    } else {
      push @default_order, $k unless exists $defaults{$k};
      $defaults{$k} = $v;
    }
  }
  return (\%overrides, \@override_order, \%defaults, \@default_order);
}

sub format_env_assign {
  my ($k, $v) = @_;
  if ($v =~ /[\s"'\\]/) {
    (my $esc = $v) =~ s/([\\"])/\\$1/g;
    return qq{$k="$esc"};
  }
  return "$k=$v";
}

sub merge_options {
  my ($old, $overrides, $override_order, $defaults, $default_order) = @_;
  my $s = $old;
  $s = '%command%' unless $s =~ /\S/;

  my @tokens;
  pos($s) = 0;
  while ($s =~ /\G\s*((?:[^\s"'\\]|"(?:\\.|[^"\\])*"|'[^']*'|\\.)+)/gc) {
    push @tokens, [$-[1], $+[1], $1];
  }

  my %seen;
  my @edits;
  my $command = 0;
  for my $t (@tokens) {
    my @word = shellwords($t->[2]);
    die "Unsupported LaunchOptions quoting in existing Steam config\n" unless @word == 1;
    my $w = $word[0];
    if ($w eq '%command%') {
      $command = 1;
      last;
    }
    die "Existing FH6 LaunchOptions uses a custom launch wrapper; apply repo options manually instead.\n"
      unless $w =~ /^([A-Za-z_][A-Za-z0-9_]*)=(.*)$/s;
    my ($k, $v) = ($1, $2);
    die "Duplicate LaunchOptions variable '$k'; clean up duplicate first.\n"
      if $seen{$k}++ && exists $overrides->{$k};
    if (exists $overrides->{$k} && $v ne $overrides->{$k}) {
      push @edits, [$t->[0], $t->[1], format_env_assign($k, $overrides->{$k})];
    }
  }
  die "Existing FH6 LaunchOptions has no %command% placeholder\n" unless $command;

  for my $e (reverse @edits) {
    substr($s, $e->[0], $e->[1] - $e->[0], $e->[2]);
  }

  my @add;
  for my $k (@$override_order) {
    push @add, format_env_assign($k, $overrides->{$k}) unless $seen{$k};
  }
  for my $k (@$default_order) {
    push @add, format_env_assign($k, $defaults->{$k}) unless $seen{$k} || exists $overrides->{$k};
  }
  return (@add ? join(' ', @add) . ' ' : '') . $s;
}

my $journal = "$pfx/.fh6-fanless-launch-options.json";
my $userdata = "$steam_dir/userdata";
opendir(my $dh, $userdata) or die "Steam userdata not found at $userdata. Start Steam once first.\n";
my @vdfs = sort map { "$userdata/$_/config/localconfig.vdf" }
                grep { /^\d+$/ && -f "$userdata/$_/config/localconfig.vdf" } readdir($dh);
closedir $dh;

die "No localconfig.vdf found under $userdata.\n" unless @vdfs;

my $saved = -f $journal ? decode_json(read_file($journal)) : {};
my @changes;
my $found = 0;

if ($mode eq 'apply') {
  my ($overrides, $override_order, $defaults, $default_order) = parse_repo_options($opts_file, $enable_hud);
  for my $f (@vdfs) {
    my $text = read_file($f);
    my $loc  = locate_launch_options($text);
    next unless $loc;
    ++$found;
    my $old = $loc->[2];
    my $new = merge_options($old, $overrides, $override_order, $defaults, $default_order);
    next if $new eq $old;
    my $rep = encode_vdf($new);
    $rep = qq{"LaunchOptions"\t\t$rep\n\t\t\t\t\t} if $loc->[0] == $loc->[1];
    my $next = $text;
    substr($next, $loc->[0], $loc->[1] - $loc->[0], $rep);
    push @changes, [$f, $text, $next, $old, $new];
  }
  die "AppID 2483190 not found under UserLocalConfigStore/Software/Valve/Steam/apps in localconfig.vdf.\nLaunch Forza Horizon 6 once from Steam first.\n"
    unless $found;

  for my $c (@changes) {
    die "Steam config $c->[0] changed during run; close Steam and retry.\n" unless read_file($c->[0]) eq $c->[1];
  }
  for my $c (@changes) {
    my ($f, $before, $after, $old, $new) = @$c;
    $saved->{$f} //= { original => $old };
    $saved->{$f}{installed} = $new;
    my $bak = "$f.pre-fh6-fanless.bak";
    copy($f, $bak) or die "backup $bak: $!\n" unless -e $bak;
    write_atomic($f, $after);
    print "    updated $f\n";
  }
  if (@changes) {
    write_atomic($journal, JSON::PP->new->canonical->pretty->encode($saved));
  } else {
    print "    LaunchOptions already up to date.\n";
  }
} else {
  exit 0 unless %$saved;
  for my $f (sort keys %$saved) {
    next unless -f $f;
    my $text = read_file($f);
    my $loc  = locate_launch_options($text);
    die "AppID 2483190 missing from $f during LaunchOptions restore.\n" unless $loc;
    my $old = $loc->[2];
    die "FH6 LaunchOptions changed since install in $f; restore refused to preserve your edits.\n"
      unless $old eq $saved->{$f}{installed};
    my $orig = $saved->{$f}{original};
    next if $orig eq $old;
    my $rep = encode_vdf($orig);
    $rep = qq{"LaunchOptions"\t\t$rep\n\t\t\t\t\t} if $loc->[0] == $loc->[1];
    my $next = $text;
    substr($next, $loc->[0], $loc->[1] - $loc->[0], $rep);
    push @changes, [$f, $text, $next];
  }
  for my $c (@changes) {
    write_atomic($c->[0], $c->[2]);
    print "    restored LaunchOptions in $c->[0]\n";
  }
  unlink $journal or warn "warning: could not remove $journal: $!\n";
}
