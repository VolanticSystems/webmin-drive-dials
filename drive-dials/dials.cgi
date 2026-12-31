#!/usr/bin/perl
# What a dial can show and the dials of the signed-in user, as JSON for the
# script on the Dashboard. POST layout=<JSON> saves that user's dials.

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './drive-dials-lib.pl'; ## no critic
our (%text, %in);
&ReadParse();
if ($ENV{'REQUEST_METHOD'} eq 'POST' && defined($in{'layout'}) &&
    length($in{'layout'}) < 100000 &&
    # another website cannot send this header along
    $ENV{'HTTP_X_REQUESTED_WITH'} eq 'XMLHttpRequest') {
	my $l = eval { JSON::PP->new->utf8->decode($in{'layout'}) };
	&save_dials($l) if ($l);
	}

my (@disks, @fs, $total, $free);
foreach my $s (&list_storages()) {
	my @dirs = map { $_->[0] } @{$s->{'mounts'}};
	push(@disks, { 'num' => $s->{'num'} + 0, 'size' => &storage_size($s),
		       'dirs' => \@dirs, &figures($s->{'total'}, $s->{'free'}) });
	foreach my $d (@dirs) {
		my $f = $s->{'fs'}->{$d};
		push(@fs, { 'dir' => $d, 'num' => $s->{'num'} + 0,
			    &figures($f->{'total'}, $f->{'free'}) });
		}
	$total += $s->{'total'};
	$free += $s->{'free'};
	}
my %words = map { /^dial_(.*)$/ ? ($1, $text{$_}) : () } keys %text;
utf8::decode($_) foreach (values %words);
print "Content-type: application/json; charset=utf-8\n";
print "Cache-Control: no-store\n\n";
print JSON::PP->new->canonical->ascii->encode(
	{ 'disks' => \@disks, 'fs' => \@fs, 'all' => { &figures($total, $free) },
	  'layout' => &get_dials(), 'standard' => &standard_dials(),
	  'text' => \%words });

# figures(total, free) -> percent used, and the same in words
sub figures
{
my ($t, $f) = @_;
my $used = $t - $f;
return ( 'percent' => $t ? int($used / $t * 100) : 0,
	 'text' => &text('disk_figures', &nice_size($used), &nice_size($t),
			 &nice_size($f)) );
}
