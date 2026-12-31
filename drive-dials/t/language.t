#!/usr/bin/perl
# Every text the module uses is in lang/en, and nothing there is unused.
use strict;
use warnings;
no warnings 'once';
use Test::More;
use Cwd qw(abs_path);
use File::Basename qw(dirname);

my $dir = abs_path(dirname(__FILE__)."/..") or die "module directory: $!";

sub slurp { my ($p) = @_; local $/ = undef; open(my $f, '<', $p) or die "$p $!"; return scalar(<$f>); }
my %have = map { /^(\w+)=/ ? ($1, 1) : () } split(/\n/, slurp("$dir/lang/en"));
my %used;
foreach my $p (glob("$dir/*.cgi"), glob("$dir/*.pl")) {
	my $s = slurp($p);
	$used{$1} = 1 while ($s =~ /\$text\{'(\w+)'\}/g);
	$used{$1} = 1 while ($s =~ /&text\('(\w+)'/g);
	}
my $js = slurp("$dir/dials.js");
$used{"dial_$1"} = 1 while ($js =~ /\bT\("(\w+)"[,)]/g);
while ($js =~ /\bT\([^()"]*\? "(\w+)" : "(\w+)"/g) { $used{"dial_$1"} = $used{"dial_$2"} = 1; }
# put together while running
$used{$_} = 1 foreach (qw(raid_raid0 raid_raid1 dial_cpu dial_mem dial_virt dial_all),
		       map { "dial_size$_" } 1 .. 4);
delete($used{'save'});		# Webmin's own
is(join(' ', grep { !$have{$_} } sort keys %used), '', 'no text is missing');
is(join(' ', grep { !$used{$_} } sort keys %have), '', 'no text is unused');
unlike($js, qr/text: "|title: "|"aria-label": "/, 'no text is written into the script');

done_testing();
