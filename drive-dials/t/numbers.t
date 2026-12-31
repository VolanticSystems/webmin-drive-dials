#!/usr/bin/perl
# Disks keep their number when others come and go.
use strict;
use warnings;
no warnings 'once';
use Test::More;
use Cwd qw(abs_path);
use File::Basename qw(dirname);

my $dir = abs_path(dirname(__FILE__)."/..") or die "module directory: $!";

# Only the functions, without a Webmin installation
do "$dir/dials-lib.pl" or die "dials-lib.pl: ".($@ || $!);

# check(what, got, wanted)
sub check { my ($what, $got, $want) = @_; return is($got, $want, $what); }

sub st { my ($ids, @dirs) = @_; return { ids => $ids, mounts => [ map { [$_, ''] } @dirs ] }; }
sub nums { return join(' ', map { "$_->{mounts}[0][0]=$_->{num}" } @_); }

my %s; my @l = (st(['D'], '/data'), st(['R','B'], '/', '/boot'));
check("first time must be saved", number_storages(\%s, \@l), 1);
check("system disk is 1 even when listed last", nums(@l), "/data=2 /=1");
check("second time nothing to save", number_storages(\%s, [ st(['D'],'/data'), st(['R','B'],'/','/boot') ]), 0);
@l = (st(['N'], '/new'), st(['R','B'], '/', '/boot'), st(['D'], '/data')); number_storages(\%s, \@l);
check("added disk gets the next number", nums(@l), "/new=3 /=1 /data=2");
@l = (st(['N'], '/new'), st(['R','B'], '/', '/boot')); number_storages(\%s, \@l);
check("a pulled disk leaves a gap", nums(@l), "/new=3 /=1");
@l = (st(['X'], '/x'), st(['R','B'], '/')); number_storages(\%s, \@l);
check("a pulled disk's number is not reused", nums(@l), "/x=4 /=1");
@l = (st(['D'], '/data'), st(['R'], '/')); number_storages(\%s, \@l);
check("a returning disk gets its number back", nums(@l), "/data=2 /=1");
@l = (st(['R','B2'], '/', '/boot')); my $c = number_storages(\%s, \@l);
check("new filesystem on a known disk", "$c ".nums(@l), "1 /=1");
@l = (st(['R'], '/'), st(['B2'], '/boot')); number_storages(\%s, \@l);
check("split into two: never the same number twice", nums(@l), "/=1 /boot=5");
my %t; @l = map { st(["u$_"], "/d$_") } 1 .. 12; number_storages(\%t, \@l);
check("twelve disks, twelve numbers", join(' ', map { $_->{num} } @l), join(' ', 1 .. 12));
check("two identical runs agree", do { my @m = map { st(["u$_"], "/d$_") } reverse 1 .. 12; number_storages(\%t, \@m); join(' ', map { $_->{num} } @m) }, join(' ', reverse 1 .. 12));

done_testing();
