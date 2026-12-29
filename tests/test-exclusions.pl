#!/usr/bin/perl
# test-exclusions.pl - which filesystems count, for several values of Webmin's
# "exclude from Dashboard" settings. The expected mount points are written out
# below for our server (/ and /boot on ext, /data on xfs), and the sizes come
# from df, so nothing here is compared with itself. The settings are changed in
# this process's memory only; no configuration file is touched.
# CONTROL: a module that ignores the settings must disagree.

BEGIN {
	push(@INC, "/usr/libexec/webmin");
	$ENV{'LIBROOT'} ||= "/usr/libexec/webmin";
	$ENV{'REMOTE_USER'} ||= 'root';
	$ENV{'BASE_REMOTE_USER'} ||= 'root';
	$ENV{'WEBMIN_CONFIG'} ||= '/etc/webmin';
	$ENV{'WEBMIN_VAR'} ||= '/var/webmin';
	$0 = "/usr/libexec/webmin/disk-focus/index.cgi";
}
my $fails = 0;
sub check { my ($ok, $l, $d) = @_; printf("%s  %-52s %s\n", $ok ? 'PASS' : 'FAIL', $l, $d || ''); $fails++ if (!$ok); }

# DF_DIR tests another copy of the module.
chdir($ENV{'DF_DIR'} || "/usr/libexec/webmin/disk-focus") || die "chdir: $!";
require './disk-focus-lib.pl';
&foreign_require("mount");
check(&can_exclude(), "this Webmin has the exclusion settings");

sub df_size
{
my $t = 0;
foreach my $d (@_) {
	my @l = split(/\n/, `df -B1 --output=size '$d'`);
	$t += $l[1];
	}
return $t;
}

my @keys = ('sysinfo_exclude_mounts', 'sysinfo_exclude_types', 'sysinfo_exclude_mount_regex');
my $all = "/ /boot /data";
my $control = 0;
foreach my $c (
	# label                      mounts          types       regex     counted
	[ "nothing excluded",        "",             "",         "",       $all ],
	[ "/data excluded",          "/data",        "",         "",       "/ /boot" ],
	[ "trailing slash",          "/data/",       "",         "",       "/ /boot" ],
	[ "two mount points",        "/data\t/boot", "",         "",       "/" ],
	[ "by type xfs",             "",             "xfs",      "",       "/ /boot" ],
	[ "by expression ^/b",       "",             "",         "^/b",    "/ /data" ],
	[ "matches nothing",         "/nope",        "",         "",       $all ],
	[ "broken expression",       "",             "",         "(",      $all ],
	[ "everything excluded",     "",             "",         "^/",     "" ],
    ) {
	my ($label, @v) = @$c;
	my $want = pop(@v);
	$mount::config{$keys[$_]} = $v[$_] foreach (0 .. 2);
	my @got = &counted_filesystems();
	my $got = join(" ", sort map { $_->{'dir'} } @got);
	check($got eq $want, $label, "counted: ".($got || "none"));
	my $sum = 0;
	$sum += $_->{'total'} foreach (@got);
	my $df = &df_size(split(/ /, $want));
	check($sum == $df, "$label: total equals df", &nice_size($sum));
	my ($dial) = &mount::dashboard_disk_space();
	check($dial == $sum, "$label: total equals Webmin's Dashboard total", &nice_size($dial));
	$control++ if (join(" ", sort map { $_->{'dir'} } &local_filesystems()) ne $want);
	}
check($control == 6, "CONTROL: ignoring the settings disagrees", "$control of 9 cases");

# A Webmin before 2.680 has no filter: everything counts, and no error.
{
no warnings;
undef(&mount::filter_dashboard_filesystems);
delete($mount::{'filter_dashboard_filesystems'});
$mount::config{'sysinfo_exclude_mounts'} = "/data";
$mount::config{'sysinfo_exclude_mount_regex'} = "";
check(!&can_exclude(), "older Webmin: seen as having no such setting");
my $got = join(" ", sort map { $_->{'dir'} } &counted_filesystems());
check($got eq $all, "older Webmin: everything counts", $got);
}
print "\nfailures: $fails\n";
exit($fails ? 1 : 0);
