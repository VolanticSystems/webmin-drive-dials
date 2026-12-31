#!/usr/bin/perl
# measure.pl
# Measures the folders on every disk. Started in the background by the page, or
# every night; can be run by hand as root.

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
# This is no web page, but it inherits the environment of the page or the
# scheduler that starts it. Webmin would take it for a request from an unknown
# website, and refuse it.
delete(@ENV{grep { /^(MINISERV_CONFIG|SCRIPT_|HTTP_|REQUEST_|QUERY_|PATH_INFO)/ } keys %ENV});
$ENV{'WEBMIN_CONFIG'} ||= "/etc/webmin";
$ENV{'WEBMIN_VAR'} ||= "/var/webmin";
our $no_acl_check = 1;
if ($0 =~ /^(.*)\/[^\/]+$/) {
	chdir($1);
	}
chomp(my $pwd = `pwd`);
$0 = "$pwd/measure.pl";
require './drive-dials-lib.pl'; ## no critic
exit(&measure_all() ? 0 : 1);
