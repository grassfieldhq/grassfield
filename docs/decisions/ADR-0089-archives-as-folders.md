# ADR-0089: An archive opened as a folder is read by KIO's worker, once it has been measured

Status: Proposed · Date: 2026-12-25 · Decider: owner (line E3.5 of the Files plan: « Parcourir sans extraire (module `archive` de `kio-extras`, déjà
installé) »), means by the implementer · Related: cahier des charges R-6.13.3, R-6.13.5, R-6.13.6, R-6.13.12, ADR-0029 (Compress and Expand), ADR-0011 and
ADR-0063 (what Files opens), Files audit of 25 December 2026, E3.5 · Number: 0089

## Context

Files expands an archive next to itself. To see what one holds, or to take one file out of it, all of it is written on the disk. `kio-extras`, already a
dependency (the thumbnails), brings a worker that lists an archive under an address of its own (`zip:`, `tar:`, `sevenz:`) and gives its items one by one. Every view of
Files works on such an address as it is.

Archives are received files. The worker runs in a process of its own, so a damaged archive does not take Files down. Its library has one habit that matters: a compressed
tar is first written whole, unpacked, in the temporary folder, whatever its size. That folder is in memory on Arch. An archive of a few kilobytes can hold
gigabytes of nothing.

## Decision

1. **KIO's worker lists and reads the archive.** Files adds the way in (Open as Folder), a setting, the path that leads back to the folder the archive is in,
   and what follows.
2. **The archive is measured before** (`ArchiveFolder::look`, on a worker thread). For a compressed tar, `bsdcat` unpacks it and its output is counted, then thrown away. Over 2 GiB,
   or over what the temporary folder has left less 64 MiB, it is killed and the archive isn't opened. The archive's own table is not believed: what follows the end
   it announces is unpacked too. A zip under a password is told by the flags of its table. `bsdcat` is part of `libarchive`, already a dependency.
3. **Every way in goes through it**: a tab brought back at launch, an address given to `grassfield-files`, a folder of the archive opened in a new window. The answer is kept as long as the archive's inode,
   size and date are the same.
4. **An item is opened from a copy** (`LocalCopy`): alone in a folder of mode 0700 in the cache, read-only, stopped when the disk is about to be full. The copy, not the
   address, goes through what decides for any file (`LaunchGuard`): a program is never opened from there. Without the copy KIO's own helper would fetch the item, and offer
   to send back changes that have nowhere to go.
5. **The archive's download marks** go on what is copied or opened out of it. When that fails for an item to be opened, it isn't.
6. **Glance lists an archive** without KIO: it has no worker, and the list alone is wanted. `bsdtar -tv` gives it inside the sandbox of ADR-0085 and ADR-0087 (`apps/confine.h`),
   with its own bounds (`docs/specs/preview.md`, P19). Files doesn't use this list: it would be a second way to say what an archive holds, which could
   not open or copy an item.
7. Opening an archive still expands it. The habit stays; the setting is there for those who prefer the other.

## Set aside

- A listing of Files' own, from `bsdtar -t`: one more model beside KIO's, with its own copies, drags and views.
- Mounting the archive (FUSE): a dependency, and a mount to clean up.
- Trusting the table of a compressed tar: measured in the tests, 64 MiB after the end it announces are unpacked all the same.
- Writing in an archive: the worker can't, and an archive made again for each change can be lost half-way.

## Consequences

- A compressed tar is unpacked twice to be opened, once to be counted. For 500 MB of text that compresses badly (an archive of 380 MB), counting took 15 s
  with `xz`, 2.2 s with `gz` and 0.6 s with `zst` in the bench of the audit. The view turns meanwhile, and leaving it stops the count. A zip or a 7z has none of this.
- An archive on a server is not opened as a folder: KIO's worker wants a file.
- An item under a link that leaves the archive can't be opened: the worker refuses it.
- Dragging an item to an application other than Files gives it an address that few of them read.
