#!/usr/bin/perl
# test-storage-groups.pl - drive grouping, RAID labels and bind mounts of
# storage-lib.pl, against our server's known drives, lsblk and /proc/mounts.
# Read-only. DF_DIR or the first argument tests another copy of the module.
use strict;
use warnings;
my $dir = $ARGV[0] || $ENV{'DF_DIR'} || '/usr/libexec/webmin/disk-focus';
do "$dir/storage-lib.pl" or die "load: $@ $!";

my $fail = 0;
sub check { my ($ok, $label) = @_; print(($ok ? "PASS" : "FAIL"), "  $label\n"); $fail++ if (!$ok); }

print "Drives found:\n";
foreach my $d (disk_storage::list_drives()) {
	printf "  %-8s %-28s %8s %s  on: %s\n", $d->{'name'}, $d->{'model'},
		disk_storage::nice($d->{'bytes'}), $d->{'ssd'} ? 'SSD' : 'HDD',
		join(', ', @{$d->{'mounts'}}) || '-';
	}

# The same drives, sizes and SSD/HDD as lsblk reports.
my $ls = join(" ", sort map { my @f = split; "$f[0]:$f[1]:$f[2]" }
	grep { !/^(loop|zram|sr)/ } split(/\n/, `lsblk -dbno NAME,SIZE,ROTA`));
my $us = join(" ", sort map { "$_->{'name'}:$_->{'bytes'}:".($_->{'ssd'} ? 0 : 1) } disk_storage::list_drives());
check($us eq $ls, "drives, sizes and SSD/HDD equal lsblk");
print "Storage groups:\n";
my @g = disk_storage::list_groups();
foreach my $e (@g) {
	printf "  %-20s %s  on: %s\n", join(' + ', @{$e->{'names'}}), $e->{'ssd'} ? 'SSD' : 'HDD',
		join(', ', map { $_->[0].($_->[1] ? " ($_->[1])" : '') } @{$e->{'mounts'}}) || '-';
	}
my ($nv) = grep { "@{$_->{'names'}}" eq 'nvme0n1 nvme1n1' } @g;
my ($sd) = grep { "@{$_->{'names'}}" eq 'sda' } @g;
check(@g == 2 && $nv && $sd, "two storage groups: the NVMe pair as one, sda alone");
check($nv && (grep { $_->[0] eq '/' && $_->[1] eq 'RAID0' } @{$nv->{'mounts'}})
	  && (grep { $_->[0] eq '/boot' && $_->[1] eq 'RAID1' } @{$nv->{'mounts'}}),
      "NVMe group labels / as RAID0 and /boot as RAID1");
# Bind mounts: every later mount of an already-mounted device.
my (%seendev, @bind);
if (open(my $pm, '<', '/proc/mounts')) {
	while (my $l = <$pm>) {
		my ($dev, $dir) = split(/\s+/, $l);
		next if ($dev !~ m{^/dev/});
		push(@bind, $dir) if ($seendev{$dev}++);
		}
	close($pm);
	}
check(@bind > 0, "this box has a bind mount to test with (".scalar(@bind)." found)");
check($sd && @{$sd->{'mounts'}} == 1 && $sd->{'mounts'}[0][0] eq '/data',
      "sda shows /data once; its bind mount is not listed");
print $fail ? "$fail FAILED\n" : "all passed\n";
exit($fail ? 1 : 0);
