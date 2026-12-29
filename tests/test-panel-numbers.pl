#!/usr/bin/perl
# test-panel-numbers.pl - the module's Dashboard panel must count used space
# the way the dial does: used = total minus free (blocks reserved for root are
# used). Compared with df. Read-only. Run on our server.
# DF_LIB loads another copy of the library, as a control that must fail.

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
require($ENV{'DF_LIB'} || './disk-focus-lib.pl');
my @disks = &list_focus_disks();
check(scalar(@disks) > 0, "panel has disks", join(' ', map { $_->{'dir'} } @disks));
my ($st, $sa) = (0, 0);
foreach my $d (@disks) {
	my @l = split(/\n/, `df -B1 --output=size,avail '$d->{'dir'}'`);
	my ($size, $avail) = split(' ', $l[1]);
	$st += $size; $sa += $avail;
	my $pc = int(($size - $avail) / $size * 100);
	# The disk is in use, so allow what is written between two readings.
	check($d->{'total'} == $size && abs($d->{'free'} - $avail) < 1e8 &&
	      $d->{'used'} == $d->{'total'} - $d->{'free'} && abs($d->{'used_percent'} - $pc) <= ($size < 1e10 ? 0 : 1),
	      "$d->{'dir'}: used = size minus available, $pc%", "got $d->{'used_percent'}%");
	}
my ($t, $u, $f, $pc) = &focus_totals(\@disks);
check($t == $st && abs($f - $sa) < 1e8 && $u == $t - $f, "panel totals add up, $pc%");
print "\nfailures: $fails\n";
exit($fails ? 1 : 0);
