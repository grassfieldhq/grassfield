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

- The settings contract has `accessibility.colorFilter`, `colorFilterKind`, `colorFilterStrength`, `accessibility.onScreenKeyboard`,
  `displays.autoRotate`, `displays.rotationLocked` and `session.reopenApps`. Super+Alt+9 is the colour filter's.
- displays.conf has a third kind of line, `#icc` (ADR-0031, ADR-0081). Older readers take it for a comment.
- Settings has one more page, Fonts, and one more desktop entry, hidden, that opens a font file with it.
- Optional packages are installed by Omarchy's `omarchy-pkg-add` when the person asks for what needs them: dnsmasq, iio-sensor-proxy, squeekboard,
  fwupd (by Omarchy's own command). None is a dependency of Grassfield.
- Sharing may add three rules to ufw, each naming the card that shares, the interface that has the internet and the addresses of the shared
  connection. They outlive the sharing, because only an administrator may take them away: the page reads ufw's own file, says that they are there,
  and offers to take them away.
- fwupd, when it is installed, starts when Updates opens and stops by itself.
- The Trash emptied after 30 days is Files' (its own request), and a set of apps opened at their places is « Mise en place » (R-6.14.9): reopening
  the apps of last time is neither, it asks for nothing and keeps no place.
