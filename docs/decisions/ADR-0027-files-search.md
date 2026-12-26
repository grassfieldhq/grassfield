# ADR-0027: Files search: scopes, backends and saved searches
> Amended on 2026-12-25 (Amendment 1, at the end): the backends are a union completed by the disk, and "This Computer" is "Home".

Status: Accepted as built (owner ratification of 2026-11-08: every Proposed ADR accepted at once for 1.0). Before:
Proposed (integrator, under owner delegation D-5); applied with the combined Files PR 3–5 (2026-11-01) · Date: 2026-10-26 · Decider: integrator

## Context
- Owner goal (2026-10-26, `docs/specs/files.md` FP-71…FP-74): search as in the Finder: the scope "This Mac" or the shown
  folder, filters (kind, dates, size, tags), saved searches; "the backend is decided in an ADR (an index that exists on
  the machine, or a bounded walk): no new service without a reason (the project's working rules)".
- Files today filters the shown folder by name (`FolderModel.filterText`); the tag search walks one folder tree on a
  worker thread with bounds (F16, `apps/files/src/tagsearch.*`: breadth first, one filesystem, no symbolic links, 50,000
  entries, 2,000 matches, 32 levels, generations so a superseded search never reports).
- The shell's Search (docs/specs/search.md S5) already asks `localsearch search -f` (TinySPARQL, GNOME's indexer, an
  optional dependency of the package) and falls back to `plocate -i -b` when localsearch returns nothing; argv only,
  `timeout 2`, results limited to `$HOME` without hidden path segments. On the dev machine localsearch reports 0 files
  indexed, so plocate answers there.
- Indexes present on an Omarchy machine: plocate's database (refreshed by `updatedb` daily as root: names only, may be a
  day old, readable by the user only for paths the user can read); localsearch only when the user installed and enabled
  it. Baloo (KDE) is not installed. KIO's `filenamesearch:/` worker (kio-extras) walks a folder without bounds or
  metadata filters.
- "Mac" is an Apple trademark: the UI never names it (master-prompt §14). The scope is "This Computer" (« Cet
  ordinateur »), as the system menu says "About This Computer".

## Options
1. **A chain per scope, no new service**: localsearch when its index answers, plocate for names, and a bounded walk of
   the shown folder in Files (the tag search's walker, generalised); metadata filters evaluated on each candidate.
2. Ship and run an indexer (Baloo, localsearch as a required daemon, an own one). Rejected: a new service and a
   background cost the owner did not ask for; R5.
3. KIO `filenamesearch:/` for everything. Rejected for the metadata filters and the bounds (it walks the whole tree), but
   kept as a fallback idea if the walker proves too slow.
4. Name filter of the shown folder only (today). Rejected: not the Finder.

## Decision (proposed)
Option 1.
- **Scope "This Computer"**: localsearch first (names and, with the Contents filter, full text), when `localsearch`
  exists and its answer is not empty; otherwise plocate for names. Both follow the shell's rules (argv arrays, a timeout,
  `$HOME` only, no hidden path segment unless Show Hidden Files is on, at most 2,000 candidates); each candidate is then
  checked with one `lstat` (exists, type, size, dates) and one `lgetxattr` for tags, off the GUI thread. The Contents
  filter without a localsearch index shows its reason in the filter row ("Contents need the file index (localsearch)").
- **Scope "<folder>"**: a bounded walk of the shown local folder (the F16 walker: breadth first, the folder's filesystem
  only, never through symbolic links, hidden entries only with Show Hidden Files, 200,000 entries, 2,000 matches, 32
  levels), names folded for case and accents as the folder filter does (`FileLogic::nameMatchesFilter`); filters run on
  the entries' `lstat`, extension-based kind and tags. Contents in this scope come from localsearch when it indexes the
  folder, else the row explains why.
- **Filters** (Finder's + rows): Kind (folder, document, image, video, audio, PDF, text, archive, application,
  other), Last opened, Last modified, Created (within the last N days, before, after, exactly), Name (contains, begins
  with, ends with, is), Size (greater, less), Tags (has a tag), Contents.
- **Results** are a location `grassfield-search:/?q=…&scope=…&filters=…` (Files-internal, never passed to KIO, like
  `grassfield-tag:/`), so history, tabs and views work; the path bar shows the selected result's path (FP-74).
- **Saved searches**: one JSON file per search in `$XDG_DATA_HOME/grassfield/saved-searches/` (user data, like macOS's
  Saved Searches folder): `{"version":1,"name":…,"scope":"computer"|"<folder URL>","query":…,"filters":[…]}`,
  0600, written atomically; a saved search can be added to the sidebar and opens as its location. Recorded in ADR-0020's
  persisted-files table when it lands.
- Every external call is cancelled when the search changes (generation numbers, as F16), and no result of a stale search
  reaches the view.

## macOS reference
Spotlight answers "This Mac" from its index; the folder scope narrows to the folder; the + button adds criteria rows;
Save makes a smart folder (`.savedSearch`), optionally in the sidebar.

## Consequences
- Files learns the same backend rules as the shell's Search; a later change to them changes both (this ADR).
- Gate P4 (search latency) gets a Files measurement on the 100k-file fixture in PR 3.
- Without localsearch or plocate, "This Computer" walks the home folder with the folder bounds and says so.

## Applied (combined Files PR 3–5, 2026-11-01)
- `searchlogic.{h,cpp}` (the location, rows, saved search JSON), `filesearch.{h,cpp}` (the chain on its own thread:
  localsearch, then plocate, then the bounded walk: 200 000 items, 2000 results, 32 levels, 2 s per program, 8 MiB of
  output), `savedsearches.{h,cpp}` (the store), FolderModel (the location), ScopeBar.qml (scope bar and rows).
