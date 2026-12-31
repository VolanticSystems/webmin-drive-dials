# drive-dials-lib.pl
# Shared functions of the Drive Dials module: which filesystems the Dashboard's
# disk total counts, the figures for this module's own panel, and the script
# that draws the dials.

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';

BEGIN { push(@INC, ".."); };
use WebminCore;
our (%text, %in, %config, $config_directory, $module_config_directory,
     $module_var_directory, $remote_user, $root_directory);
&init_config();
our %access = &get_module_acl();

# The other parts live next to this file, wherever it was loaded from.
{
my $here = __FILE__;
$here =~ s{[^/]*$}{};
$here = "./" if ($here eq "");
foreach my $part ("storage-lib.pl", "dials-lib.pl", "folders-lib.pl") {
	do $here.$part or die "$part: ".($@ || $!);
	}
}

# local_filesystems()
# Every local filesystem, as Webmin's Dashboard collects them, before any
# exclusion. Each has dir, device, type, total and free.
sub local_filesystems
{
&foreign_require("mount");
my (undef, undef, $disks, undef) = &mount::local_disk_space();
return @{$disks || []};
}

# can_exclude()
# True if this Webmin can leave filesystems out of the Dashboard total.
# Webmin 2.680 added that (webmin/webmin#2870).
sub can_exclude
{
&foreign_require("mount");
return defined(&mount::filter_dashboard_filesystems) ? 1 : 0;
}

# counted_filesystems()
# The filesystems the disk total counts. Webmin's own filter decides, so its
# settings mean the same here as on the Dashboard. An older Webmin has no such
# setting and counts everything. The list is empty if everything is excluded.
sub counted_filesystems
{
my @all = &local_filesystems();
return @all if (!&can_exclude());
return @{&mount::filter_dashboard_filesystems(\@all)};
}

# list_counted_disks()
# The counted filesystems for the Dashboard panel, with used and used_percent.
# Used is total minus free, the Dashboard's rule: blocks reserved for root are used.
sub list_counted_disks
{
my @rv;
foreach my $d (&counted_filesystems()) {
	next if (!$d->{'total'});
	my $used = $d->{'total'} - $d->{'free'};
	push(@rv, { 'dir'          => $d->{'dir'},
		    'device'       => $d->{'device'},
		    'type'         => $d->{'type'},
		    'total'        => $d->{'total'},
		    'free'         => $d->{'free'},
		    'used'         => $used,
		    'used_percent' => int($used / $d->{'total'} * 100) });
	}
return @rv;
}

# counted_totals(&disks)
# Returns (total, used, free, percent) summed across the given disks.
sub counted_totals
{
my ($disks) = @_;
my ($t, $u) = (0, 0);
foreach my $d (@$disks) {
	$t += $d->{'total'};
	$u += $d->{'used'};
	}
return (0, 0, 0, 0) if (!$t);
return ($t, $u, $t - $u, int($u / $t * 100));
}

# measure_nightly()
# Called by Webmin's scheduler.
sub measure_nightly
{
&start_measuring();
}

# can_set_counted()
# True if the user may change what the disk total counts. It is a setting of
# Disk and Network Filesystems.
sub can_set_counted
{
return 0 if (!&can_exclude() || !&foreign_available("mount"));
my %a = &get_module_acl(undef, "mount");
return $a{'noconfig'} ? 0 : 1;
}

# new_exclusions(old, &shown-dirs, &counted-dirs) -> value for Webmin's "Mount
# points to exclude from Dashboard" (tab separated). Entries for filesystems
# that were not on the form stay.
sub new_exclusions
{
my ($old, $shown, $counted) = @_;
my %shown = map { $_, 1 } @$shown;
my %counted = map { $_, 1 } @$counted;
my @rv;
foreach my $p (split(/[\t\r\n]+/, defined($old) ? $old : '')) {
	$p =~ s/^\s+|\s+$//g;
	next if ($p eq '');
	(my $n = $p) =~ s{(?<=.)/+$}{};
	push(@rv, $p) if (!$shown{$n});
	}
push(@rv, grep { !$counted{$_} } @$shown);
return join("\t", @rv);
}

# with_dials(text, script) -> the text of the theme's add-on file with our
# script in it, or without if script is undef. Whatever else is in the file
# stays. Nothing if our own part is damaged and cannot be found safely.
sub with_dials
{
my ($text, $script) = @_;
my ($b, $e) = ("/* BEGIN drive-dials */", "/* END drive-dials */");
$text = '' if (!defined($text));
my $i = index($text, $b);
if ($i >= 0) {
	my $j = index($text, $e, $i);
	return if ($j < 0);
	my $rest = substr($text, $j + length($e));
	$rest =~ s/^\n//;
	$text = substr($text, 0, $i).$rest;
	}
if (defined($script)) {
	$text .= "\n" if ($text ne '' && $text !~ /\n\z/);
	$text .= $script;
	}
return $text;
}

# install_dials(on) - put dials.js in Authentic Theme's add-on file, or take it
# out. No file of Webmin or the theme is changed. Does nothing without the theme.
sub install_dials
{
my ($on) = @_;
return 0 if (!-d "$root_directory/authentic-theme");
my $dir = "$config_directory/authentic-theme";
my $file = "$dir/scripts.js";
return 1 if (!$on && !-e $file);
# the theme makes this directory only when it is first used
&make_dir($dir, 0755) if (!-d $dir);
&lock_file($file);
my $old = -r $file ? &read_file_contents($file) : '';
my $new = &with_dials($old, $on ?
	&read_file_contents(&module_root_directory("drive-dials")."/dials.js") : undef);
if (defined($new) && $new ne $old) {
	if ($new =~ /\S/) {
		&write_file_contents($file, $new);
		&set_ownership_permissions(undef, undef, 0644, $file);
		}
	else {
		&unlink_file($file);
		}
	}
&unlock_file($file);
return defined($new) ? 1 : 0;
}

1;
