#!/usr/bin/perl
# Every page of the installed module, against df. Reads only, but needs root on
# a server with Webmin and this module: set DRIVE_DIALS_LIVE=1 to run it.
use strict;
use warnings;
use Test::More;
use Cwd qw(abs_path);
use JSON::PP ();

# A page runs in a child process. Authentic Theme cannot draw its header there,
# so it gets plain ones; how a page looks needs a browser.
if (@ARGV && $ARGV[0] eq '--page') {
	my $page = $ENV{'SCRIPT_FILENAME'};
	open(my $f, '<', $page) or die "$page: $!";
	my $code = do { local $/ = undef; <$f> };
	close($f);
	$0 = $page;
	$code =~ s/&ui_print_header\([^;]*\);/print "<html>";/s;
	$code =~ s/&ui_print_footer\([^;]*\);/print "<\/html>";/gs;
	$code =~ s/&ReadParse\(\);/&ReadParse(); &main::plain_forms();/;
	eval "$code; 1" or print "DIED $@";
	exit(0);
	}

# plain_forms() - without the theme's forms and tables, Webmin uses its own
sub plain_forms
{
no strict 'refs';
&{"main::load_theme_library"}();
undef(&{"WebminCore::$_"}) foreach (grep { /^theme_ui_/ } keys %WebminCore::);
return;
}

plan skip_all => 'set DRIVE_DIALS_LIVE=1 to test the installed module'
	if (!$ENV{'DRIVE_DIALS_LIVE'});
my $self = abs_path($0);
open(my $conf, '<', '/etc/webmin/miniserv.conf') or die "miniserv.conf: $!";
my ($root) = map { /^root=(.*)/ ? $1 : () } <$conf>;
close($conf);

# page(name, query) -> what it prints
sub page
{
my ($name, $query) = @_;
my $dir = "$root/drive-dials";
local %ENV = (%ENV, 'WEBMIN_CONFIG' => '/etc/webmin', 'WEBMIN_VAR' => '/var/webmin',
	      'PERLLIB' => $root, 'SERVER_ROOT' => $root, 'REMOTE_USER' => 'root',
	      'BASE_REMOTE_USER' => 'root', 'REQUEST_METHOD' => 'GET',
	      'QUERY_STRING' => $query || '', 'SCRIPT_NAME' => "/drive-dials/$name",
	      'SCRIPT_FILENAME' => "$dir/$name");
return scalar(`cd $dir && $^X -I$root -I$dir $self --page 2>&1`);
}

my %df;
foreach my $l (`df -a -B1 --output=target,size,avail`) {
	$df{$1} = [ $2, $3 ] if ($l =~ /^(.*\S)\s+(\d+)\s+(\d+)\s*$/);
	}
my $out = page('dials.cgi');
my ($json) = $out =~ /(\{.*\})/s;
my $d = eval { JSON::PP->new->decode($json) };
plan skip_all => 'this machine has no disks of its own' if ($d && !@{$d->{'disks'}});
ok($d && $d->{'layout'} && $d->{'text'}, 'dials.cgi answers') or diag(substr($out, 0, 500));
my @dirs;
foreach my $k (@{$d->{'disks'}}) {
	my ($total, $free) = (0, 0);
	foreach my $dir (@{$k->{'dirs'}}) {
		$total += $df{$dir}->[0];
		$free += $df{$dir}->[1];
		push(@dirs, $dir);
		}
	my $pc = int(($total - $free) / $total * 100);
	cmp_ok(abs($k->{'percent'} - $pc), '<=', 1, "Disk $k->{'num'} is $pc% full");
	my $html = page('index.cgi', "disk=$k->{'num'}");
	like($html, qr/<b>$k->{'percent'}% full/, "page of Disk $k->{'num'} has the same figure");
	is(join(' ', grep { $html !~ m{<tt>\Q$_\E</tt>} } @{$k->{'dirs'}}), '', 'and every mount point');
	unlike($html, qr/syntax error|Can't locate|Undefined sub|DIED/, 'and no errors');
	}
like(page('index.cgi', 'disk=99'), qr/not mounted at the moment|No disk with/, 'a disk that is not there');
my $count = page('count.cgi');
if ($count !~ /needs Webmin/) {
	is(join(' ', grep { my $n = () = $count =~ m{<tt>\Q$_\E</tt>}g; $n != 1 } @dirs), '',
	   'count.cgi lists every mount point once');
	}
foreach my $html ($count, page('index.cgi')) {
	is(join(' ', grep { !m{^/} } $html =~ /(?:href|action)=['"]?([^'" >]+)/g), '',
	   'every link is a full address');
	}

done_testing();
