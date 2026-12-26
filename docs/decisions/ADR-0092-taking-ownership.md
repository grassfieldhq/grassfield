# ADR-0092: Files makes an item its person's, through polkit

Status: Proposed · Date: 2026-12-26 · Decider: owner (line E3.9 of the Files plan: « Accès administrateur », with a security review), means by the
implementer · Related: ADR-0028 (this ADR replaces its option 2; its option 1 stays as built), R12, ADR-0019 (run mode), cahier des charges R-6.13.2,
R-6.13.3, R-6.13.7, R-6.13.8, R-6.13.9, R-6.13.12, Files audit of 25 December 2026, E3.9 · Number: 0092

## Context

A folder copied with `sudo`, a disk that another computer wrote, a file a container left: they belong to the system or to someone else. The person can't change, move or
delete them, and Files can only say that it takes an administrator, "which Files doesn't offer yet".

ADR-0028 designed a way: `pkexec` runs the system's own `chown` and `chmod` on an item that Files has pinned, and nothing of Grassfield runs as root. It waited for a
measure (does `pkexec` give its standard input to what it runs?) and for a review. The measure is made, with the versions of the owner's machine (polkit 127,
coreutils 9.11) and with the current ones (128, 9.12), against a real polkit daemon in the test bench. The review came back with a FAIL (see "Review history"): a `chmod -R` that
root runs in a folder someone else can write to can be made to give a setuid root program. This ADR does less, and what it leaves out is what was dangerous.

## Decision

1. **One thing: the item becomes the person's.** The card of an item that belongs to someone else has "Take Ownership…": its owner and its group become the person's own; for a
   folder, with everything in it when they ask for it. A folder of theirs with someone else's items in it has the same, for what it holds. The rest (permissions, group, name, place, Trash) they then do as
   with all their items, with no password. Files never gives an item to someone else, never changes a permission as root, and opens, copies, deletes or runs nothing as root.
