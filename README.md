# Drive Dials for Webmin

**Every disk gets its own dial on the Webmin and Virtualmin Dashboard. Click one, and see what is filling it.**

[![Release](https://img.shields.io/github/v/release/VolanticSystems/webmin-drive-dials)](https://github.com/VolanticSystems/webmin-drive-dials/releases)
[![Tests](https://github.com/VolanticSystems/webmin-drive-dials/actions/workflows/tests.yml/badge.svg)](https://github.com/VolanticSystems/webmin-drive-dials/actions/workflows/tests.yml)
![Webmin](https://img.shields.io/badge/Webmin-2.680%2B-orange)
![Platform](https://img.shields.io/badge/platform-Linux-green)
[![License](https://img.shields.io/badge/license-BSD--3--Clause-lightgrey)](LICENSE)

![Half a minute of Drive Dials: adding and arranging dials, then opening a disk and its folders](screenshots/drive-dials.gif)

## The problem

The Webmin Dashboard has four fixed dials, and the one for disk space adds every
local disk together. Take a server with 1 TB of SSD for the system and a 22 TB
hard disk for archives. Its SSDs can be completely full while the dial reads 25%.

And when a disk does fill up, the next question is always the same: *with what?*
Until now, answering it meant leaving the Dashboard for a terminal and a series
of `du` commands.

## What Drive Dials does

**A Dashboard you arrange yourself.** A gear beside "System Information" opens an
editor on the spot. Add, move, rename and remove dials, choose the text size, and
set how many go in a row. A dial can show the CPU, real or virtual memory, one
disk, all disks together, or a single filesystem such as `/boot`. Every user has
their own arrangement.

![The Dashboard with a dial for each disk, and the editor open below it](screenshots/dial-editor.png)

**From "it is full" to "this is why" in a few clicks.** A disk dial opens the page
of that disk: its drives and RAID layout, its filesystems, its largest users and
Virtualmin domains, and its largest folders. Click a folder to go into it, as deep
as you like.

![Looking inside a folder: the largest items first, with their share](screenshots/folders.png)

**A total that means something.** Choose which disks count in the Dashboard's
"Local disk space" line. Webmin 2.680 added a setting for this; Drive Dials puts
a page with checkboxes in front of it.

![Choosing which filesystems the Local disk space line counts](screenshots/local-disk-space.png)

## Design decisions

These are the choices that shaped it, and the reasons behind them.

**No patches.** The first attempt at this, in the summer of 2026, was a patch to
one of Webmin's own files. The next Webmin upgrade quietly overwrote it. So this
version changes no file of Webmin, Virtualmin or the theme. The script that draws
the dials lives in the file Authentic Theme provides for local scripts, and
uninstalling takes it out again.

**The stock Dashboard is the fallback.** The script depends on how the theme
builds its page, and a future version of the theme may build it differently. If
anything the script needs is missing, or the module does not answer, it touches
nothing and the normal four dials are shown.

**A disk is what its owner would call a disk.** Drives that work together in
RAID, LVM or btrfs are one disk, because half of a striped pair is not a
meaningful unit. A ZFS pool is one disk too. Each disk is remembered by the
identity of its filesystems, so it keeps its number and its name when the kernel
renames a device or another disk is added or pulled.

**Measure once, browse instantly.** Walking millions of files is too slow for a
page, so folder sizes are measured in the background at the lowest CPU and disk
priority, on demand or every night. On the server this was written for, two
million files on NVMe take under 20 seconds, and a first pass over the hard disk
took about two minutes. Only what is large enough to matter is kept by name,
which holds the results for a 22 TB disk to a few megabytes.

**Arrangements belong to people.** Each user has their own dials. A hosting
customer and the administrator do not have to agree on what matters.

## What testing found

Three defects were found and fixed before the first release. They are listed
here because they show what the tests are for.

- **On a freshly installed Webmin, the dials never appeared.** The theme creates
  its settings directory only when it is first used, and the installer assumed
  it was there. Found by installing on a clean Debian machine instead of only on
  the server the module grew up on.
- **Nightly measuring was scheduled, and silently did nothing.** Webmin protects
  its pages against requests forged by other websites. The background job
  inherited enough of a web request's environment to be taken for one, and was
  refused. Found by letting the real scheduler run it, instead of trusting a run
  by hand.
- **Removing the CPU dial also removed the disk dials.** A leftover from a
  rename. Found by clicking through every button in a browser.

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
- Webmin 2.680 or newer to choose what "Local disk space" counts. The rest does
  not depend on that version, but has not been tested on older ones.

## How it works

| Part | What it does |
|---|---|
| `drive-dials/dials.js` | Draws the dials and the editor. Installed between two marked lines in `/etc/webmin/authentic-theme/scripts.js`. Anything else in that file stays. |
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

## Security

- **Folder names can be sensitive.** Seeing them is a separate permission in
  Webmin's access control for the module, and the measured results are readable
  by root only.
- **Saving needs more than a link.** Dials are saved only by a request carrying a
  header that another website cannot send, and what is saved is checked field by
  field.
- **A folder page reads no path it is given.** The path in the address is only
  looked up in the measured results.
- **Measuring only reads,** and stays on the filesystem it was asked to measure.

## Quality

The module follows the conventions of the Webmin source tree: its code style, its
language files, its access control and its test layout. Every text, including
those in the browser script, is in the language file, ready for translation. The
tests use `Test::More` and run Webmin's own `perlcritic` profile.

```sh
prove -r drive-dials/t                               # changes nothing, needs no Webmin
DRIVE_DIALS_LIVE=1 prove -r drive-dials/t/live.t     # as root, on a server that has it
```

The 88 checks cover, among others, disk detection on twelve simulated machines
(virtual disks, RAID, btrfs, ZFS, containers), damaged and hostile input, and
what the module writes outside its own directories.

| Tested on | Webmin | How |
|---|---|---|
| AlmaLinux 10 with Virtualmin 8.3 | 2.680 | In daily use on a production server, and checked in the browser |
| Debian 12, clean install | 2.691 | Installation and automated tests |

### Limits, stated plainly

- Linux only, and the dials need Authentic Theme.
- Folder sizes are a measurement, not a live view. The page says when they were
  taken.
- Not yet checked: the dark palette, a phone, the dials in a browser on Webmin
  2.691, and real ZFS or btrfs machines. Those two are covered by the simulated
  machines only. Reports are welcome.

## For Webmin maintainers

`drive-dials/` follows the layout of a core module, so that taking it into the
Webmin tree would be little work. The part that belongs in Authentic Theme is the
script that draws the dials: the theme builds that row itself, and a small way
for modules to add dials to it would replace most of `dials.js`. I would be glad
to write that.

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

Earlier work in this ecosystem, all merged upstream:

- [webmin/webmin#2766](https://github.com/webmin/webmin/pull/2766): Webmin
  served the wrong SSL certificate for host names on dedicated IP addresses
- [virtualmin/virtualmin-gpl#1236](https://github.com/virtualmin/virtualmin-gpl/pull/1236):
  a Dovecot configuration conflict that silently broke IMAP and POP3 over TLS
  for domains with a dedicated IP address
- [virtualmin/virtualmin-gpl#1308](https://github.com/virtualmin/virtualmin-gpl/pull/1308):
  removal of a disk space setting that had done nothing for years

Also by Volantic Systems:
[FirewallD Rich Rules for Webmin](https://github.com/VolanticSystems/webmin-rich-rules)
and [Trace Anywhere](https://github.com/VolanticSystems/trace-anywhere).

If your infrastructure has a question like this one,
[get in touch](https://volantic.systems/contact).

## License

BSD 3-Clause, the same as Webmin. See [LICENSE](LICENSE).
