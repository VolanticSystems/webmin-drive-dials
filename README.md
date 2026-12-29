# Webmin disk overview

A small Webmin module that answers the question the Dashboard's disk dial
raises: *which disks, how full, and who is using them?*

In stock Webmin, a click on that dial opens a per-user quota table for `/`
only. With this module it opens a page that shows the drives, the
filesystems on them, and the largest users of the space.

![Storage tab: each set of drives with its filesystems, RAID level and usage](screenshots/storage.png)

![Who's using it tab: the largest users and the largest Virtualmin domains](screenshots/whos-using-it.png)

*User names, domains, the host name and its address in the screenshots are
replaced with example values. The figures are real. The screenshots are from the
earlier version (see Status); the line above the drives reads differently now.*

## What it shows

**Storage tab**

- Drives that are used together (an mdraid or LVM set) are one entry, because
  half of a striped pair is not a meaningful unit. Each entry shows the drive
  models, their size, and whether they are SSD or HDD.
- Under each entry are its filesystems, with RAID level ("RAID1 (mirrored)",
  "RAID0 (striped, no redundancy)"), type and usage. Bind mounts of the same
  device are not listed twice.
- Used space is total minus free, the way the Dashboard dial counts it. The
  blocks ext4 reserves for root count as used, so for the same filesystems the
  page and the dial show the same percentage.
- A badge on each entry says whether the Dashboard dial counts it, fully,
  partly or not at all. The badge links to the setting that decides this.

**Who's using it tab**

- The ten largest users on each counted filesystem that has quotas, with a
  link to the full Disk Quotas list.
- If Virtualmin is installed, the ten largest virtual servers, sub-servers
  included.

**On the Dashboard**

- A panel with the usage of the counted filesystems.
- A separate dial for spinning drives, if there are any, so a large, slow
  drive has its own figure. (Not in the screenshots.)

## What the dial counts

Since version 2.680, Webmin can leave filesystems out of the Dashboard's disk
total ([webmin/webmin#2870](https://github.com/webmin/webmin/pull/2870)). The
fields are in the module configuration of Disk and Network Filesystems:
filesystem types, mount points, or a regular expression.

This module has no such setting of its own. It asks Webmin's own filter which
filesystems count, and uses the answer for the badges, the "Who's using it"
tab and the Dashboard panel. The dial for spinning drives ignores the
exclusions on purpose: it is there for the drives that were left out.

On a Webmin older than 2.680 everything counts, as it does on the dial, and
the badges are not links.

Authentic Theme keeps a copy of the Dashboard. After a change of the setting,
the page is right at once; the dial follows when the Dashboard refreshes.

## Status

Written for one production server: AlmaLinux 10, Webmin 2.680, Virtualmin 8.3,
two 512 GB NVMe SSDs in RAID and one 22 TB HDD. An earlier version has been in
daily use there since October 2026. That version followed a workaround from
before Webmin had the setting. The version here follows the setting itself. It
passes the tests below on that server, but it is not in daily use yet.

It has not been tested anywhere else, and there is no packaged release. The
drive grouping reads `/sys`, so it is Linux only.

The code is public so that the Webmin maintainers can see all of it. Whether
a page like this belongs in Webmin itself is being discussed in
[webmin/webmin#2878](https://github.com/webmin/webmin/issues/2878). A version
for Webmin would be named `disk-usage` itself instead of redirecting.

## How the dial opens this page

Authentic Theme sends a click on the disk dial to `/disk-usage` if a module of
that name exists. Webmin does not ship one, so `disk-usage/` is a hidden
module that takes the name and redirects to `disk-focus/`. The theme itself
is not changed.

## Files

| Path | What it is |
|---|---|
| `disk-focus/index.cgi` | the page with the two tabs |
| `disk-focus/system_info.pl` | the Dashboard panel and the dial for spinning drives |
| `disk-focus/disk-focus-lib.pl` | which filesystems are counted, and their totals |
| `disk-focus/storage-lib.pl` | drive grouping, SSD or HDD, RAID levels |
| `disk-usage/` | the hidden redirect |
| `tests/` | the checks described below |

## Tests

The tests run on the server and read its real drives, quotas and Virtualmin
domains. Some expect our hardware (an NVMe pair and one HDD) and will fail
elsewhere.

| Test | What it checks |
|---|---|
| `test-disk-page-render.pl` | the figures on the page against Webmin's disk data, `repquota` and `virtualmin list-domains`, and the badges under five exclusion settings |
| `test-exclusions.pl` | what counts under nine exclusion settings, against a written list, `df` and Webmin's own Dashboard total; also a Webmin without the setting |
| `test-hdd-dial.pl` | the dial for spinning drives against `df`, and that exclusions do not remove it |
| `test-panel-numbers.pl` | the figures in the Dashboard panel against `df` |
| `test-storage-groups.pl` | drives, sizes and SSD or HDD against `lsblk`; grouping, RAID labels and bind mounts |
| `test-dial-route.pl` | the `disk-usage` module, the link to the setting and the way back after saving; following the redirect itself needs a browser |

The tests change exclusion settings in their own memory only, never in Webmin's
configuration. `DF_DIR` points a test at another copy of the module, to confirm
that it fails on a version with the fault it guards against.

## Licence

BSD 3-Clause, the same as Webmin. See [LICENSE](LICENSE).
