# Drive Dials for Webmin

**Every disk gets its own dial on the Webmin and Virtualmin Dashboard. Click one, and see what is filling it.**

![Webmin](https://img.shields.io/badge/Webmin-2.680%2B-orange)
![Platform](https://img.shields.io/badge/platform-Linux-green)
![Perl](https://img.shields.io/badge/Perl-strict-blue)
[![Tests](https://github.com/VolanticSystems/webmin-drive-dials/actions/workflows/tests.yml/badge.svg)](https://github.com/VolanticSystems/webmin-drive-dials/actions/workflows/tests.yml)
[![License](https://img.shields.io/badge/license-BSD--3--Clause-lightgrey)](LICENSE)

![The Dashboard with a dial for each disk, and the editor open below it](screenshots/dial-editor.png)

## The problem

The Webmin Dashboard has four fixed dials. The one for disk space adds every
local disk together, so on a server with 1 TB of fast SSD and a 22 TB hard disk
it shows one percentage. The SSDs can be full while the dial says 25%.

And when a disk does fill up, the next question is always the same: *with what?*
Answering it has meant a terminal and a series of `du` commands.

## What Drive Dials does

**A Dashboard you arrange yourself.** A gear beside "System Information" opens an
editor on the spot. Add, move, rename and remove dials, choose the text size, and
set how many go in a row. A dial can show the CPU, real or virtual memory, one
disk, all disks together, or a single filesystem such as `/boot`. Every user has
their own arrangement.

**From "it is full" to "this is why" in a few clicks.** A disk dial opens the page
of that disk: its drives and RAID layout, its filesystems, its largest users and
Virtualmin domains, and its largest folders. Click a folder to go into it, as deep
as you like. The sizes are measured in the background at the lowest priority, on
demand or every night, so browsing them is instant.

![Looking inside a folder: the largest items first, with their share](screenshots/folders.png)

**A total that means something.** Choose which disks count in the Dashboard's
"Local disk space" line. This puts a simple page in front of Webmin's own setting
for it.

![Choosing which filesystems the Local disk space line counts](screenshots/local-disk-space.png)

## Designed to be a good guest

**It changes no file of Webmin, Virtualmin or the theme.** There is nothing to
patch and nothing for an update to overwrite. Uninstalling takes out its script
and its scheduled job.

**It fails safely.** If the module does not answer, or a new version of the theme
changes what the script relies on, the Dashboard shows its normal four dials.

**It understands real storage.** Drives that work together in RAID, LVM or btrfs
are one disk, because half of a striped pair is not a meaningful unit. A ZFS pool
is one disk too. A disk keeps its number and its name when another is added,
pulled or renamed by the kernel.

**It is ready for translation.** Every text, including those in the browser script,
is in the language file.

## Install

1. Download `drive-dials.wbm.gz` from
   [Releases](https://github.com/VolanticSystems/webmin-drive-dials/releases).
2. In Webmin, open **Webmin Configuration**, then **Webmin Modules**, and install
   the file.
3. Reload Webmin in the browser. The gear is beside "System Information".

Or on the command line:

```sh
/usr/share/webmin/install-module.pl drive-dials.wbm.gz     # Debian, Ubuntu
/usr/libexec/webmin/install-module.pl drive-dials.wbm.gz   # RHEL, AlmaLinux, Rocky
```

To build the package from source, run `sh make-package.sh`.

To remove it, delete the modules *Drive Dials* and *Disk Usage* on the same page.
Your saved arrangement stays in `/etc/webmin/drive-dials`, and "Local disk space"
keeps counting what you chose.

### Requirements

- Linux, with Webmin and Authentic Theme, its default theme
- Webmin 2.680 or newer to choose what "Local disk space" counts; the rest does
  not depend on it, but has not been tested on older versions

## How it works

| Part | What it does |
|---|---|
| `drive-dials/dials.js` | Draws the dials and the editor. Installed between two marked lines in `/etc/webmin/authentic-theme/scripts.js`, the file Authentic Theme provides for local scripts. Anything else in that file stays. |
| `drive-dials/dials.cgi` | Gives the script its figures and saves each user's dials |
| `drive-dials/index.cgi` | The page of a disk |
| `drive-dials/folders.cgi` | The page of a folder |
| `drive-dials/count.cgi` | What "Local disk space" counts |
| `drive-dials/storage-lib.pl` | Finds drives, RAID levels and filesystems from `/sys` and `/proc` |
| `drive-dials/folders-lib.pl` | Measures folders with `du`, and reads the results |
| `disk-usage/` | A small hidden module. Authentic Theme opens a module of this name when its own disk dial is clicked; this one leads to Drive Dials. |

Outside its own directories, the module writes to three places: the script file
above, Webmin's setting for "Local disk space" when you press Save on that page,
and Webmin's own scheduler if you ask for nightly measuring.

Folder names can be sensitive. Access to them is a separate option in Webmin's
access control for the module.

## Quality

The module follows the conventions of the Webmin source tree: its code style, its
language files, its access control and its test layout. The tests use `Test::More`
and run Webmin's own `perlcritic` profile.

```sh
prove -r drive-dials/t                               # changes nothing, needs no Webmin
DRIVE_DIALS_LIVE=1 prove -r drive-dials/t/live.t     # as root, on a server that has it
```

More than 80 checks cover, among others, disk detection on twelve made-up machines
(virtual disks, RAID, btrfs, ZFS, containers), damaged and hostile input, and what
the module writes outside its own directories.

| Tested on | Webmin | How |
|---|---|---|
| AlmaLinux 10 with Virtualmin 8.3 | 2.680 | In daily use on a production server, and checked in the browser |
| Debian 12, clean install | 2.691 | Installation and automated tests |

ZFS and btrfs are covered by the made-up machines only. Reports from real ones are
welcome.

## For Webmin maintainers

`drive-dials/` is laid out so that it can be dropped into the Webmin tree as it is.
The one part that would be better inside Authentic Theme is the script that draws
the dials: the theme builds that row itself, and a small way for modules to add
dials to it would replace most of `dials.js`. I would be glad to do that work.

The discussion is in
[webmin/webmin#2878](https://github.com/webmin/webmin/issues/2878).

## Contributing

Issues and pull requests are welcome. Please run `prove -r drive-dials/t` first,
and add new texts to `drive-dials/lang/en`.

## About the author

Drive Dials is designed and maintained by **Bob McLaughlin** of
[Volantic Systems](https://volantic.systems), an independent data, AI and
infrastructure consultancy in Amsterdam. It started the way our tools usually do:
a production server had a question its dashboard could not answer.

Earlier contributions to this ecosystem, all merged:

- [webmin/webmin#2766](https://github.com/webmin/webmin/pull/2766): the right
  certificate for every host name on all of Webmin's SSL listeners
- [virtualmin/virtualmin-gpl#1236](https://github.com/virtualmin/virtualmin-gpl/pull/1236):
  conflicting Dovecot SSL configuration
- [virtualmin/virtualmin-gpl#1308](https://github.com/virtualmin/virtualmin-gpl/pull/1308):
  removal of a disk space option that no longer did anything

Also by Volantic Systems:
[FirewallD Rich Rules for Webmin](https://github.com/VolanticSystems/webmin-rich-rules)
and [Trace Anywhere](https://github.com/VolanticSystems/trace-anywhere).

## License

BSD 3-Clause, the same as Webmin. See [LICENSE](LICENSE).
