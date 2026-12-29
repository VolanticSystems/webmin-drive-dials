#!/usr/bin/perl
# test-hdd-dial.pl - the Dashboard's "Hard disk (HDD)" dial (disk-focus
# system_info.pl) must show the spinning drives' real fill:
# percent = int((size - avail) / size * 100) summed over the HDD mount points,
# measured independently with `df -B1`, and the SVG arc must be drawn to that
# percent. Also: no SSD mount (/, /boot) may appear in it. Read-only. Run on
# our server.
# HDD_SYSINFO=<file> loads another copy of system_info.pl (control).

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
sub check { my ($ok, $l, $d) = @_; printf("%s  %-48s %s\n", $ok ? 'PASS' : 'FAIL', $l, $d || ''); $fails++ if (!$ok); }

chdir("/usr/libexec/webmin/disk-focus") || die "chdir: $!";
push(@INC, ".");                      # system_info.pl does do 'disk-focus-lib.pl'
require('./disk-focus-lib.pl');
require($ENV{'HDD_SYSINFO'} || './system_info.pl');
my @items = &list_system_info();
my ($hdd) = grep { $_->{'id'} eq 'disk_focus_hdd' } @items;
check($hdd && $hdd->{'type'} eq 'html', "dashboard has the HDD dial section", $hdd ? $hdd->{'desc'} : 'missing');
my ($panel) = grep { $_->{'id'} eq 'disk_focus' } @items;
check($panel, "Primary Disk Usage bars still there");
exit(1) if (!$hdd);
my $html = $hdd->{'html'};

my @groups = &list_hdd_groups();
check(scalar(@groups) > 0, "at least one spinning-drive group", join(' ', map { @{$_->{'dirs'}} } @groups));
foreach my $g (@groups) {
	my ($size, $avail) = (0, 0);
	foreach my $d (@{$g->{'dirs'}}) {
		my @l = split(/\n/, `df -B1 --output=size,avail '$d'`);
		my ($s, $a) = split(' ', $l[1]);
		$size += $s; $avail += $a;
		}
	my $pc = int(($size - $avail) / $size * 100);
	check($g->{'used_percent'} == $pc, "group percent matches df ($pc%)",
	      "got $g->{'used_percent'}%");
	check($html =~ />$pc%<\/text>/, "dial text shows $pc%");
	my $c = 2 * 3.14159265358979 * 54;
	my $want = sprintf("%.2f %.2f", $c * $pc / 100, $c);
	check(index($html, "stroke-dasharray='$want'") >= 0, "arc drawn to $pc% ($want)");
	}
foreach my $ssd ("/", "/boot") {
	check($html !~ m{<tt>\Q$ssd\E</tt>}, "SSD mount $ssd not in the HDD dial");
	}
check($html !~ /<script/i, "no script in the section");
print "\nfailures: $fails\n";
exit($fails ? 1 : 0);
