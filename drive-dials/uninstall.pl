use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';

require 'drive-dials-lib.pl'; ## no critic

# module_uninstall()
# Called by Webmin before the module is deleted.
sub module_uninstall
{
&install_dials(0);
&set_nightly("");
}

1;
