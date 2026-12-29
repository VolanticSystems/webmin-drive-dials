# storage-lib.pl
# Which drives this machine has, which of them hold filesystems together, and
# at what RAID level. Reads /proc and /sys only (Linux) and makes no Webmin
# calls, so it has its own package and can be loaded from anywhere.

package disk_storage;
use strict;
use warnings;
no warnings 'redefine';	# may be loaded more than once in one process

# base_disks(kernel-name) -> list of whole-disk kernel names under a block
# device, walking device-mapper/md slaves and partitions down to the drives.
sub base_disks
{
my ($k, $seen) = @_;
$seen ||= {};
return () if ($seen->{$k}++);
my $sys = "/sys/class/block/$k";
return () if (!-e $sys);
my @slaves;
if (opendir(my $dh, "$sys/slaves")) {
	@slaves = grep { !/^\./ } readdir($dh);
	closedir($dh);
	}
if (@slaves) {
	return map { base_disks($_, $seen) } @slaves;
	}
if (-e "$sys/partition") {
	my $real = readlink($sys) || '';
	$real =~ s{/[^/]+$}{};
	my ($parent) = $real =~ m{/([^/]+)$};
	return $parent ? base_disks($parent, $seen) : ();
	}
return ($k);
}

# device_kname(/dev/path) -> kernel name (dm-0, nvme0n1p2, md0 ...)
sub device_kname
{
my ($dev) = @_;
return undef if (!$dev || $dev !~ m{^/dev/});
my $real = $dev;
for (1 .. 10) {
	my $l = readlink($real);
	last if (!defined($l));
	$real = $l =~ m{^/} ? $l : do { (my $d = $real) =~ s{/[^/]+$}{}; "$d/$l" };
	}
$real =~ s{.*/}{};
return -e "/sys/class/block/$real" ? $real : undef;
}

# mounts() -> list of [ dir, device ] for real block-device mounts. A device
# mounted twice (a bind mount of a directory on /data, say) is listed
# once, at its first mount point, as Webmin's own disk totals do.
sub mounts
{
my (@rv, %seen);
open(my $fh, '<', '/proc/mounts') || return ();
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

# raid_levels(kernel-name) -> md RAID levels found under a block device
sub raid_levels
{
my ($k, $seen) = @_;
$seen ||= {};
return () if ($seen->{$k}++);
my $sys = "/sys/class/block/$k";
my @rv;
my $lvl = read1("$sys/md/level");
push(@rv, $lvl) if ($lvl);
if (opendir(my $dh, "$sys/slaves")) {
	push(@rv, raid_levels($_, $seen)) foreach (grep { !/^\./ } readdir($dh));
	closedir($dh);
	}
return @rv;
}

# list_groups() -> drives that hold filesystems together, merged into one
# entry each, because half of a striped or mirrored set means nothing.
# Each: names [..], drives [..], ssd (1 if all SSD), mounts [ [dir, raid] ]
sub list_groups
{
my @drives = list_drives();
my %drv = map { $_->{'name'}, $_ } @drives;
my %parent = map { $_, $_ } keys %drv;
my $find;
$find = sub { my $x = shift;
	      $parent{$x} = $find->($parent{$x}) if ($parent{$x} ne $x);
	      return $parent{$x}; };
my @mnt;
foreach my $m (mounts()) {
	my $k = device_kname($m->[1]) || next;
	my %u = map { $_, 1 } grep { $drv{$_} } base_disks($k);
	my @b = sort keys %u;
	next if (!@b);
	$parent{$find->($_)} = $find->($b[0]) foreach (@b);
	my %lv = map { $_, 1 } raid_levels($k);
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

sub read1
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
opendir(my $dh, '/sys/block') || return ();
foreach my $d (sort readdir($dh)) {
	next if ($d =~ /^(\.|loop|ram|zram|sr|fd|dm-|md)/);
	next if (!-e "/sys/block/$d/device");
	$drv{$d} = { 'name'  => $d,
		     'model' => read1("/sys/block/$d/device/model") ||
				read1("/sys/block/$d/device/name") || 'disk',
		     'bytes' => (read1("/sys/block/$d/size") || 0) * 512,
		     'ssd'   => read1("/sys/block/$d/queue/rotational") eq '0'
				? 1 : 0,
		     'mounts' => [ ] };
	}
closedir($dh);
foreach my $m (mounts()) {
	my $k = device_kname($m->[1]) || next;
	my %u = map { $_, 1 } base_disks($k);
	foreach my $b (sort keys %u) {
		push(@{$drv{$b}->{'mounts'}}, $m->[0]) if ($drv{$b});
		}
	}
return map { $drv{$_} } sort keys %drv;
}

# nice(bytes) -> size as printed on a drive's label (powers of 1000)
sub nice
{
my ($b) = @_;
my @u = ('B', 'KB', 'MB', 'GB', 'TB', 'PB');
my $i = 0;
while ($b >= 1000 && $i < $#u) { $b /= 1000; $i++; }
return sprintf($b >= 100 || $i == 0 ? "%d %s" : "%.1f %s", $b, $u[$i]);
}

1;
