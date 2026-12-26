# ADR-0095: Everyday functions whose place is Settings

- Status: accepted (lead's delegation, audit 2, finding A11-41, 26 December 2026)
- Rules: cahier R-6.14.1 (a tool lives where one looks for it, no tools page, no new background service), R-8.4, R-8.5; ADR-0045 OC-0
  (Omarchy's own commands), ADR-0030 (changes through polkit actions that exist)

## Context

The second audit listed what a daily user expects and did not find: colour filters, firmware updates, snapshots of the system, fonts, sharing the
connection, a picture that turns with the computer, the apps of last time at login, a backup, and several devices and services. Omarchy
offers some of them in a terminal; Grassfield hid them.

## Decision

1. **Each has its place, and the search leads there.** A row or a group in the page where a person looks, with its line in
   `SearchIndex.places` in everyday words of both languages. No page of tools.
2. **What needs an administrator goes through what exists**: Omarchy's command in its terminal behind the sheet that says why
   (`Setups.js`, `systemguard.cpp`), or a polkit action the service already has (NetworkManager, fwupd). No new helper, no new rule.
3. **Off costs nothing.** What the shell does (colour filter, turning the picture, the apps of last time) is one setting, off by default;
   without it no process runs and nothing is written.
4. **The colour filter is the compositor's screen shader.** One matrix on linear light, written by the shell; the sources of the matrices are in
   `shell/platform/ColorFilter.js`. Considered: the display's colour correction (one program holds it at a time, and Night Light's hyprsunset does;
   it acts on encoded values, not on light); filters in our own surfaces (the apps would not be filtered). `render:direct_scanout` is 0 while a filter is
   on.
5. **What is not there is said** in one sentence, in the same place, with what a person can do.

## Consequences

- `accessibility.colorFilter`, `colorFilterKind`, `colorFilterStrength` in the settings contract; Super+Alt+9.
- Updates has two more groups, Firmware and System Snapshots.
- fwupd, when it is installed, starts when Updates opens and stops by itself.
