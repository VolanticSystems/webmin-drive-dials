# dials-lib.pl
# "Disk 1", "Disk 2" ...: each is one storage, the drives that work together
# (a RAID set is one). Used by the dials on the Dashboard and the page behind
# each dial. The numbers are remembered by filesystem id, so a disk keeps its
# number when the kernel renames sda, a RAID drive is replaced or another disk
# is added or pulled. Loaded by drive-dials-lib.pl.

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
use JSON::PP ();
our (%text, $module_config_directory, $remote_user);

# list_storages() -> storages with a mounted filesystem, in number order. Each:
# num, drives, names, mounts [[dir, raid]], fs {dir -> Webmin's figures},
# total, free, used, used_percent. Used = total - free, the Dashboard's rule.
sub list_storages
{
my @rv = &group_storages([ &local_filesystems() ], [ &list_drive_groups() ],
			 { map { $_->[0], $_->[1] } &list_device_mounts() });
my $file = "$module_config_directory/storages";
my %saved;
&read_file($file, \%saved);
if (&number_storages(\%saved, \@rv) && $< == 0) {
	&lock_file($file);
	&write_file($file, \%saved);
	&unlock_file($file);
	}
@rv = sort { $a->{'num'} <=> $b->{'num'} } @rv;
return @rv;
}

# group_storages(&filesystems, &groups, &device-by-dir)
# Puts Webmin's filesystems on the drives that hold them. One whose drives the
# kernel does not show (a ZFS pool, the root of a container) is a storage of
# its own, without drives.
sub group_storages
{
my ($all, $groups, $dev) = @_;
# In a container, single files such as /etc/hosts are mounted from the host
my @all = grep { $_->{'total'} && !-f $_->{'dir'} } @$all;
my %fs = map { $_->{'dir'}, $_ } @all;
my %uuid = &fs_uuids();
my (@rv, %done);
foreach my $g (@$groups) {
	my @m = grep { $fs{$_->[0]} } @{$g->{'mounts'}};
	next if (!@m);
	$done{$_->[0]} = 1 foreach (@m);
	my @ids = map { my $k = &device_kname($dev->{$_->[0]} || '');
			($k && $uuid{$k}) || "dir:$_->[0]" } @m;
	push(@rv, { %$g, 'mounts' => \@m, 'ids' => \@ids });
	}
foreach my $f (grep { !$done{$_->{'dir'}} } @all) {
	# memory and image files are no disks
	next if ($f->{'type'} eq 'tmpfs' || $f->{'device'} =~ m{^/dev/loop});
	my $name = $f->{'device'};
	$name =~ s{/.*}{} if ($f->{'type'} eq 'zfs');
	my $id = $f->{'type'} eq 'zfs' ? "zfs:$name" : "dir:$f->{'dir'}";
	$id =~ s/\s/_/g;
	push(@rv, { 'names' => [ $name ], 'drives' => [ ], 'ids' => [ $id ],
		    'mounts' => [ [ $f->{'dir'}, '' ] ] });
	}
foreach my $s (@rv) {
	my ($t, $f) = (0, 0);
	foreach my $m (@{$s->{'mounts'}}) {
		$t += $fs{$m->[0]}->{'total'};
		$f += $fs{$m->[0]}->{'free'};
		}
	$s->{'fs'} = \%fs;
	$s->{'total'} = $t;
	$s->{'free'} = $f;
	$s->{'used'} = $t - $f;
	$s->{'used_percent'} = int(($t - $f) / $t * 100);
	}
return @rv;
}

# fs_uuids() -> kernel name -> filesystem id
sub fs_uuids
{
my %rv;
my $dir = "/dev/disk/by-uuid";
opendir(my $dh, $dir) || return ();
foreach my $u (grep { !/^\./ } readdir($dh)) {
	my $l = readlink("$dir/$u") || next;
	$l =~ s{.*/}{};
	$rv{$l} = $u;
	}
closedir($dh);
return %rv;
}

# number_storages(&saved, &storages) -> 1 if something new must be saved.
# saved: number -> space-separated ids. Sets num on every storage. New ones get
# the next free number, the one holding / first. A number is never reused.
sub number_storages
{
my ($saved, $list) = @_;
my ($max, $changed) = (0, 0);
my %num;
foreach my $n (sort { $a <=> $b } grep { /^\d+$/ } keys %$saved) {
	$max = $n if ($n > $max);
	foreach my $id (split(/\s+/, $saved->{$n})) {
		$num{$id} = $n if (!$num{$id});
		}
	}
my %taken;
my @new;
foreach my $s (@$list) {
	my ($n) = sort { $a <=> $b } grep { $_ && !$taken{$_} }
		  map { $num{$_} } @{$s->{'ids'}};
	if ($n) { $s->{'num'} = $n; $taken{$n} = 1; }
	else { push(@new, $s); }
	}
my $root = sub { (grep { $_->[0] eq '/' } @{$_[0]->{'mounts'}}) ? 0 : 1 };
foreach my $s (sort { $root->($a) <=> $root->($b) } @new) {
	$s->{'num'} = ++$max;
	}
foreach my $s (@$list) {
	my %have = map { $_, 1 } split(/\s+/, $saved->{$s->{'num'}} || '');
	my @add = grep { !$have{$_} } @{$s->{'ids'}};
	next if (!@add);
	$saved->{$s->{'num'}} = join(' ', (sort keys %have), @add);
	$changed = 1;
	}
return $changed;
}

