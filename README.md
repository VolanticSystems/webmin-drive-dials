# Webmin disk overview

A small Webmin module that answers the question the Dashboard's disk dial
raises: *which disks, how full, and who is using them?*

In stock Webmin, a click on that dial opens a per-user quota table for `/`
only. With this module it opens a page that shows the drives, the
filesystems on them, and the largest users of the space.

![Storage tab: each set of drives with its filesystems, RAID level and usage](screenshots/storage.png)

![Who's using it tab: the largest users and the largest Virtualmin domains](screenshots/whos-using-it.png)

*User names, domains, the host name and its address in the screenshots are
replaced with example values. The figures are real.*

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
- A badge on each entry says whether it is counted on the Dashboard dial. See
  "Known limitation" below.

**Who's using it tab**

- The ten largest users on each counted filesystem that has quotas, with a
  link to the full Disk Quotas list.
- If Virtualmin is installed, the ten largest virtual servers, sub-servers
  included.

**On the Dashboard**

- A panel with the usage of the counted filesystems.
- A separate dial for spinning drives, if there are any, so a large, slow
  drive has its own figure. (Newer than the screenshots.)

## Known limitation

The *Counted* badges, the "Who's using it" tab and the Dashboard panel follow
Virtualmin's old setting "Filesystems to include in local disk space"
(`collect_fs`). Neither Webmin nor Virtualmin acts on that setting. On our
server three small local patches make it work, dial included; they change
files that belong to Webmin and Virtualmin, so they are not included here.

Webmin 2.680 added a proper setting: the Dashboard exclusions in the module
configuration of Disk and Network Filesystems
([webmin/webmin#2870](https://github.com/webmin/webmin/pull/2870)). **This
module does not read it yet.** On another server the badges can therefore
disagree with the dial. Reading that setting is the next step.

## Status

In daily use on one production server: AlmaLinux 10, Webmin 2.680, Virtualmin
8.3, two 512 GB NVMe SSDs in RAID and one 22 TB HDD. It has not been tested
anywhere else, and there is no packaged release. The drive grouping reads
`/sys`, so it is Linux only.

The code is public so that the Webmin maintainers can see all of it. Whether
a page like this belongs in Webmin itself is being discussed in
[webmin/webmin#2878](https://github.com/webmin/webmin/issues/2878). A version
for Webmin would read the new exclusions, and would be named `disk-usage`
itself instead of redirecting.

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
| `disk-focus/collect-fs-lib.pl` | drive grouping, SSD or HDD, RAID levels, the `collect_fs` setting |
| `disk-usage/` | the hidden redirect |
| `tests/` | the checks described below |

## Tests

The tests run on the server and read its real drives, quotas and Virtualmin
domains. Some expect our hardware (an NVMe pair and one HDD) and will fail
elsewhere.

| Test | What it checks |
|---|---|
| `test-disk-page-render.pl` | the figures on the page against Webmin's disk data, `repquota` and `virtualmin list-domains` |
| `test-hdd-dial.pl` | the dial for spinning drives against `df` |
| `test-dial-agreement.pl` | for seven values of `collect_fs`, that the storage marked *Counted* adds up to what the dial counts on our server |
| `test-panel-numbers.pl` | that the Dashboard panel uses the same rule for used space as the dial |
| `test-collect-fs.pl` | drive grouping, RAID labels, bind mounts and the settings form |
| `test-dial-route.pl` | the `disk-usage` module and the way back after saving; following the redirect itself needs a browser |

Some tests can be pointed at another copy of the code (`DF_PAGE`, `DF_DIR`,
`DF_LIB`, `HDD_SYSINFO`), to confirm that they fail on a version with the
fault they guard against.

## Licence

BSD 3-Clause, the same as Webmin. See [LICENSE](LICENSE).
