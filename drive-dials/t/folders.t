#!/usr/bin/perl
# Measuring folders and going down into them, on a small tree made for the test.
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
do "$dir/folders-lib.pl" or die "folders-lib.pl: ".($@ || $!);

# check(what, got, wanted)
sub check { my ($what, $got, $want) = @_; return is($got, $want, $what); }

sub put { my ($p, $kb) = @_; open(my $f, '>', $p) or die "$p $!"; print $f ("x" x 1024) x $kb; close($f); }
my $t = tempdir(CLEANUP => 1);
my $r = "$t/disk";
make_path("$r/db/base", "$r/log", "$r/we ird\n'<b>&", "$r/tiny");
put("$r/db/base/16384", 4096); put("$r/db/small", 8); put("$r/log/big.log", 2048); put("$r/we ird\n'<b>&/f", 1500); put("$r/tiny/a", 4);
symlink("/", "$r/link");
my $file = "$t/out";
check("measured", defined(scan_folders($r, $file, 1024 * 1024)) ? 1 : 0, 1);
my $d = read_folders($r, $file);
my ($du) = `du -s --block-size=1 '$r'` =~ /^(\d+)/;
check("total is what du says", $d->{size}{$r}, $du);
my ($in, $rest) = folder_level($d, $r);
check("largest first, small ones left out", join('|', map { substr($_, length($r) + 1) } @$in), "db|log|we ird\n'<b>&");
my $sum = $rest; $sum += $d->{size}{$_} foreach (@$in);
check("the rest makes the total complete", $sum, $du);
($in, $rest) = folder_level($d, "$r/db");
check("one down", join('|', @$in), "$r/db/base");
($in) = folder_level($d, "$r/db/base");
check("a large file is listed", join('|', @$in), "$r/db/base/16384");
check("trail", join('|', folder_trail($d, "$r/db/base")), "$r|$r/db|$r/db/base");
($in, $rest) = folder_level($d, "$r/../../etc");
check("a path that was not measured gives nothing", scalar(@$in)." $rest", "0 0");
check("result is private", sprintf("%o", (stat($file))[2] & 0777), "600");
check("a folder that is not there", defined(scan_folders("$t/none", "$t/none.out", 1)) ? 1 : 0, 0);
check("and leaves no file behind", join('|', glob("$t/none.out*")), "");
{ open(my $f, '>', "$t/half"); print $f "100\t$r\0"; close($f); }
check("a half-written result is not used", defined(read_folders($r, "$t/half")) ? 1 : 0, 0);
$d = { root => '/', size => { '/' => 9, '/var' => 5, '/var/log' => 3 }, in => { '/' => [ '/var' ], '/var' => [ '/var/log' ] } };
check("trail on /", join('|', folder_trail($d, '/var/log')), "/|/var|/var/log");

done_testing();