# storage_size(&storage) -> size as sold: "2 x 512 GB", "22.0 TB"
sub storage_size
{
my ($s) = @_;
return &drive_size($s->{'total'}) if (!@{$s->{'drives'}});
my @d = map { &drive_size($_->{'bytes'}) } @{$s->{'drives'}};
s/\.0 / / foreach (@d);
my %u = map { $_, 1 } @d;
return @d > 1 && keys(%u) == 1 ? scalar(@d)." x $d[0]" : join(' + ', @d);
}

# drive_names(&storage) -> the real drives: "2 x 512 GB, MODEL + MODEL (sda, sdb)"
sub drive_names
{
my ($s) = @_;
my %m;
$m{$_->{'model'}}++ foreach (@{$s->{'drives'}});
return &storage_size($s).(%m ? ", " : "").
       join(' + ', map { ($m{$_} > 1 ? "$m{$_} x " : "").$_ } sort keys %m).
       " (".join(', ', @{$s->{'names'}}).")";
}

# disk_names() -> number -> the name this user gave the dial of that disk, as
# UTF-8 for a page. Only disks that have a name.
sub disk_names
{
my %rv;
foreach my $d (@{&get_dials()->{'dials'}}) {
	next if ($d->{'id'} !~ /^disk(\d+)$/ || $d->{'name'} eq '' || $rv{$1});
	my $n = $1;
	$rv{$n} = $d->{'name'};
	utf8::encode($rv{$n});
	}
return %rv;
}

# disk_title(&storage) -> what this user calls the disk, as HTML
sub disk_title
{
my ($s) = @_;
my %names = &disk_names();
return $names{$s->{'num'}} ? &html_escape($names{$s->{'num'}})
			   : &text('disk_n', $s->{'num'});
}

# The dials of one user: { per_row, font (pixels), dials => [ { id, name } ] },
# in the order shown. id: cpu, mem, virt, diskN, all (every disk together) or
# fs:<mount point>. An empty name means the usual one.
sub dials_file
{
my $u = $remote_user || 'root';
$u =~ s/([^A-Za-z0-9_.@-])/sprintf("%%%02X", ord($1))/ge;
return "$module_config_directory/dials-$u";
}

# Webmin's own four, with Disk 1 for the disk
sub standard_dials
{
return { 'per_row' => 5, 'font' => 14,
	 'dials' => [ map { { 'id' => $_, 'name' => '' } } qw(cpu mem virt disk1) ] };
}

sub get_dials
{
my %c;
&read_file(&dials_file(), \%c);
my $l = $c{'layout'} && eval { JSON::PP->new->ascii->decode($c{'layout'}) };
$l = $l && &clean_dials($l);
return $l if ($l);
return &standard_dials();
}

# clean_dials(&layout) -> only what is allowed, or nothing if it is no layout
sub clean_dials
{
my ($l) = @_;
return if (ref($l) ne 'HASH' || ref($l->{'dials'}) ne 'ARRAY');
my $per = $l->{'per_row'};
$per = 5 if (!defined($per) || ref($per) || $per !~ /^\d{1,3}$/ || $per < 1);
$per = 20 if ($per > 20);
my $font = $l->{'font'};
$font = 14 if (!defined($font) || ref($font) || $font !~ /^\d{1,2}$/ || $font < 9 || $font > 24);
my (@d, %once);
foreach my $d (@{$l->{'dials'}}) {
	next if (ref($d) ne 'HASH');
	my ($id, $name) = ($d->{'id'}, $d->{'name'});
	next if (!defined($id) || ref($id) || length($id) > 300);
	next if ($id !~ /^(cpu|mem|virt|all|disk\d{1,4}|fs:\/[^\x00-\x1f]*)\z/);
	# the theme draws these itself, one of each
	next if ($id =~ /^(cpu|mem|virt)$/ && $once{$id}++);
	$name = '' if (!defined($name) || ref($name));
	$name =~ s/[\x00-\x1f\x7f]+/ /g;
	$name =~ s/^\s+|\s+$//g;
	push(@d, { 'id' => $id, 'name' => substr($name, 0, 40) });
	last if (@d == 200);
	}
return { 'per_row' => $per + 0, 'font' => $font + 0, 'dials' => \@d };
}

# save_dials(&layout) -> 1 if saved
sub save_dials
{
my $l = &clean_dials($_[0]) || return 0;
my $f = &dials_file();
&lock_file($f);
&write_file($f, { 'layout' => JSON::PP->new->canonical->ascii->encode($l) });
&unlock_file($f);
return 1;
}

1;
