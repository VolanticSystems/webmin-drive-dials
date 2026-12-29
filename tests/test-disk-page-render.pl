#!/usr/bin/perl
# test-disk-page-render.pl - runs disk-focus/index.cgi (the page the disk dial
# opens) with the theme header/footer stubbed out, under several exclusion
# settings (changed in memory only), and checks what it prints. Authentic cannot load from a command line, so how the page
# LOOKS in a browser is not covered; everything the page computes is.
# Read-only.

BEGIN {
	push(@INC, "/usr/libexec/webmin");
	$ENV{'LIBROOT'} ||= "/usr/libexec/webmin";
	$ENV{'REMOTE_USER'} ||= 'root';
	$ENV{'BASE_REMOTE_USER'} ||= 'root';
	$ENV{'WEBMIN_CONFIG'} ||= '/etc/webmin';
	$ENV{'WEBMIN_VAR'} ||= '/var/webmin';
	$ENV{'REQUEST_METHOD'} = 'GET';
	# Webmin works out the module from the script path; run as the page.
	$0 = "/usr/libexec/webmin/disk-focus/index.cgi";
	$ENV{'SCRIPT_FILENAME'} = $0;
}
my $fails = 0;
sub check { my ($ok, $l, $d) = @_; printf("%s  %-52s %s\n", $ok ? 'PASS' : 'FAIL', $l, $d || ''); $fails++ if (!$ok); }

