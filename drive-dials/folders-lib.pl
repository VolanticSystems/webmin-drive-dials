# folders-lib.pl
# What fills a disk: the size of every folder and large file, measured with du
# and kept in a file per filesystem, so that clicking down is instant.
# scan_folders, read_folders, folder_level and folder_trail make no Webmin
# calls. Loaded by drive-dials-lib.pl.

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
use Fcntl qw(:flock);
use Time::HiRes ();
our (%text, $module_var_directory);

# scan_folders(mount point, file, smallest) -> seconds taken, or nothing if it
# failed. Keeps whatever is at least smallest bytes. Stays on the one
# filesystem, reads only, and gives way to all other work.
sub scan_folders
{
my ($root, $file, $min) = @_;
my $start = time();
my @cmd = ('du', '-xa0', '--block-size=1', '--', $root);
foreach my $w ([ 'ionice', '-c3' ], [ 'nice', '-n', '19' ]) {
	unshift(@cmd, @$w) if (grep { -x "$_/$w->[0]" } split(/:/, $ENV{'PATH'} || '/bin:/usr/bin'));
	}
# errors are files that vanish meanwhile
open(my $du, '-|', 'sh', '-c', 'exec "$@" 2>/dev/null', 'sh', @cmd) || return;
my $all;
my $ok = open(my $out, '>', "$file.new");
chmod(0600, "$file.new") if ($ok);
{
	local $/ = "\0";
	while (my $l = <$du>) {
		my ($size, $path) = $l =~ /^(\d+)\t(.*)\0\z/s or next;
		$all = $size if ($path eq $root);
		print $out $l if ($ok && $size >= $min);
		}
	}
close($du);
if (!$ok || !defined($all)) {
	close($out) if ($ok);
	unlink("$file.new");
	return;
	}
my $secs = time() - $start;
print $out "$start $secs $min\tEND\0";
close($out) && rename("$file.new", $file) || return;
return $secs;
}

# read_folders(mount point, file) -> { root, time, secs, min, size => { path =>
# bytes }, in => { folder => [ paths ] } }, or nothing if not measured
sub read_folders
{
my ($root, $file) = @_;
open(my $f, '<', $file) || return;
my %d = ( 'root' => $root, 'size' => { }, 'in' => { } );
{
	local $/ = "\0";
	while (my $l = <$f>) {
		if ($l =~ /^(\d+) (\d+) (\d+)\tEND\0\z/) {
			@d{'time', 'secs', 'min'} = ($1, $2, $3);
			last;
			}
		my ($size, $path) = $l =~ /^(\d+)\t(.*)\0\z/s or next;
		$d{'size'}->{$path} = $size;
		next if ($path eq $root);
		my ($up) = $path =~ m{^(.*)/[^/]*\z}s;
		push(@{$d{'in'}->{$up eq '' ? '/' : $up}}, $path);
		}
	}
close($f);
return if (!$d{'time'} || !defined($d{'size'}->{$root}));
return \%d;
}

# folder_level(&data, path) -> what is directly in it, largest first, and the
# bytes of everything smaller together. Empty for a path that was not measured.
sub folder_level
{
my ($d, $path) = @_;
return ([ ], 0) if (!defined($d->{'size'}->{$path}));
my $rest = $d->{'size'}->{$path};
my @in = sort { $d->{'size'}->{$b} <=> $d->{'size'}->{$a} || $a cmp $b } @{$d->{'in'}->{$path} || [ ]};
$rest -= $d->{'size'}->{$_} foreach (@in);
return (\@in, $rest > 0 ? $rest : 0);
}

# folder_trail(&data, path) -> the folders above it, from the top, and itself
sub folder_trail
{
my ($d, $path) = @_;
my @rv = ($path);
while ($rv[0] ne $d->{'root'}) {
	my ($up) = $rv[0] =~ m{^(.*)/[^/]*\z}s;
	return () if (!defined($up));
	unshift(@rv, $up eq '' ? '/' : $up);
	}
return @rv;
}

# folders_file(mount point) -> where its sizes are kept
sub folders_file
{
my ($mount) = @_;
$mount =~ s/([^A-Za-z0-9_.-])/sprintf("%%%02X", ord($1))/ge;
return "$module_var_directory/folders-$mount";
}

# measure_all()
# Measures every disk, one after another. Returns 0 if that is already going on.
sub measure_all
{
open(my $lock, '>', "$module_var_directory/measuring") || return 0;
flock($lock, LOCK_EX | LOCK_NB) || return 0;
foreach my $s (&list_storages()) {
	foreach my $m (@{$s->{'mounts'}}) {
		my $f = $s->{'fs'}->{$m->[0]};
		# a big disk has many files; keep what matters on it
		my $min = ($f->{'total'} - $f->{'free'}) / 200000;
		$min = 1024 * 1024 if ($min < 1024 * 1024);
		&scan_folders($m->[0], &folders_file($m->[0]), int($min));
		}
	}
close($lock);
return 1;
}

# measuring() -> when the measuring that runs now was started, or 0
sub measuring
{
my $file = "$module_var_directory/measuring";
open(my $lock, '<', $file) || return 0;
return 0 if (flock($lock, LOCK_SH | LOCK_NB));
return (stat($file))[9];
}

# start_measuring()
# Measures in the background; the page does not wait for it.
sub start_measuring
{
return if (&measuring());
my $dir = &module_root_directory("drive-dials");
&system_logged("cd ".quotemeta($dir)." && setsid ".&get_perl_path()." ".
	       quotemeta("$dir/measure.pl")." >/dev/null 2>&1 </dev/null &");
for (my $i = 0; $i < 20 && !&measuring(); $i++) {
	Time::HiRes::usleep(100000);
	}
}

