#!/usr/bin/perl
# The places outside the module that it writes to: Webmin's list of excluded
# mount points, and the theme's add-on file. Works on text only.
use strict;
use warnings;
no warnings 'once';
use Test::More;
use Cwd qw(abs_path);
use File::Basename qw(dirname);

my $dir = abs_path(dirname(__FILE__)."/..") or die "module directory: $!";

# The library without Webmin
BEGIN { $INC{'WebminCore.pm'} = 1; }
sub WebminCore::import { return; }
sub init_config { return 1; }
sub get_module_acl { return (); }
do "$dir/drive-dials-lib.pl" or die "drive-dials-lib.pl: ".($@ || $!);

# check(what, got, wanted)
sub check { my ($what, $got, $want) = @_; return is($got, $want, $what); }

check("untick one", new_exclusions('', ['/','/data'], ['/']), "/data");
check("no setting yet", new_exclusions(undef, ['/','/data'], ['/','/data']), "");
check("tick it again", new_exclusions("/data", ['/','/data'], ['/','/data']), "");
check("written with a slash at the end", new_exclusions("/data/", ['/','/data'], ['/','/data']), "");
check("one that is not mounted now stays", new_exclusions("/usb\t/data", ['/','/data'], ['/','/data']), "/usb");
check("spaces in a path", new_exclusions('', ['/','/my disk'], ['/']), "/my disk");
my ($b, $e) = ("/* BEGIN drive-dials */\n", "/* END drive-dials */\n");
my $js = "${b}new$e";
check("empty file", with_dials(undef, $js), $js);
check("own script stays", with_dials("mine();", $js), "mine();\n$js");
check("update replaces, keeps both sides", with_dials("a\n${b}old${e}z\n", $js), "a\nz\n$js");
check("twice is the same as once", with_dials(with_dials("a\n", $js), $js), "a\n$js");
check("uninstall gives the file back", with_dials(with_dials("a\nb\n", $js), undef), "a\nb\n");
check("uninstall when not there", with_dials("a\n", undef), "a\n");
check("damaged: hands off", with_dials("a\n${b}old", undef), undef);

done_testing();
