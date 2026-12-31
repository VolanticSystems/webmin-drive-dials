#!/usr/bin/perl
# Forwards to Drive Dials.
#
# Authentic Theme sends a click on the disk dial of the Dashboard to
# /disk-usage when a module of that name is available, and to the Disk Quotas
# list otherwise. Webmin ships no such module, so this hidden one takes the name
# and forwards, with no change to the theme.

BEGIN { push(@INC, ".."); };
use strict;
use warnings;
use WebminCore;
&init_config();

# Back to the page the theme would have opened, if only this module is left
&redirect(&foreign_exists("drive-dials") ? "/drive-dials/"
					 : "/quota/list_users.cgi?dir=%2F");