# nightly_job() -> the job in Webmin's own scheduler, if there is one
sub nightly_job
{
&foreign_require("webmincron");
return &webmincron::find_webmin_cron("drive-dials", "measure_nightly");
}

# set_nightly(time)
# Measures every night at a time like 0:30, or no longer if it is empty.
sub set_nightly
{
my ($time) = @_;
my $job = &nightly_job();
if ($time =~ /^(\d{1,2}):(\d\d)$/ && $1 < 24 && $2 < 60) {
	$job ||= { 'module' => 'drive-dials', 'func' => 'measure_nightly' };
	($job->{'hours'}, $job->{'mins'}) = ($1 + 0, $2 + 0);
	$job->{'days'} = $job->{'months'} = $job->{'weekdays'} = '*';
	&webmincron::create_webmin_cron($job);
	}
elsif ($job) {
	&webmincron::delete_webmin_cron($job);
	}
}

# folder_url(&storage, mount, path) -> address of the page of a folder, as HTML
sub folder_url
{
my ($s, $mount, $path) = @_;
return &html_escape(&get_webprefix()."/drive-dials/folders.cgi?disk=$s->{'num'}".
		    "&mount=".&urlize($mount)."&path=".&urlize($path));
}

# folder_table(&storage, mount, path, [rows]) -> HTML: what is in this folder.
# With rows it is a short list, with a link to the whole one.
sub folder_table
{
my ($s, $mount, $path, $rows) = @_;
my $d = &read_folders($mount, &folders_file($mount));
return "<p>$text{'folders_never'}</p>\n" if (!$d);
my @trail = defined($d->{'size'}->{$path}) ? &folder_trail($d, $path) : ();
return "<p>$text{'folders_gone'}</p>\n" if (!@trail);
my $rv = "<p style='font-size:15px'>";
foreach my $t (@trail) {
	my $n = &html_escape($t eq $mount ? $t : ($t =~ m{([^/]*)\z}s)[0]);
	$rv .= $t eq $path ? "<b>$n</b>"
			   : "<a href='".&folder_url($s, $mount, $t)."'>$n</a> &rsaquo; ";
	}
$rv .= ": ".&nice_size($d->{'size'}->{$path})."</p>\n";
my ($in, $rest) = &folder_level($d, $path);
my $all = $d->{'size'}->{$path} || 1;
$rv .= &ui_columns_start([ $text{'folders_name'}, $text{'folders_size'},
			   $text{'folders_share'} ]);
my $max = $rows || 200;
my @show = @$in > $max ? @$in[0 .. $max - 1] : @$in;
$rest += $d->{'size'}->{$_} foreach (@$in[@show .. $#$in]);
foreach my $p (@show) {
	my $n = &html_escape(($p =~ m{([^/]*)\z}s)[0]);
	my $dir = $d->{'in'}->{$p} || (!-l $p && -d $p);
	$rv .= &folder_row($dir ? "<a href='".&folder_url($s, $mount, $p)."'><b>$n</b>/</a>"
				: $n, $d->{'size'}->{$p}, $all);
	}
if ($rest) {
	$rv .= &folder_row("<i>".(@show ? $text{'folders_rest'}
					: $text{'folders_small'})."</i>", $rest, $all);
	}
$rv .= &ui_columns_end();
if ($rows && @show < @$in) {
	$rv .= "<p><a href='".&folder_url($s, $mount, $path)."'>".
	       &text('folders_all', scalar(@$in))."</a></p>\n";
	}
return $rv;
}

# folder_row(name as HTML, bytes, bytes of the whole folder) -> HTML
sub folder_row
{
my ($name, $size, $all) = @_;
my $pc = $size * 100 / $all;
return &ui_columns_row([ $name, &nice_size($size),
	"<div style='display:inline-block;width:120px;height:10px;margin-right:8px;".
	"background:#ddd;border-radius:3px'><div style='width:".int($pc)."%;height:10px;".
	"background:#3a7;border-radius:3px'></div></div>".sprintf("%.1f%%", $pc) ]);
}

# measure_form(&storage, mount, path) -> HTML: when it was measured, and the
# buttons to do it again
sub measure_form
{
my ($s, $mount, $path) = @_;
my $d = &read_folders($mount, &folders_file($mount));
my $busy = &measuring();
my $job = &nightly_job();
my $rv = "<p>";
if ($d) {
	$rv .= &text('folders_when', &make_date($d->{'time'}),
		     $d->{'secs'} < 120 ? &text('folders_secs', $d->{'secs'})
			: &text('folders_mins', int($d->{'secs'} / 60 + 0.5)),
		     &nice_size($d->{'min'}));
	}
$rv .= " ".&text('folders_busy', &make_date($busy)) if ($busy);
$rv .= "</p>\n";
$rv .= &ui_form_start(&get_webprefix()."/drive-dials/folders.cgi", "post").
       &ui_hidden("apply", 1).&ui_hidden("disk", $s->{'num'}).
       &ui_hidden("mount", $mount).&ui_hidden("path", $path).
       &text('folders_nightly', &ui_textbox("nightly",
		$job ? sprintf("%d:%02d", $job->{'hours'}, $job->{'mins'}) : "", 6))." ".
       &ui_form_end([ [ "night", $text{'save'} ],
		      $busy ? () : ([ "now", $text{'folders_now'} ]) ]);
return $rv;
}

1;
