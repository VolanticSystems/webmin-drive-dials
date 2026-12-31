#!/usr/bin/perl
# Which disks are found on made-up machines: a small /sys and /proc is built
# for each.
use strict;
use warnings;
no warnings 'once';
use Test::More;
use Cwd qw(abs_path);
use File::Basename qw(dirname);
use File::Temp qw(tempdir);
use File::Path qw(make_path);

my $dir = abs_path(dirname(__FILE__)."/..") or die "module directory: $!";

# Only the functions, without a Webmin installation
do "$dir/storage-lib.pl" or die "storage-lib.pl: ".($@ || $!);
do "$dir/dials-lib.pl" or die "dials-lib.pl: ".($@ || $!);
{ no warnings 'redefine'; *main::fs_uuids = sub { return (); }; }
sub put { my ($p, $v) = @_; make_path(dirname($p)); open(my $f, '>', $p) or die "$p $!"; print $f $v; close($f); }

# check(what, got, wanted)
sub check { my ($what, $got, $want) = @_; return is($got, $want, $what); }

# machine(disk => [partitions], ...) -> root of the made-up /sys and /proc
sub machine
{
my ($disks, $mounts, %o) = @_;
my $r = tempdir(CLEANUP => 1);
make_path("$r/sys/class/block", "$r/sys/block", "$r/proc");
foreach my $d (sort keys %$disks) {
	put("$r/sys/devices/$d/size", 2 * 10**9);
	put("$r/sys/devices/$d/device/model", "MODEL $d");
	put("$r/sys/devices/$d/queue/rotational", $o{'spin'} ? 1 : 0);
	symlink("../devices/$d", "$r/sys/block/$d");
	symlink("../../devices/$d", "$r/sys/class/block/$d");
	foreach my $p (@{$disks->{$d}}) {
		put("$r/sys/devices/$d/$p/partition", 1);
		symlink("../../devices/$d/$p", "$r/sys/class/block/$p");
		}
	}
foreach my $m (sort keys %{$o{'made'} || {}}) {	# md and dm devices
	make_path("$r/sys/class/block/$m/slaves/$_") foreach (@{$o{'made'}->{$m}});
	put("$r/sys/class/block/$m/md/level", $o{'level'}) if ($m =~ /^md/);
	}
make_path(map { "$r/sys/fs/btrfs/uuid1/devices/$_" } @{$o{'btrfs'}}) if ($o{'btrfs'});
put("$r/proc/mounts", join('', map { "$_->[1] $_->[0] $_->[2] rw 0 0\n" } @$mounts));
no warnings 'once';
our ($sys_dir, $proc_dir) = ("$r/sys", "$r/proc");
my @fs = map { { dir => $_->[0], device => $_->[1], type => $_->[2], total => 1000, free => 600 } }
	 grep { $_->[2] !~ /^(proc|overlay)$/ } @$mounts;
my @s = group_storages(\@fs, [ list_drive_groups() ], { map { $_->[0], $_->[1] } list_device_mounts() });
my %saved;
number_storages(\%saved, \@s);
return join(' | ', map { "$_->{num}: ".join('+', @{$_->{names}})." on ".join(',', map { $_->[0].($_->[1] ? "($_->[1])" : '') } @{$_->{mounts}})." $_->{used_percent}%" }
		   sort { $a->{num} <=> $b->{num} } @s);
}

check("one virtual disk", machine({ vda => ['vda1'] }, [ ['/', '/dev/vda1', 'ext4'] ]), "1: vda on / 40%");
check("virtual disk reported as spinning is the same", machine({ vda => ['vda1'] }, [ ['/', '/dev/vda1', 'ext4'] ], spin => 1), "1: vda on / 40%");
check("three disks, system disk last in the alphabet",
   machine({ sda => ['sda1'], sdb => ['sdb1'], sdc => ['sdc1','sdc2'] }, [ ['/', '/dev/sdc1', 'xfs'], ['/boot', '/dev/sdc2', 'ext4'], ['/a', '/dev/sda1', 'xfs'], ['/b', '/dev/sdb1', 'ext4'] ]),
   "1: sdc on /,/boot 40% | 2: sda on /a 40% | 3: sdb on /b 40%");
check("mirrored pair is one disk", machine({ sda => ['sda1'], sdb => ['sdb1'] }, [ ['/', '/dev/md0', 'ext4'] ], made => { md0 => ['sda1','sdb1'] }, level => 'raid1'),
   "1: sda+sdb on /(RAID1) 40%");
check("btrfs over two drives is one disk", machine({ sda => ['sda1'], sdb => [], sdc => ['sdc1'] }, [ ['/', '/dev/sdc1', 'ext4'], ['/pool', '/dev/sda1', 'btrfs'] ], btrfs => ['sda1','sdb']),
   "1: sdc on / 40% | 2: sda+sdb on /pool 40%");
check("ZFS pool is a disk of its own", machine({ sda => ['sda1'], sdb => [], sdc => [] }, [ ['/', '/dev/sda1', 'ext4'], ['/tank', 'tank/data', 'zfs'] ]),
   "1: sda on / 40% | 2: tank on /tank 40%");
check("system on ZFS", machine({ sda => ['sda1'] }, [ ['/', 'rpool/ROOT/debian', 'zfs'], ['/boot', '/dev/sda1', 'ext4'] ]), "1: rpool on / 40% | 2: sda on /boot 40%");
check("container without drives", machine({}, [ ['/', '/dev/ploop1p1', 'ext4'] ]), "1: /dev/ploop1p1 on / 40%");
check("memory and image files are no disks", machine({ sda => ['sda1'] }, [ ['/', '/dev/sda1', 'ext4'], ['/tmp', 'tmpfs', 'tmpfs'], ['/img', '/dev/loop3', 'ext4'] ]), "1: sda on / 40%");
check("files mounted in a container are no disks", machine({ sda => ['sda1'] }, [ [__FILE__, '/dev/sda1', 'ext4'] ]), "");
check("twelve disks", scalar(() = machine({ map { ("sd$_" => ["sd${_}1"]) } 'a' .. 'l' }, [ ['/', '/dev/sda1', 'ext4'], map { ["/d$_", "/dev/sd${_}1", 'ext4'] } 'b' .. 'l' ]) =~ /\d+: sd/g), 12);
check("no disks at all", machine({}, []), "");

done_testing();
