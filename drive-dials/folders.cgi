#!/usr/bin/perl
# One folder of a disk, measured earlier: what is in it, largest first. Click a
# folder to go into it.

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './drive-dials-lib.pl'; ## no critic
our (%text, %in, %access);
&ReadParse();
&error_setup($text{'folders_err'});
$access{'folders'} || &error($text{'folders_eaccess'});

my ($s) = grep { $_->{'num'} eq $in{'disk'} } &list_storages();
$s || &error($text{'index_missing'});
my ($m) = grep { $_->[0] eq $in{'mount'} } @{$s->{'mounts'}};
$m || &error($text{'folders_emount'});
my $mount = $m->[0];
my $path = $in{'path'} ne '' ? $in{'path'} : $mount;

# Authentic Theme opens plain links with POST too, so the form says it is one
if ($ENV{'REQUEST_METHOD'} eq 'POST' && $in{'apply'}) {
	if ($in{'now'}) {
		&start_measuring();
		}
	else {
		(my $time = $in{'nightly'}) =~ s/\s+//g;
		$time eq '' || $time =~ /^([01]?\d|2[0-3]):[0-5]\d$/ ||
			&error($text{'folders_etime'});
		&set_nightly($time);
		}
	&redirect("/drive-dials/folders.cgi?disk=$s->{'num'}&mount=".&urlize($mount).
		  "&path=".&urlize($path));
	exit;
	}

my $disk = "/drive-dials/index.cgi?disk=$s->{'num'}";
&ui_print_header(undef, &disk_title($s), "", undef, 0, 1);
print "<p><a class='btn btn-default' href='", &get_webprefix(), "$disk'>&larr; ",
      "$text{'folders_back'}</a></p>\n";
print &folder_table($s, $mount, $path);
print &measure_form($s, $mount, $path);
&ui_print_footer($disk, $text{'folders_return'});
