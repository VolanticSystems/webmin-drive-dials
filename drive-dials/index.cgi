#!/usr/bin/perl
# The page behind a disk dial: one storage ("Disk 1"), how full it is, what is
# on it and who is using it. ?disk=N picks it; without it, Disk 1. A click on
# the theme's own disk dial also lands here, through the disk-usage module.

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
no warnings 'once';
require './drive-dials-lib.pl'; ## no critic
our (%text, %in, %access);
&ReadParse();

my @all = &list_storages();
my ($s) = grep { $_->{'num'} eq $in{'disk'} } @all;
my $missing = $in{'disk'} ne '' && !$s;
$s ||= $all[0];
my %names = &disk_names();

&ui_print_header(undef, $s ? &disk_title($s) : $text{'index_title'}, "", undef, 0, 1);

# Back to the Dashboard the dial was clicked on (Virtualmin's, if installed)
my $dash = &foreign_available("virtual-server") ? "/sysinfo.cgi?mod=virtual-server"
						 : "/sysinfo.cgi";
# Full addresses in links: after Back, Authentic Theme changes the address some
# seconds before the page, and a short link then goes to the wrong place.
my $prefix = &get_webprefix();
print "<p><a class='btn btn-default' href='$prefix$dash'>&larr; ",
      "$text{'index_back'}</a></p>\n";
if ($s && &can_set_counted()) {
	print "<p><a class='btn btn-default' style='font-size:16px' ",
	      "href='$prefix/drive-dials/count.cgi?disk=$s->{'num'}'>",
	      "$text{'index_count'}</a></p>\n";
	}
print "<p>$text{'index_missing'}</p>\n" if ($missing);
if (!$s) {
	print "<p>$text{'index_none'}</p>\n";
	&ui_print_footer($dash, $text{'index_return'});
	exit;
	}

# The drives, and how full they are
print "<p>", ($names{$s->{'num'}} ? &text('disk_n', $s->{'num'}).": " : ""),
      &html_escape(&drive_names($s)), "</p>\n";
print &usage_bar($s->{'used_percent'});
print "<p>", &text('index_full', $s->{'used_percent'}, &nice_size($s->{'used'}),
		   &nice_size($s->{'total'}), &nice_size($s->{'free'})), "</p>\n";

# Its filesystems
my $fs = $s->{'fs'};
print &ui_subheading($text{'index_where'});
print &ui_columns_start([ $text{'col_mount'}, $text{'col_layout'}, $text{'col_type'},
			  $text{'col_used'}, $text{'col_free'}, $text{'col_total'},
			  $text{'col_percent'} ]);
foreach my $m (@{$s->{'mounts'}}) {
	my $f = $fs->{$m->[0]};
	my $used = $f->{'total'} - $f->{'free'};
	print &ui_columns_row([
		"<tt>".&html_escape($m->[0])."</tt>",
		$m->[1] ? &raid_label($m->[1]) :
			@{$s->{'drives'}} == 1 ? $text{'index_single'} : '',
		&html_escape($f->{'type'}), &nice_size($used),
		&nice_size($f->{'free'}), &nice_size($f->{'total'}),
		&percent_label(int($used / $f->{'total'} * 100)) ]);
	}
print &ui_columns_end();

# Its largest folders
if ($access{'folders'}) {
	print &ui_subheading($text{'index_what'});
	print "<p>$text{'index_click'}</p>\n";
	foreach my $m (@{$s->{'mounts'}}) {
		print &folder_table($s, $m->[0], $m->[0], 10);
		}
	print &measure_form($s, $s->{'mounts'}->[0]->[0], '');
	}

# Its largest users
print &ui_subheading($text{'index_who'});
my $shown = 0;
my %here = map { $_->[0], 1 } @{$s->{'mounts'}};
if (&foreign_available("quota")) {
	&foreign_require("quota");
	foreach my $d (sort keys %here) {
		# -1 when the filesystem has no quotas
		my $n = eval { &quota::filesystem_users($d) } || 0;
		next if ($n <= 0);
		my @u = map { [ $quota::user{$_,'user'},
				$quota::user{$_,'ublocks'} * 1024 ] } (0 .. $n - 1);
		&largest_table(&text('index_users', "<tt>".&html_escape($d)."</tt>"),
			       $text{'col_user'}, \@u, $fs->{$d}->{'total'});
		print "<p>", &ui_link("$prefix/quota/list_users.cgi?dir=".&urlize($d),
			&text('index_quota', &html_escape($d))), "</p>\n";
		$shown++;
		}
	}
if (&foreign_available("virtual-server")) {
	&foreign_require("virtual-server");
	# Domains are home directories, so they belong to the disk that holds those
	my $home = $virtual_server::home_base || '/home';
	my ($hm) = sort { length($b) <=> length($a) }
		   grep { $_ eq '/' || $home eq $_ || index($home, "$_/") == 0 } keys %$fs;
	if ($hm && $here{$hm}) {
		my $bs = &virtual_server::quota_bsize("home");
		my @d;
		foreach my $dom (grep { !$_->{'parent'} } &virtual_server::list_domains()) {
			my ($q) = eval { &virtual_server::get_domain_quota($dom) };
			push(@d, [ $dom->{'dom'}, $q * $bs ]) if ($q);
			}
		if (@d) {
			&largest_table($text{'index_domains'}, $text{'col_domain'},
				       \@d, $fs->{$hm}->{'total'});
			$shown++;
			}
		}
	}
print "<p>$text{'index_noquota'}</p>\n" if (!$shown);

&ui_print_footer($dash, $text{'index_return'});

# largest_table(heading, name of the first column, &[ name, bytes ], total)
# Print the ten largest, with their share of the filesystem.
sub largest_table
{
my ($heading, $first, $rows, $total) = @_;
my @rows = sort { $b->[1] <=> $a->[1] } @$rows;
splice(@rows, 10) if (@rows > 10);
print "<h4>$heading</h4>\n";
print &ui_columns_start([ $first, $text{'col_used'}, $text{'col_share'} ]);
foreach my $r (@rows) {
	print &ui_columns_row([ &html_escape($r->[0]), &nice_size($r->[1]),
				sprintf("%.1f%%", $r->[1] * 100 / $total) ]);
	}
print &ui_columns_end();
}

# raid_label(level) -> the level, with what it means if that matters here
sub raid_label
{
my ($level) = @_;
my $why = $text{'raid_'.lc($level)};
return &html_escape($level).($why ? " ($why)" : "");
}

# percent_label(percent) -> HTML, in colour when it is getting full
sub percent_label
{
my ($pc) = @_;
return "$pc%" if ($pc < 75);
return "<span style='color:".($pc >= 90 ? "#c00" : "#c70")."'><b>$pc%</b></span>";
}

# usage_bar(percent) -> HTML
sub usage_bar
{
my ($pc) = @_;
my $col = $pc >= 90 ? '#c00' : $pc >= 75 ? '#c70' : '#3a7';
return "<div style='max-width:40em;height:22px;background:#ddd;border-radius:3px'>".
       "<div style='width:$pc%;height:22px;background:$col;border-radius:3px'></div></div>\n";
}
