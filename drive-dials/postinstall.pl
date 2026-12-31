use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';

require 'drive-dials-lib.pl'; ## no critic

# module_install()
# Called by Webmin after the module was installed or updated.
sub module_install
{
&install_dials(1);
}

1;
