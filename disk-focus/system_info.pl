do 'disk-focus-lib.pl';

# list_system_info(&data, &in, &modskip)
# Contributes a dashboard panel with the filesystems the disk dial counts,
# and a dial for the spinning drives if there are any.
sub list_system_info
{
my @disks = &list_focus_disks();
my @hdd = &list_hdd_groups();
return () if (!@disks && !@hdd);

&load_theme_library();

my ($total, $used, $free, $pc) = &focus_totals(\@disks);

# Open by default.
my $open = 1;

my @chart;
foreach my $d (@disks) {
	my $dpc = $d->{'used_percent'};
	push(@chart, {
		'desc'  => "<tt>$d->{'dir'}</tt>",
		'chart' => [ 100, $dpc, 0 ],
		'value' => &text('df_outof',
				 &nice_size($d->{'used'}),
				 &nice_size($d->{'total'}),
				 $dpc),
		});
	}

my $header;
if (!@disks) {
	$header = $text{'df_none'};
	}
elsif (@disks > 1) {
	$header = &text('df_header_multi', scalar(@disks),
			&nice_size($used), &nice_size($total), $pc);
	}
else {
	$header = &text('df_header_one', $disks[0]->{'dir'},
			&nice_size($free));
	}

my @rv = ({ 'type'   => 'chart',
	    'id'     => 'disk_focus',
	    'desc'   => $text{'df_title'},
	    'open'   => $open,
	    'header' => $header,
	    'chart'  => \@chart });

# A round dial for the spinning bulk drive(s), drawn as
# inline SVG (the theme's four top dials are fixed; a module may only add
# sections, and the theme strips scripts from them, so no JS gauge).
if (@hdd) {
	push(@rv, { 'type' => 'html',
		    'id'   => 'disk_focus_hdd',
		    'desc' => $text{'hdd_title'},
		    'open' => 1,
		    'html' => join("", map { &hdd_dial_html($_) } @hdd) });
	}
return @rv;
}

# hdd_dial_html(&group) -> one round dial with its caption, like the stock
# dials: grey track, coloured arc (green, amber from 75%, red from 90%).
sub hdd_dial_html
{
my ($g) = @_;
my $pc  = $g->{'used_percent'};
my $r   = 54;
my $c   = 2 * 3.14159265358979 * $r;
my $arc = sprintf("%.2f", $c * $pc / 100);
my $len = sprintf("%.2f", $c);
my $col = $pc >= 90 ? '#d9534f' : $pc >= 75 ? '#f0ad4e' : '#5cb85c';
my $dirs = join(" ", map { "<tt>".&html_escape($_)."</tt>" } @{$g->{'dirs'}});
return "<div class='disk-focus-hdd' style='display:inline-block;text-align:center;".
       "margin:10px 30px;vertical-align:top'>".
       "<svg width='130' height='130' viewBox='0 0 130 130' role='img' ".
       "aria-label='".&html_escape("$pc% used")."'>".
       "<circle cx='65' cy='65' r='$r' fill='none' stroke='#e2e2e2' stroke-width='9'/>".
       "<circle cx='65' cy='65' r='$r' fill='none' stroke='$col' stroke-width='9' ".
       "stroke-dasharray='$arc $len' transform='rotate(-90 65 65)'/>".
       "<text x='65' y='72' text-anchor='middle' font-size='26' ".
       "fill='currentColor'>$pc%</text></svg>".
       "<div style='font-size:12px;line-height:1.5'>$g->{'label'} $dirs<br>".
       &text('hdd_outof', &nice_size($g->{'used'}), &nice_size($g->{'total'}),
	     &nice_size($g->{'free'})).
       "</div></div>";
}

1;
