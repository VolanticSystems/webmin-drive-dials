#!/usr/bin/perl
# Saving and reading the dials of a user, with bad input.
use strict;
use warnings;
no warnings 'once';
use Test::More;
use Cwd qw(abs_path);
use File::Basename qw(dirname);

my $dir = abs_path(dirname(__FILE__)."/..") or die "module directory: $!";

# Only the functions, without a Webmin installation
our ($module_config_directory, $remote_user, %text) = ('/none', 'alice');
our %store;
sub read_file { my ($f, $h) = @_; %$h = (%$h, %{$store{$f} || {}}); return 1; }
sub write_file { my ($f, $h) = @_; $store{$f} = { %$h }; return 1; }
sub lock_file { return 1; }
sub unlock_file { return 1; }
do "$dir/dials-lib.pl" or die "dials-lib.pl: ".($@ || $!);

# check(what, got, wanted)
sub check { my ($what, $got, $want) = @_; return is($got, $want, $what); }

sub show { my $l = get_dials(); return "$l->{per_row}: ".join(' ', map { $_->{id}.($_->{name} ne '' ? "=$_->{name}" : '') } @{$l->{dials}}); }
sub lay { my ($n, @i) = @_; return { per_row => $n, dials => [ map { ref($_) ? $_ : { id => $_, name => '' } } @i ] }; }

check("no choice yet: the standard", show(), "5: cpu mem virt disk1");
save_dials(lay(3, 'mem', 'virt', 'cpu', 'disk3', 'disk1'));
check("order, 1 and 3 without 2, three per row", show(), "3: mem virt cpu disk3 disk1");
save_dials(lay(5, { id => 'disk2', name => "  Back\nups  " }, 'fs:/boot', 'all', 'disk2'));
check("name tidied, same disk twice allowed", show(), "5: disk2=Back ups fs:/boot all disk2");
save_dials(lay(5, 'cpu', 'cpu', 'bogus', 'disk', 'disk1;rm', 'fs:relative', "disk1\n", { id => ['x'] }, 'x', { id => 'mem', name => { a => 1 } }));
check("rubbish dropped, one cpu", show(), "5: cpu mem");
save_dials(lay(99, 'cpu')); check("per row at most 20", show(), "20: cpu");
save_dials(lay(0, 'cpu')); check("per row 0 becomes 5", show(), "5: cpu");
save_dials(lay('x', 'cpu')); check("per row text becomes 5", show(), "5: cpu");
save_dials(lay(4, map { "disk$_" } 1 .. 300));
check("300 dials stop at 200", scalar(@{get_dials()->{dials}}), 200);
check("not a layout is refused", save_dials([1]), 0);
check("and changed nothing", scalar(@{get_dials()->{dials}}), 200);
save_dials(lay(4, { id => 'cpu', name => "Caf\x{e9} \x{1F600}" }));
check("accents survive", get_dials()->{dials}[0]{name}, "Caf\x{e9} \x{1F600}");
save_dials(lay(4, { id => 'cpu', name => 'a' x 90 }));
check("long name cut at 40", length(get_dials()->{dials}[0]{name}), 40);
check("text size without a choice", get_dials()->{font}, 14);
save_dials({ %{lay(4, 'cpu')}, font => 20 }); check("text size is kept", get_dials()->{font}, 20);
save_dials({ %{lay(4, 'cpu')}, font => $_ }), check("text size '$_' becomes 14", get_dials()->{font}, 14) foreach ('99', '2', 'big', '14px;x');
save_dials(lay(4)); check("no dials at all", show(), "4: ");
save_dials(lay(4, 'cpu', { id => 'disk2', name => "Caf\x{e9}" }, 'disk1', { id => 'disk2', name => 'second' }, { id => 'fs:/', name => 'root' }));
check("names of disks for the pages, first one counts", do { my %n = disk_names(); join(' ', map { "$_=$n{$_}" } sort keys %n) }, "2=Caf\xc3\xa9");
$store{'/none/dials-alice'} = { layout => '{broken' };
check("damaged file: the standard", show(), "5: cpu mem virt disk1");
{ local $remote_user = '../../x'; check("odd user name stays in the folder", dials_file(), '/none/dials-..%2F..%2Fx'); }

done_testing();
