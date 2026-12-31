# storage-lib.pl
# Which drives this machine has, which of them hold filesystems together, and
# at what RAID level. Reads /proc and /sys only (Linux) and makes no Webmin
# calls. Loaded by drive-dials-lib.pl.

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';

# The tests point these at a made-up machine
our $sys_dir ||= '/sys';
our $proc_dir ||= '/proc';

# base_disks(kernel-name) -> list of whole-disk kernel names under a block
# device, walking device-mapper/md slaves and partitions down to the drives.
sub base_disks
{
my ($k, $seen) = @_;
$seen ||= {};
return () if ($seen->{$k}++);
my $sys = "$sys_dir/class/block/$k";
return () if (!-e $sys);
my @slaves;
if (opendir(my $dh, "$sys/slaves")) {
	@slaves = grep { !/^\./ } readdir($dh);
	closedir($dh);
	}
if (@slaves) {
	return map { &base_disks($_, $seen) } @slaves;
	}
if (-e "$sys/partition") {
	my $real = readlink($sys) || '';
	$real =~ s{/[^/]+$}{};
	my ($parent) = $real =~ m{/([^/]+)$};
	return $parent ? &base_disks($parent, $seen) : ();
	}
return ($k);
}

# device_kname(/dev/path) -> kernel name (dm-0, nvme0n1p2, md0 ...)
sub device_kname
{
my ($dev) = @_;
return if (!$dev || $dev !~ m{^/dev/});
my $real = $dev;
for (1 .. 10) {
	my $l = readlink($real);
	last if (!defined($l));
	$real = $l =~ m{^/} ? $l : do { (my $d = $real) =~ s{/[^/]+$}{}; "$d/$l" };
	}
$real =~ s{.*/}{};
return if (!-e "$sys_dir/class/block/$real");
return $real;
}

# list_device_mounts() -> list of [ dir, device ] for real block-device mounts. A device
# mounted twice (a bind mount of a directory on /data, say) is listed
# once, at its first mount point, as Webmin's own disk totals do.
sub list_device_mounts
{
my (@rv, %seen);
open(my $fh, '<', "$proc_dir/mounts") || return ();
while (my $l = <$fh>) {
	my ($dev, $dir) = split(/\s+/, $l);
	next if ($dev !~ m{^/dev/});
	next if ($seen{$dev}++);
	$dir =~ s/\\040/ /g;
	push(@rv, [ $dir, $dev ]);
	}
close($fh);
return @rv;
}

# btrfs_members(kernel-name) -> every device of the btrfs filesystem this one
# belongs to, or just itself. /proc/mounts names only one of them.
sub btrfs_members
{
my ($k) = @_;
if (opendir(my $dh, "$sys_dir/fs/btrfs")) {
	foreach my $u (grep { !/^\./ } readdir($dh)) {
		opendir(my $dd, "$sys_dir/fs/btrfs/$u/devices") || next;
		my @d = grep { !/^\./ } readdir($dd);
		closedir($dd);
		next if (!grep { $_ eq $k } @d);
		@d = sort @d;
		return @d;
		}
	closedir($dh);
	}
return ($k);
}

# raid_levels(kernel-name) -> md RAID levels found under a block device
sub raid_levels
{
my ($k, $seen) = @_;
$seen ||= {};
return () if ($seen->{$k}++);
my $sys = "$sys_dir/class/block/$k";
my @rv;
my $lvl = &read_sys_line("$sys/md/level");
push(@rv, $lvl) if ($lvl);
if (opendir(my $dh, "$sys/slaves")) {
	push(@rv, &raid_levels($_, $seen)) foreach (grep { !/^\./ } readdir($dh));
	closedir($dh);
	}
return @rv;
}

# list_drive_groups() -> drives that hold filesystems together, merged into one
# entry each, because half of a striped or mirrored set means nothing.
# Each: names [..], drives [..], ssd (1 if all SSD), mounts [ [dir, raid] ]
sub list_drive_groups
{
my @drives = &list_drives();
my %drv = map { $_->{'name'}, $_ } @drives;
my %parent = map { $_, $_ } keys %drv;
my $find;
$find = sub { my $x = shift;
	      $parent{$x} = $find->($parent{$x}) if ($parent{$x} ne $x);
	      return $parent{$x}; };
my @mnt;
foreach my $m (&list_device_mounts()) {
	my $k = &device_kname($m->[1]) || next;
	my %u = map { $_, 1 } grep { $drv{$_} } map { &base_disks($_) } &btrfs_members($k);
	my @b = sort keys %u;
	next if (!@b);
	$parent{$find->($_)} = $find->($b[0]) foreach (@b);
	my %lv = map { $_, 1 } &raid_levels($k);
	push(@mnt, [ $m->[0], $b[0], join('+', map { uc($_) } sort keys %lv) ]);
	}
my %grp;
foreach my $n (sort keys %drv) {
	push(@{$grp{$find->($n)}->{'drives'}}, $drv{$n});
	}
foreach my $m (@mnt) {
	push(@{$grp{$find->($m->[1])}->{'mounts'}}, [ $m->[0], $m->[2] ]);
	}
my @rv;
foreach my $g (sort keys %grp) {
	my $e = $grp{$g};
	$e->{'names'} = [ map { $_->{'name'} } @{$e->{'drives'}} ];
	$e->{'ssd'} = (grep { !$_->{'ssd'} } @{$e->{'drives'}}) ? 0 : 1;
	$e->{'mounts'} ||= [ ];
	push(@rv, $e);
	}
return @rv;
}

sub read_sys_line
{
my ($f) = @_;
open(my $fh, '<', $f) || return '';
my $v = <$fh>;
close($fh);
$v = '' if (!defined($v));
$v =~ s/^\s+|\s+$//g;
return $v;
}

# list_drives() -> list of hashes: name, model, bytes, ssd (1/0), mounts [dirs]
sub list_drives
{
my %drv;
opendir(my $dh, "$sys_dir/block") || return ();
foreach my $d (sort readdir($dh)) {
	next if ($d =~ /^(\.|loop|ram|zram|sr|fd|dm-|md|nvme\d+c\d+n)/);
	next if (!-e "$sys_dir/block/$d/device");
	$drv{$d} = { 'name'  => $d,
		     'model' => &read_sys_line("$sys_dir/block/$d/device/model") ||
				&read_sys_line("$sys_dir/block/$d/device/name") || 'disk',
		     'bytes' => (&read_sys_line("$sys_dir/block/$d/size") || 0) * 512,
		     'ssd'   => &read_sys_line("$sys_dir/block/$d/queue/rotational") eq '0'
				? 1 : 0,
		     'mounts' => [ ] };
	}
closedir($dh);
foreach my $m (&list_device_mounts()) {
	my $k = &device_kname($m->[1]) || next;
	my %u = map { $_, 1 } map { &base_disks($_) } &btrfs_members($k);
	foreach my $b (sort keys %u) {
		push(@{$drv{$b}->{'mounts'}}, $m->[0]) if ($drv{$b});
		}
	}
return map { $drv{$_} } sort keys %drv;
}

# drive_size(bytes) -> size as printed on a drive's label (powers of 1000)
sub drive_size
{
my ($b) = @_;
my @u = ('B', 'KB', 'MB', 'GB', 'TB', 'PB');
my $i = 0;
while ($b >= 1000 && $i < $#u) { $b /= 1000; $i++; }
return sprintf($b >= 100 || $i == 0 ? "%d %s" : "%.1f %s", $b, $u[$i]);
}

1;