# DF_DIR runs the page from another copy of the module (a mutation control).
chdir($ENV{'DF_DIR'} || "/usr/libexec/webmin/disk-focus") || die "chdir: $!";
# DF_PAGE runs another copy of the page (e.g. a backup) as a control.
open(my $fh, "<", $ENV{'DF_PAGE'} || "index.cgi") || die "open: $!";
my $code = do { local $/; <$fh> };
close($fh);
$code =~ s/&ui_print_header\([^;]*\);/print "<html><body>";/s;
$code =~ s/&ui_print_footer\([^;]*\);/print "<\/body><\/html>";/gs;
$code =~ s/^#!.*\n//;
# The theme's button needs a live session too (get_button_style); plain stand-in.
$code =~ s/&ui_submit\(/&test_submit(/g;
sub test_submit { return "<input type=submit value=\"$_[0]\">"; }

&init_webmin_for_test();
sub init_webmin_for_test
{
require WebminCore;
WebminCore->import();
&init_config();
&foreign_require("mount");
}
# page(mounts, regex) -> the page as printed under those exclusions
sub page
{
($mount::config{'sysinfo_exclude_mounts'}, $mount::config{'sysinfo_exclude_mount_regex'}) = @_;
my $o = '';
{
	no warnings;
	local *STDOUT;
	open(STDOUT, ">", \$o) || die "capture: $!";
	eval $code;
	close(STDOUT);
}
check(!$@, "page runs without dying ('$_[0]' '$_[1]')", $@ ? substr($@, 0, 90) : '');
return $o;
}
my $out = &page("/data", "");
check(length($out) > 2000, "produced a real page", length($out)." bytes");

foreach my $w (
	[ "Storage",                         "Storage tab present" ],
	[ "Who's using it",                  "Who's using it tab present" ],
	[ "nvme0n1 + nvme1n1",               "NVMe pair shown as one storage group" ],
	[ "<tt>/data</tt>",                  "/data listed under the Seagate" ],
	[ "RAID0 (striped, no redundancy)",  "/ labelled RAID0 striped" ],
	[ "RAID1 (mirrored)",                "/boot labelled RAID1 mirrored" ],
	[ "Biggest users on <tt>/</tt>",     "per-user list for / present" ],
	[ "quota/list_users.cgi?dir=%2F",    "link to the full Disk Quotas list for /" ],
	[ "Biggest Virtualmin domains",      "per-domain list present" ],
    ) {
	check(index($out, $w->[0]) >= 0, $w->[1]);
	}
check($out =~ m{<a [^>]*href='/sysinfo\.cgi\?mod=virtual-server'[^>]*>&larr; Back to dashboard</a>} ? 1 : 0,
      "Back to dashboard button at the top");
# Badges and the sentence above them, for each setting. The expected answers
# are written out, not computed with the module's own code.
my $href = qr{<a [^>]*href=['"]\.\./config\.cgi\?module=mount&amp;section=line1&amp;_cscript=\.\.%2Fdisk-focus%2F['"][^>]*>};
my ($yes, $part, $no) = ('Counted on the dashboard dial', 'Partly counted on the dial', 'Not counted on the dial');
foreach my $c (
	[ "/data", "",   $yes,  $no,  "<tt>/</tt>, <tt>/boot</tt>. Excluded in Webmin's settings: <tt>/data</tt>." ],
	[ "",      "",   $yes,  $yes, "all local filesystems." ],
	[ "/nope", "",   $yes,  $yes, "all local filesystems." ],
	[ "/boot", "",   $part, $yes, "<tt>/</tt>, <tt>/data</tt>. Excluded in Webmin's settings: <tt>/boot</tt>." ],
	[ "",      "^/", $no,   $no,  "nothing: every local filesystem is excluded in Webmin's settings." ],
    ) {
	my ($m, $r, $nv, $sd, $say) = @$c;
	my $p = &page($m, $r);
	my $l = "excluded '$m$r'";
	check($p =~ /<h3>nvme0n1 \+ nvme1n1[^<]*${href}\Q$nv\E<\/a>/ ? 1 : 0, "$l: NVMe pair '$nv'");
	check($p =~ /<h3>sda[^<]*${href}\Q$sd\E<\/a>/ ? 1 : 0, "$l: sda '$sd'");
	check(index($p, "<b>The dial counts</b> $say") >= 0, "$l: sentence is right");
	check(($p =~ /Biggest users on <tt>\/<\/tt>/ ? 1 : 0) == ($r ? 0 : 1), "$l: user list for / ".($r ? "absent" : "present"));
	}
# Numbers must follow the dashboard dial's rule: used = total - free, so the
# root-reserved blocks count as used and used + free = total. (Until
# 2026-10-09 the page counted the reserve as free and read ~5 points emptier
# than the dial: 37% vs 42% on our server.)
&foreign_require("mount");
my (undef, undef, $allfs) = &mount::local_disk_space();
my %fsd = map { $_->{'dir'}, $_ } @$allfs;
foreach my $g ([ 'nvme0n1 + nvme1n1', '/', '/boot' ], [ 'sda', '/data' ]) {
	my ($n, @dirs) = @$g;
	my ($t, $f) = (0, 0);
	foreach my $d (@dirs) { $t += $fsd{$d}->{'total'}; $f += $fsd{$d}->{'free'}; }
	my $line = &nice_size($t - $f)." of ".&nice_size($t)." used, ".&nice_size($f)." free";
	check(index($out, "<p>$line</p>") >= 0, "$n: summary uses dial's used/free", $line);
	foreach my $d (@dirs) {
		my $x = $fsd{$d};
		my $u = $x->{'total'} - $x->{'free'};
		my $pc = int($u / $x->{'total'} * 100);
		# One table row only: never let the match run on past </tr>.
		my $in = '(?:(?!</tr>).)*?';
		my $row = $out =~ m{<tt>\Q$d\E</tt>$in>\s*\Q${\&nice_size($u)}\E</td>$in>\s*\Q${\&nice_size($x->{'free'})}\E</td>$in>\s*\Q${\&nice_size($x->{'total'})}\E</td>$in>\s*$pc%}s ? 1 : 0;
		check($row, "$d row: used + free = total, $pc%");
		if (!$row) {
			my $i = index($out, "<tt>$d</tt>");
			print "      expected ", &nice_size($u), " / ", &nice_size($x->{'free'}),
			      " / ", &nice_size($x->{'total'}), " / $pc%\n      row: ",
			      ($i < 0 ? "not found" : substr($out, $i, 500)), "\n";
			}
		}
	}
# Who's using it: only filesystems that really have quotas get a table, and
# the figures are the quota system's own (repquota, 1 KB blocks).
check($out !~ m{Biggest users on <tt>/boot</tt>}, "no empty table for /boot (no quotas there)");
my %rq;
foreach my $l (split(/\n/, `repquota -u / 2>/dev/null`)) {
	$rq{$1} = $2 * 1024 if ($l =~ /^(\S+)\s+[-+]{2}\s+(\d+)/);
	}
my @top = (sort { $rq{$b} <=> $rq{$a} } keys %rq)[0 .. 2];
foreach my $u (@top) {
	my $in = '(?:(?!</tr>).)*?';
	my $ok = $out =~ m{>\s*\Q$u\E</td>$in>\s*\Q${\&nice_size($rq{$u})}\E</td>}s ? 1 : 0;
	check($ok, "/ user $u matches repquota", &nice_size($rq{$u}));
	}
# Domain sizes must equal Virtualmin's own "Server byte quota used".
my (%vq, $cur);
foreach my $l (split(/\n/, `virtualmin list-domains --toplevel --multiline 2>/dev/null`)) {
	$cur = $1 if ($l =~ /^(\S+)$/);
	$vq{$cur} = $1 if ($cur && $l =~ /^\s+Server byte quota used:\s+(\d+)/);
	}
my @topd = (sort { $vq{$b} <=> $vq{$a} } grep { $vq{$_} } keys %vq)[0 .. 2];
check(@topd == 3, "Virtualmin reports domain usage", join(' ', @topd));
foreach my $d (@topd) {
	my $in = '(?:(?!</tr>).)*?';
	my $ok = $out =~ m{>\s*\Q$d\E</td>$in>\s*\Q${\&nice_size($vq{$d})}\E</td>}s ? 1 : 0;
	check($ok, "domain $d matches Virtualmin", &nice_size($vq{$d}));
	}
# Bind mounts (a later mount of an already-mounted device) are not listed.
my (%seendev, @bind);
if (open(my $pm, '<', '/proc/mounts')) {
	while (my $l = <$pm>) {
		my ($dev, $dir) = split(/\s+/, $l);
		next if ($dev !~ m{^/dev/});
		push(@bind, $dir) if ($seendev{$dev}++);
		}
	close($pm);
	}
check(@bind && !(grep { index($out, $_) >= 0 } @bind), "bind mount not listed",
      scalar(@bind)." bind mount(s) on this box");
check($out !~ /Biggest users on <tt>\/data/, "no per-user list for the excluded /data");
print "\nfailures: $fails\n";
exit($fails ? 1 : 0);
