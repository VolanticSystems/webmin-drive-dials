#!/usr/bin/perl
# Choose which filesystems the "Local disk space" total on the Dashboard counts.
# The choice is kept in Webmin's own setting, "Mount points to exclude from
# Dashboard" of Disk and Network Filesystems (Webmin 2.680).

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
no warnings 'once';
require './drive-dials-lib.pl'; ## no critic
our (%text, %in, $config_directory);
&ReadParse();
&error_setup($text{'count_err'});
&can_exclude() || &error($text{'count_eversion'});
&can_set_counted() || &error($text{'count_eaccess'});
my $from = $in{'disk'} =~ /^(\d+)$/ ? $1 : '';	# the page to go back to

my @all = &local_filesystems();
my %on = map { $_->{'dir'}, 1 } &counted_filesystems();

# A type or a regular expression in Webmin's settings can leave one out too.
# That is not ours to change: try the filter without the list of mount points.
my %other;
{
local $mount::config{'sysinfo_exclude_mounts'} = '';
my %left = map { $_->{'dir'}, 1 } @{&mount::filter_dashboard_filesystems(\@all)};
%other = map { $_->{'dir'}, 1 } grep { !$left{$_->{'dir'}} } @all;
}

# Authentic Theme opens plain links with POST too, so the form says it is one
if ($ENV{'REQUEST_METHOD'} eq 'POST' && $in{'apply'}) {
	my $back = "/drive-dials/index.cgi?disk=$from";
	if ($in{'leave'}) {
		&redirect($back);
		exit;
		}
	my @shown = grep { !$other{$_} } map { $_->{'dir'} } @all;
	my %known = map { $_, 1 } @shown;
	my @count = grep { $known{$_} } split(/\0/, $in{'count'});
	@count || &error($text{'count_enone'});
	&lock_file("$config_directory/mount/config");
	my %mconfig = &foreign_config("mount");
	$mconfig{'sysinfo_exclude_mounts'} =
		&new_exclusions($mconfig{'sysinfo_exclude_mounts'}, \@shown, \@count);
	&save_module_config(\%mconfig, "mount");
	&unlock_file("$config_directory/mount/config");
	&webmin_log("count", undef, join(' ', @count));
	&redirect($in{'back'} ? $back : "/drive-dials/count.cgi?saved=1&disk=$from");
	exit;
	}

&ui_print_header(undef, $text{'count_title'}, "", undef, 0, 1);
print "<p>$text{'count_saved'}</p>\n" if ($in{'saved'});
print "<p>$text{'count_desc'}</p>\n";
print &ui_form_start(&get_webprefix()."/drive-dials/count.cgi", "post");
print &ui_hidden("apply", 1);
print &ui_hidden("disk", $from);
print &ui_columns_start([ $text{'count_count'}, $text{'col_disk'}, $text{'col_mount'},
			  $text{'col_used'}, $text{'col_free'}, $text{'col_total'},
			  $text{'col_percent'} ]);
my %bydir = map { $_->{'dir'}, $_ } @all;
my %seen;
# Every disk, then whatever is on none of them
foreach my $s (&list_storages(), { 'mounts' => [ map { [ $_->{'dir'} ] } @all ] }) {
	foreach my $m (@{$s->{'mounts'}}) {
		my $d = $m->[0];
		next if ($seen{$d}++);
		my $f = $bydir{$d};
		my $used = $f->{'total'} - $f->{'free'};
		print &ui_columns_row([
			$other{$d} ? $text{'count_other'}
				   : &ui_checkbox("count", &html_escape($d), "", $on{$d}),
			$s->{'num'} ? &text('disk_n', $s->{'num'}).": ".
				      &html_escape(&drive_names($s)) : "",
			"<tt>".&html_escape($d)."</tt>",
			&nice_size($used), &nice_size($f->{'free'}),
			&nice_size($f->{'total'}),
			($f->{'total'} ? int($used / $f->{'total'} * 100) : 0)."%" ]);
		}
	}
print &ui_columns_end();
print &ui_form_end([ [ undef, $text{'save'} ],
		     [ "back", $text{'count_back'} ],
		     [ "leave", $text{'count_leave'} ] ]);
&ui_print_footer();
