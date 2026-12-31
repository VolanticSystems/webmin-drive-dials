# Changelog

## 1.0 (December 31, 2026)

First release as Drive Dials. It replaces the earlier Webmin disk overview module
in this repository.

* Add a dial for every disk, all disks together, or a single filesystem
* Add an editor on the Dashboard to add, move, rename and remove dials, and to set the text size and the number of dials per row, for each user
* Add a page for every disk, with its drives, RAID layout, filesystems, largest users and largest Virtualmin domains
* Add browsing of the largest folders and files, measured on demand or every night
* Add a page to choose what "Local disk space" on the Dashboard counts, using the setting of Webmin 2.680
* Add support for btrfs over several drives, ZFS pools and containers
* Add a permission for who may see folder sizes
* Add translation support: every text is in the language file
