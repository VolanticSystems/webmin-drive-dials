use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';

require 'drive-dials-lib.pl'; ## no critic
our (%in, %text);

# acl_security_form(&options)
# Output HTML for editing security options for the drive-dials module
sub acl_security_form
{
my ($o) = @_;
print &ui_table_row($text{'acl_folders'},
	&ui_yesno_radio("folders", $o->{'folders'}));
}

# acl_security_save(&options)
# Parse the form for security options for the drive-dials module
sub acl_security_save
{
my ($o) = @_;
$o->{'folders'} = $in{'folders'};
}

1;
