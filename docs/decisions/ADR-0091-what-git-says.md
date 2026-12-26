# ADR-0091: Files asks Git what changed, in a sandbox

Status: Proposed · Date: 2026-12-26 · Decider: owner (line E3.7 of the Files plan: « État Git : un signe par fichier, jamais la couleur seule, calculé
hors du fil de l'interface »), means by the implementer · Related: cahier des charges R-6.13.3, R-6.13.6, R-6.13.10, R-6.13.12, R-6.13.14, ADR-0087 (the
sandbox of the programs that read), Files audit of 25 December 2026, E3.7 · Number: 0091

## Context

Someone who works in a Git project goes to a terminal to know which files they changed. Files can say it on the items themselves.

Asking is not harmless. `git status` runs programs that the repository names in its own settings: its `core.fsmonitor`, and the `clean` command of a filter
when a file it applies to has changed. A folder that comes out of an archive with its `.git` carries those settings, and Git's check of the owner does
not stop them: the person who expanded it owns it. Files would run them because its folder is looked at. Both were tried, and both ran.

## Decision

1. **Git itself answers**: `/usr/bin/git status --porcelain=v2`, when it is there. Grassfield does not depend on it: without Git, or without bubblewrap, there is
   no sign and no setting. Someone who has projects has Git.
2. **It runs in the sandbox of ADR-0087** (`apps/confine.h`), with nothing of the person's: the project and its `.git` to read only, no other file but
   their list of what Git ignores (`~/.config/git/ignore`), no network, nowhere to write, none of their settings nor the system's. The monitor and the hooks are turned
   off on the command line; a filter that a repository names runs in there, where there is nothing to take, to change or to reach. 1 GiB, 20 s of
   processor, 64 processes and threads, 15 s in all, 8 MiB of answer.
3. **Never in the way** (R-6.13.12): the repository is looked for on a thread, on a local disk only. One question at a time for each project, for all its folders shown;
   asked again 0.4 s after a change Files sees, when `.git` changes (a commit in a terminal), and when the person comes back to Files; and after a project that took long, no sooner than four
   times as long, a minute at most. What was known stays until the next answer.
4. **Four signs, each with its name** (R-6.13.14): Modified (a pencil), New (a plus), Ready to Commit (a check mark), In Conflict (a warning triangle). They are drawn in the
   colour of the text: the shape says it, and the name is in a tooltip, in what a screen reader says of the item, in the card and in the preview pane. A folder has the
   most pressing sign of what it holds. The status bar and the card of the folder say its branch and the number of changes.
5. **Files only reads.** It adds, commits and restores nothing.
6. **Shown by default, and one switch puts it out** (Files Settings > Git projects; R-6.13.10).

## Set aside

- `libgit2`: one more dependency, and it would read a stranger's repository inside Files itself.
- Reading `.git` in Files' own code: the index has several formats, and ignore rules, line endings and submodules would each be a way to be wrong.
- Git outside the sandbox with the dangerous settings turned off: a filter has the name the repository gives it, and the next version of Git may have one more
  setting that runs something.
- A colour for each state: it says nothing to those who don't tell them apart, and the tags already have the colours.
- The extensions of KDE's file manager (`dolphin-plugins`): code loaded in the application, which runs Git as the person does.

## Consequences

- The person's own filters are not there (Git LFS, line endings set for the whole account): a file Git would need them to compare shows as modified after its date
  changes, until Git has looked at it once in a terminal.
- A repository that keeps its objects in another one (`objects/info/alternates`, a clone made with `--shared`) can't be read, and the status bar says that Git does not answer.
- A name that is gone has no row: its folder says that something changed inside.
- The security review reads `gitlogic.cpp` (`find`, `command`) and `gitwatch.cpp`. `ARepositoryReceivedRunsNothingAndWritesNothing` holds the two attacks.