2. **No code of Grassfield runs as root** (R12). `/usr/bin/pkexec --disable-internal-agent` runs `/usr/bin/chown`, with one of these two argument lists and no shell:

   | What | After `pkexec --disable-internal-agent` |
   |---|---|
   | the item | `/usr/bin/chown -- +UID:+GID /proc/self/fd/0` |
   | a folder and everything in it | `/usr/bin/chown -R -H -h -- +UID:+GID /proc/self/fd/0/.` |

   `UID` is the process's own, `GID` and the home folder are those of the account (`getpwuid`), not of a group taken for a while (`newgrp`); the `+` keeps `chown` from reading them as names. Nothing typed, chosen or named is in
   the command. Nothing is offered when the real and effective ids differ, or to root. Its environment is `PATH`, `LC_ALL=C` and `SHELL=/bin/sh` (`pkexec` refuses to run when the person's own `SHELL` is not in `/etc/shells`).
3. **The item is pinned when the sheet opens** (`O_PATH | O_NOFOLLOW | O_CLOEXEC`, never as one of the descriptors 0 to 2, which a program's start puts to use) and this descriptor, alone, is the program's standard input: root acts on what the person saw, whatever takes
   its name meanwhile. The question comes once, for a folder and all it holds too: `/proc/self/fd/0/.` is the folder and no link, so one walk changes what is inside, then the folder itself, last.
4. **Only in the places where this person keeps their files**: inside their home folder, on a disk under `/run/media/<name>/<disk>`, and in the folders of `/media`, `/mnt` and `/srv`; the disk's own folder included. Everything else
   is refused, whatever its name, other people's home folders too. The place is the real path of the pinned item (`/proc/self/fd`, in bytes), not the one that was clicked; when it can't be read, the item is refused.
5. **Refused there too**, each with its reason in the sheet:
   - a link, a device, a socket, a pipe, what is gone (`st_nlink` 0), a file with other names (hard links);
   - an account's home folder itself, a folder that holds one, and what is in the home of another person (accounts from 1000, and what is in `/home`): `/srv/http`, a service's, is no one's own, and what is in it can be taken;
   - **what is the system's under another name.** The item, or a folder it is in, has the device and inode of `/`, `/home`, a folder of the system (`bin boot dev efi etc lib lib32 lib64 opt proc root run sbin sys tmp usr var`) or
     any other mount point outside the places of 4: a bind mount, a Btrfs volume mounted twice. `/mnt`, `/media` and `/srv` themselves are no such mount points: a disk can be mounted right there;
   - **a folder above it, at any depth**: the list of mounts says which folder of a disk each one is, so also when the folder can't be looked into. And what is in a folder that is also mounted where this account can't look, in `/root` for example;
   - **a system on another disk**, mounted at `/mnt` itself too: a folder that holds `usr/lib/os-release` or `etc/os-release`, and what is in it, but for what is in its `home`; when there are several, each one says so;
   - **a folder one step above that one**: whoever owns it can put another folder in the place of the system's. So the items of a folder are looked at even when it is taken alone. A folder that can't be looked into is the exception: alone, it is
     taken as it is, and what it holds is looked at when that is taken;
   - what Files could not look at for another reason than a closed folder (no descriptor left, a disk that fails), and everything when a part of what this computer has can't be read (mounts, swap, loop devices, accounts): it is not
     known, so it is not taken;
   - a file in use as swap or behind a loop device;
   - an item with access rules (ACL): the card shows three rows and would not show who else can still read or write;
   - a file system that is not known to keep Linux owners (an allowlist: ext, btrfs, xfs, f2fs, bcachefs, zfs, jfs, reiserfs, nilfs2), or that is read-only.
6. **With everything in it, Files looks at everything first**, by descriptor, on a worker, and says how many items change owner. Links inside are fine: they change themselves. It is refused, with the name of what stopped it, when it meets
   - a folder of the system, a system, a home folder, a file in use (as in 5), a device; a socket or a pipe that is not already the person's;
   - a file with a name outside the folder, or an item with access rules;
   - another mount, by its number (`statx`'s `stx_mnt_id`: a bind mount has the same device, and its name in `mountinfo` can't be trusted), or another device (a Btrfs volume that is not mounted);
   - a folder that can't be looked into: it is to be taken first, alone, then what it holds. `lost+found` at the top of a disk is let through when it can't be, and looked into otherwise;
   - more than 200 folders inside one another; or when the kernel's `fs.protected_hardlinks` is not 1.
7. **Everything of 4, 5 and 6 is checked twice**: for the sheet, and again just before the system's question. When the owner, the group, the permissions or the number of names is no longer what the
   sheet showed, nothing is asked.
8. **The sheet says** whose the item is and where it really is, how many items change with it, that Undo can't give it back, and when it is so: that anyone can write in it or in something inside, and that the person's own group has other members.
9. **Afterwards Files looks, and says what is.** The pinned item tells whether it is the person's now, whatever the program answered. "Nothing was changed" is said only when the system refused to start (126, 127) and the item is as before; when a walk
   stopped or missed something, the card says that a part may have changed. Then Files, as the person, takes the setuid and setgid bits off the files of the folder, after a walk that stopped midway too: the kernel does it for most of them, but it leaves setgid on a file whose group can't run it.
   And "Apply to enclosed items" no longer gives such a file to its group to run without taking the bit off.
10. **It never holds Files** (R-6.13.12): the program runs on its own and Files stays until it has ended, even with its windows closed. One at a time, checked when the person says yes. If Files is killed meanwhile, the system finishes.
11. **In a development session and in the tests, `pkexec` is never run**: only the program that `GRASSFIELD_FILES_PKEXEC` names (ADR-0019's table), and without one nothing is offered.

## Probes

`scripts/dev/pkexec-probes.sh`, as root in a throwaway system (never on someone's computer): a system bus, polkit's daemon, one rule that answers for a test user, and a tree of root's. Same results with polkit
127 and coreutils 9.11, and with polkit 128 and coreutils 9.12.

| # | What | Result |
|---|---|---|
| P1 | the first command, the descriptor on `pkexec`'s standard input | that file, and only it: `pkexec` gives its standard input |
| P2 | the second command | everything in the folder, the links themselves, then the folder; the file outside and `/etc`, that links inside point to, unchanged. A file 4755 becomes 0755 and loses its capabilities; a file **2705 stays 2705**; a folder 2775 stays so |
| P3 | the descriptors of the root program, one more left inheritable on purpose | 0, 1 and 2 only |
| P4 | the folder renamed and a link to `/etc` put in its place before the program starts | the program has the folder of the descriptor |
| P5 | polkit says no | exit 127, nothing changed |
| P6 | no agent to ask | exit 127 at once, nothing changed |
| P7 | the system calls of the walk (`strace`) | each folder opened from its parent's descriptor with `O_NOFOLLOW`, each item changed with `fchownat(…, AT_SYMLINK_NOFOLLOW)`: a link put in an item's place during the walk is not followed |
| P8 | the calling program killed while the root program runs | the root program goes on to its end |

Exit 126 is a question put away (`man pkexec`); not measured, it takes an agent on a screen. Files does not depend on it: it looks at the item.

## Accepted

- **Someone else who can write in the folder while root walks it** can add things of their own, or move things there from a folder they can write in: these become the person's. No permission changes and they can read nothing more, but they can then
  have files of the person's that they made, and move them. The sheet says when others can write there.
- **They keep a file that they had already open** for writing. No command can take that back.
- The system's question is generic and shows `/proc/self/fd/0`. A program that already acts as the person could ask the same one at the same moment, for something else. It can today, without Files; Files only makes the
  question less of a surprise. The sheet comes right before, from the card the person opened.
- **What someone or something else needs to own stops working for them**: the data of a container that runs, a script in `/srv` or `/mnt` that root runs, which the person's programs could then change; a service's own files in `/srv`, the `.ssh`
  of `/srv/git` for example, which it can then no longer use. The sheet names the owner.
- Everything in the folder takes the person's own group, what was already theirs too.
- **A system on another disk, more than one step below** a folder taken alone, or below one that can't be looked into: the person can then move it, from their own account, on a disk that this computer doesn't run from.
- An item outside the places of 4 (a disk mounted at `/data`, someone else's home) stays for the terminal.

## Set aside

- **Changing permissions as root, giving to someone else, changing only the group** (ADR-0028's option 2): `chmod -R` reads a mode, computes, and writes by name, and another file can take the name in between; giving a file away can give
  its rights with it. Someone who wants this takes the item first, changes it, and shares it.
- **A helper of Grassfield's**, or KDE's `kio-admin`: code of ours, or a whole file manager's worker, running as root, for one operation.
- **A polkit action of our own**, for a clearer question and an answer kept for some minutes: it would apply to every program that calls `pkexec chown`, and a kept answer serves another program too.
- **Several items at once**: one question each.

## Review history

- 2026-12-26, an independent agent, FAIL on the first version, which was all of ADR-0028's option 2 with the setuid case closed. Two BLOCKERs, reproduced: a setuid root program out of `chmod -R`, by swapping two names during the walk, and the
  setgid bit that a change of owner leaves on a file whose group can't run it. MAJOR: a list of forbidden folders (now a list of allowed places), a group given to all when only one thing changed, ACLs, a second question
  put away with the first change made, hard links and capabilities inside. All of them are answered above, most by leaving out what caused them.
- 2026-12-26, the same agent, **PASS with changes** on the second version, this one before the changes: no way to root for another local user. Two MAJOR: a folder taken alone could hold the system one step below (the top of a Btrfs disk), and "a mount
  inside" was found by its name, which a strange name escapes. Eight MINOR. All are in the text above; other people's homes were taken out of the places.
- 2026-12-26, the same agent on the code, **PASS with changes**: no way to root or to a group's rights for another local user or for a received file. Three MAJOR: a system mounted at `/mnt` itself was not recognised, nor one in the home of
  another disk's system, and most refusals had no test that fell without them. Nine MINOR, among them the descriptors 0 to 2, "one at a time" checked only when the sheet opens, and any failure to open taken for a closed folder. All are in the
  code and in the text above, and each rule was then removed in turn (67 changes of one line) to see a test fall. The code was run with the real `pkexec` in the
  throwaway system: a file, a folder with everything in it, a no from polkit, no one to ask.
- 2026-12-26, the same agent on these fixes, **PASS**. Five MINOR, closed too: the list of accounts read by the interface, a mount point that this account can't look at, a list that can't be read, two rules still without a test, one
  sentence that was not true.