- Typing searches This Computer, the Finder's default; the root is the home folder (`GRASSFIELD_SEARCH_ROOT` in dev,
  ADR-0019); a program's exit 1 with nothing on stderr is "no match", anything else falls through to the next backend.
- Differences from the text above: a Contents row without the index says so in the status bar, not in the row; a
  search with no text and no complete row (a new smart folder) lists nothing; results are not live (a new search shows
  new files). Tests: `tests/unit/files/tst_search.cpp`, `tests/unit/tst_filesbrowser.qml` (`test_searchAsYouType`).

## Amendment 1 (2026-12-25): the index speeds the search up, the disk completes it
Status: Accepted in its rule (owner decision Q-68, R-6.13.4 and R-6.13.3: the index stays optional, what exists is found, an
incomplete answer says so); the means below are the implementer's, for the owner to read in the pull request. Files audit of
25 December 2026, defect 1 (line E1.1).

**What was wrong.** The backends were a chain: the first one that answered ended it. plocate's database is made once a day, on
mains power only on Omarchy, so a document that arrived since was "No results"; localsearch skips folders that hold a `.git`,
and plocate, which had the file, was not asked. "This Computer" stopped at the home folder. The reason of an empty or incomplete
answer was written in the status bar, hidden by default.

**Decision.** For Files and for the shell's Search, together:
1. **A union, not a chain.** localsearch and plocate are asked at the same time and each answer shows as soon as it is there.
   The disk then completes them, whatever they said: a file already shown is not shown twice.
   - Files: the bounded walk that exists, over the scope's folder, on the search's thread at low priority.
   - Shell: `find`, from the base system, over the home folder (argv only, one file system, no link followed, no hidden folder),
     once both programs have answered, so a key typed meanwhile costs nothing; 2 s, 32 levels, and stopped at as many lines as
     plocate gives.
2. **The bounds stay**: 200 000 items, 2000 results, 32 levels, 2 s per program, 8 MiB of output, nothing on the interface's
   thread, a new search cancels the old one.
3. **An exact scope name.** The wide scope is the home folder and is called so: "Home", the sidebar's word (F-12 called it "This
   Computer"). Files outside it, on a stick or a server, are searched from their own folder, the scope beside it. A saved search
   keeps `"scope":"computer"`: the format does not change. Rejected: walking every mounted volume too, which multiplies the wait
   and the bounds, and would still not be the whole computer.
4. **What is missing is said where one looks**: in the middle of an empty view, or in a line above the results, never in the status
   bar alone. Three reasons, each with what to do: too many results (add words or rules), too many items (search in a folder),
   contents that can't be searched. The shell says it under "No Results".
5. **Contents without an index.** In a folder, `rg` (ripgrep, there with kio-extras; no new dependency) reads the text files: fixed
   string (each Contents row is a phrase, its words in that order), no link, one file system, files of at most 16 MiB, 10 s, two
   threads at a low priority, never the user's own ripgrep configuration, which can name a program to run on each file; Files says
   that only text files were read. With an index too, both answers are shown. Over the whole home
   folder it would take minutes: contents there still need localsearch, and Files says so. `rga`, which opens PDF and office
   documents by running other programs on them, is not used: a received file is not to be trusted (R-6.13.6). Delivered in a
   pull request of its own.

**Consequences.** A search ends later than it did (the walk always runs) but shows its first results sooner: the two programs no
longer wait for each other. "Every external call is cancelled when the search changes" still holds.

## Amendment 2 (2026-12-26): the home folder's texts are read, and Search asks Files
Status: proposed with the pull request of slice 5.2 of lot 13 (ADR-0094, D-13 and D-15), for the owner to accept there. It changes
the last rule of amendment 1, point 5: "Over the whole home folder it would take minutes".

**What was measured.** A home folder of 150 000 text files, 1.2 GB, in a cloud container: `rg` alone reads it in 5.2 s with nothing in
the page cache and in 0.5 s after that; the whole search (the walk, then the reading) takes 9.7 s and 4.4 s. A name search of the same
folder takes 0.17 s. Not measured: a mechanical disk, a home folder on a network.

**Decision.**
1. **Contents of the home folder without an index.** Files reads the text files of the wide scope as it reads those of a folder, with
   the same rules and the same bounds (amendment 1, point 5): fixed string, no link, 16 MiB a file, two threads at a low priority,
   10 s for all of it. The walk names the candidates (by name and type, nothing hidden) and gives them **the nearest first**, folder
   level by folder level, so what is read before the bound is what a person put near the top. Stopped by the bound, the search says
   so and offers one folder. The index, when there is one, still answers first and is the only one to read PDF and office documents.
2. **One search for Files and for the shell's Search.** `grassfield-files --search LOCATION` runs a search location without a window
   and writes one JSON object a line: the files as they are found, `{"path":…,"when":…}`, then `{"done":true,"lacks":[…]}`. The shell
   asks it for a sentence (docs/specs/search.md, "Find") and opens the same location in Files, so the two never give two answers.
   The program is started as an argument list, never by a shell, and stops when its reader does.

**Rejected.** An index of Grassfield's own (a service and a database to keep, for what the disk answers in seconds); a second search
written in the shell (two results for one sentence); reading PDF and office documents with `rga` (amendment 1, point 5).

**Consequences.** A Contents row on the home folder costs a few seconds of low priority reading in place of an answer that said nothing.
The shell depends on Files for sentences only: without it, Search has no "Search in Files" row and its Documents are as before.
