# ADR-0099: Search and Settings share one vocabulary and one matcher

Status: Accepted as built (written on 2026-12-26 for what 1.0.0-rc15 ships; by the lead's delegation, the owner may reopen it) ·
Date: 2026-12-24 · Decider: owner (the usage audit of 24 December, T3, accepted as a whole) · Related: cahier des charges § 6.6,
R-8.4; ADR-0067 (the commands) · The audit's register cited ADR-0080 for it, which is the Store's

## Context

"wifi", "ecran" and "mode sombre" found nothing: the sidebar of Settings and the shell's Search each had their own list of names and their own way
to read a query, and both compared letters as they are typed. The first answer of a query could also be a command that switched off
the very thing named.

## Decision

1. **One module, `ui/Grassfield/Ui/SearchIndex.js`**, lists the pages of Settings, the places inside them (`places`) and their everyday words in
   English and French, and reads every query. Settings, Search and the lists of shortcuts call it; nobody writes a second list.
2. **How a query is read.** Case, accents, hyphens, apostrophes and spaces do not count; the words come in any order; small words are dropped; a word
   matches at the start of a word. Only when nothing matches at all is one slip forgiven, in words of four letters or more.
3. **A noun is not an order.** A command that turns something off or on is never what Return runs for a query that only names the thing; a verb is
   needed ("turn wifi off", "couper le wifi").
4. The keywords keep the words people bring from elsewhere (a retired name is a keyword, never a visible name: `tests/ci/ui_names.py`).

## Consequences

- A new page, place or command adds its everyday words there, in both languages (`tests/unit/tst_searchindex.qml`).
- The Store searches thousands of apps on a worker, in C++, by the same rules written a second time (docs/specs/store.md); a change of the
  rules is made in both.
- Refused: a search library (a dependency for some three hundred names), and a list of synonyms per app.
