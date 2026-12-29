# disk-focus-lib.pl
# Shared helpers for the Primary Disk Usage module: which filesystems the
# Dashboard's disk dial counts, and the figures for this module's own panel.

BEGIN { push(@INC, ".."); };
use WebminCore;
&init_config();

# The drive helpers live next to this file, wherever it was loaded from.
{
my $here = __FILE__;
$here =~ s{[^/]*$}{};
$here = "./" if ($here eq "");
do $here."storage-lib.pl" or die "storage-lib.pl: ".($@ || $!);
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
# The filesystems the disk dial counts. Webmin's own filter decides, so its
# settings mean the same here as on the Dashboard. An older Webmin has no such
# setting and counts everything. The list is empty if everything is excluded.
sub counted_filesystems
{
my @all = &local_filesystems();
return @all if (!&can_exclude());
return @{&mount::filter_dashboard_filesystems(\@all)};
}

# list_focus_disks()
# The counted filesystems for the Dashboard panel, with used and used_percent.
# Used is total minus free, the dial's rule: blocks reserved for root are used.
sub list_focus_disks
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

# list_hdd_groups()
# Storage groups made of spinning drives (queue/rotational = 1), from
# storage-lib.pl's list_groups, each with its mounted filesystems summed:
# label (drive models), dirs, total, free, used, used_percent. Used = total -
# free, the dial's rule. Empty when there is no spinning drive. Excluded
# filesystems are included: this dial is there for the drives left out.
sub list_hdd_groups
{
my %bydir = map { $_->{'dir'}, $_ } &local_filesystems();
my @rv;
foreach my $g (disk_storage::list_groups()) {
	next if ($g->{'ssd'});
	my @dirs = grep { $bydir{$_} && $bydir{$_}->{'total'} }
		   map { $_->[0] } @{$g->{'mounts'}};
	next if (!@dirs);
	my ($t, $f) = (0, 0);
	foreach my $d (@dirs) {
		$t += $bydir{$d}->{'total'};
		$f += $bydir{$d}->{'free'};
		}
	my %models;
	$models{$_->{'model'}}++ foreach (@{$g->{'drives'}});
	my $label = join(" + ", map { ($models{$_} > 1 ? "$models{$_} &times; " : "").
				      &html_escape($_) } sort keys %models);
	push(@rv, { 'label' => $label, 'dirs' => \@dirs,
		    'total' => $t, 'free' => $f, 'used' => $t - $f,
		    'used_percent' => int(($t - $f) / $t * 100) });
	}
return @rv;
}

# focus_totals(&disks)
# Returns (total, used, free, percent) summed across the given disks.
sub focus_totals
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

1;
