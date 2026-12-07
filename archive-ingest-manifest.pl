#!/usr/bin/env perl
use strict;
use warnings;
use Digest::SHA ();
use Encode qw(decode FB_CROAK);
use File::Find qw(find);
use Fcntl qw(O_RDONLY O_NOFOLLOW O_NONBLOCK S_ISREG);
use JSON::PP ();

my $json = JSON::PP->new->utf8->canonical->pretty;
binmode STDOUT, ':raw';

sub read_manifest {
    my ($file) = @_;
    open my $fh, '<:raw', $file or die "Cannot read manifest: $!\n";
    local $/;
    my $doc = $json->decode(<$fh> // '');
    die "Expected a version 1 manifest\n" unless ref $doc eq 'HASH'
        && !ref $doc->{version} && ($doc->{version} // '') eq '1'
        && ref $doc->{files} eq 'HASH';
    for my $path (keys %{ $doc->{files} }) {
        die "Invalid manifest path\n" if !length($path) || $path =~ /\0/ || grep { $_ eq '' || $_ eq '.' || $_ eq '..' } split m{/}, $path, -1;
        my $hash = $doc->{files}{$path};
        die "Invalid SHA-256 digest\n" unless defined $hash && !ref $hash && $hash =~ /\A[0-9a-f]{64}\z/;
    }
    return $doc->{files};
}

sub snapshot {
    my ($root) = @_;
    $root =~ s{/+\z}{} unless $root =~ m{\A/+\z};
    die "Root must be a directory, not a symlink\n" if -l $root || !-d $root;
    my %files;
    local $SIG{__WARN__} = sub { die @_ };
    find({ no_chdir => 1, wanted => sub {
        my $full = $File::Find::name;
        my @before = lstat $full or die "Cannot stat input: $!\n";
        return unless S_ISREG($before[2]);
        sysopen my $fh, $full, O_RDONLY | O_NOFOLLOW | O_NONBLOCK or die "Cannot open input: $!\n";
        binmode $fh, ':raw';
        my @opened = stat $fh;
        die "Input was replaced during snapshot\n" unless @opened && S_ISREG($opened[2])
            && $opened[0] == $before[0] && $opened[1] == $before[1];
        my $hash = Digest::SHA->new(256)->addfile($fh)->hexdigest;
        my @after = stat $fh;
        die "Input changed during snapshot\n" unless @after && !grep { $before[$_] != $after[$_] } (7,9,10);
        close $fh or die "Cannot close input: $!\n";
        my $prefix = $root =~ m{/\z} ? $root : "$root/";
        die "Unexpected input path\n" unless index($full, $prefix) == 0;
        my $rel = substr($full, length($prefix));
        $files{decode('UTF-8', $rel, FB_CROAK)} = $hash;
    }}, $root);
    return {version => 1, files => \%files};
}

sub compare {
    my ($before, $after) = @_;
    my (@changed, @missing, @added, @moved, @ambiguous, %old_idx, %new_idx, %handled);
    for my $key (sort keys %$before) {
        if (exists $after->{$key}) {
            push @changed, {path => $key, before => $before->{$key}, after => $after->{$key}}
                if $before->{$key} ne $after->{$key};
        }
        push @{ $old_idx{$before->{$key}} }, $key;
    }
    push @{ $new_idx{$after->{$_}} }, $_ for sort keys %$after;
    for my $hash (sort keys %old_idx) {
        next unless exists $new_idx{$hash};
        my @from = grep { !exists $after->{$_} } @{ $old_idx{$hash} };
        my @to = grep { !exists $before->{$_} } @{ $new_idx{$hash} };
        next unless @from && @to;
        if (@{ $old_idx{$hash} } == 1 && @{ $new_idx{$hash} } == 1) {
            push @moved, {from => $from[0], to => $to[0], sha256 => $hash};
        } else {
            push @ambiguous, {removed => \@from, appeared => \@to, sha256 => $hash};
        }
        $handled{$_} = 1 for @from, @to;
    }
    @missing = grep {!exists $after->{$_} && !$handled{$_}} sort keys %$before;
    @added = grep {!exists $before->{$_} && !$handled{$_}} sort keys %$after;
    return {changed=>\@changed, missing=>\@missing, added=>\@added, moved=>\@moved, ambiguous=>\@ambiguous};
}

my $status = eval {
    if (@ARGV == 2 && $ARGV[0] eq 'snapshot') {
        print $json->encode(snapshot($ARGV[1])) or die "Output failed: $!\n";
        0;
    } elsif (@ARGV == 3 && $ARGV[0] eq 'compare') {
        my $result = compare(read_manifest($ARGV[1]), read_manifest($ARGV[2]));
        print $json->encode($result) or die "Output failed: $!\n";
        scalar(grep { @$_ } values %$result) ? 1 : 0;
    } else {
        die "Usage: perl archive-ingest-manifest.pl snapshot DIRECTORY | compare BEFORE.json AFTER.json\n";
    }
};
if ($@) { print STDERR $@; exit 2; }
close STDOUT or exit 2;
exit $status;
