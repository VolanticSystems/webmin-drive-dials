use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';

do 'drive-dials-lib.pl';
our (%text);

# list_system_info(&data, &in, &modskip)
# Contributes a Dashboard panel with the filesystems the disk total counts.
sub list_system_info
{
my @disks = &list_counted_disks();
return () if (!@disks);

&load_theme_library();

my ($total, $used, $free, $pc) = &counted_totals(\@disks);

my @chart;
foreach my $d (@disks) {
	my $dpc = $d->{'used_percent'};
	push(@chart, {
		'desc'  => "<tt>".&html_escape($d->{'dir'})."</tt>",
		'chart' => [ 100, $dpc, 0 ],
		'value' => &text('panel_outof',
				 &nice_size($d->{'used'}),
				 &nice_size($d->{'total'}),
				 $dpc),
		});
	}

my $header;
if (@disks > 1) {
	$header = &text('panel_header_multi', scalar(@disks),
			&nice_size($used), &nice_size($total), $pc);
	}
else {
	$header = &text('panel_header_one', &html_escape($disks[0]->{'dir'}),
			&nice_size($free));
	}

return ({ 'type'   => 'chart',
	    'id'     => 'drive_dials',
	    'desc'   => $text{'panel_title'},
	    'open'   => 1,
	    'header' => $header,
	    'chart'  => \@chart });
}

1;
