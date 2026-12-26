# ADR-0070: Named desktops: where a desktop's name lives and how it follows the desktop

Status: Accepted (lot 5 of ADR-0068, 2026-12-02) · Date: 2026-12-02 · Decider: integrator (the cahier des charges § 6.4 asks
for nameable, persistent desktops renamable in place and leaves the mechanism open) · Number: 0070 (the next free number:
`docs/decisions/` ends at ADR-0069)

## Context
The cahier des charges makes desktops nameable and persistent, renamable in place (§ 6.4, decision Q-13), and puts the name in
the menu bar and in the Dock (§ 6.4, R-4.2.5; `docs/design-system.md` sections 12.4, 12.5 and 12.13). The lexicon names the
feature « Bureaux nommés » / "Named desktops" (R-4.8.5). Until now a desktop (a Hyprland workspace of id > 0) had no name of its
own: the Overview, the Window menu's Move to Desktop and the layout menu's Send to Desktop label it "Desktop N" by its position
on its display (`WindowTiling.numberDesktops`), and a Split View desktop after its apps.

The name crosses modules: the settings file (store and facade), the platform layer (which desktops exist and when one goes),
the Overview (rename in place), the menu bar (the current desktop's name), the menus (Move to Desktop, Send to Desktop), the Dock
(R-4.2.5: windows grouped and filtered by desktop) and the Settings app (the Dock's filter). Two places could hold it:

1. **Hyprland's own workspace name** (`hl.workspace.rename({workspace, name})`, present in the 0.56.2 binary of the Omarchy
   stable channel, read back as `HyprlandWorkspace.name`). Hyprland keeps it while the workspace lives and drops it with the
   workspace. Not kept across a compositor restart, so persistence needs a store of its own anyway; a name can collide with
   Hyprland's `name:` selectors and with its default (the id as text); and none of it can be exercised without a session.
2. **The shell's settings file** (`grassfield.json`), like the Dock's own keys (`dock.pinned`, `dock.stackOptions`): written by
   the shell, read through the store and the facade, kept across shell restarts and configuration reloads, testable offline.

## Decision
1. **The names live in `grassfield.json`**, key `desktops.names`: a list of `{"id": <workspace id>, "name": "<name>"}` in id
   order. Not an object keyed by the id: `JsonSafety.js` (the shell's store and the Settings app alike) refuses to rewrite a file
   with a numeric object key, since JavaScript reorders such keys, and the whole file would then read as its defaults. It belongs
   to the shell (`x-grassfield.settable: false`, like `dock.stackOptions`): the Overview writes it, the Settings app never does.
   Store: `SettingsStore.desktopNames` (a map from the id to the name, cleaned on read) and `setDesktopNames`; facade:
   `Settings.desktopNames` and `Settings.setDesktopNames`. The rules are one pure module, `shell/lib/DesktopNames.js` (the lowest layer: the store, the platform and the services read it)
   (`fromStored`, `toStored`): a name is one line of plain text (white space runs become one space, control and bidirectional
   formatting characters go, trimmed), at most `overview.desktopNameMax` characters; at most 64 names are kept (the lowest ids);
   a second entry of an id is ignored. Hyprland's workspace name is not touched.
2. **A desktop is its workspace id.** Its name follows it when other desktops are added, removed or reordered (a Split View
   desktop inserted after its home, a workspace moved to another display): the number of "Desktop N" follows the position, the
   name follows the id.
3. **A name lasts as long as its desktop.** The platform layer reports Hyprland's `createworkspacev2` and `destroyworkspacev2`
   (`Compositor.desktopAdded(id)`, `desktopRemoved(id)`); the `Desktops` service (`shell/services/Desktops.qml`) drops the name
   of that id on either: a removed desktop's name goes, and a desktop that is new starts unnamed even if the shell missed the
   removal of an older desktop of the same id (it was not running). The file is written only when a name actually goes. Shell
   restarts and configuration reloads keep the names of the desktops that still exist (no event comes for them); so do the
   desktops a display already shows when the shell starts with the session (Hyprland makes them before the shell runs): the
   first desktop of each display keeps its name from one session to the next.
4. **Default names stay by position.** A desktop without a name of its own reads "Desktop N" (N its position on its display,
   fr « Bureau N »); renaming it to nothing, or to its default label, gives the default back. A Split View desktop is named after
   its apps and is not renamable (it comes and goes with its pair).
5. **One label for every surface**: `Desktops.labelOf(desktop)` (the name, the default, or the pair's apps), used by the
   Overview, the menu bar, the Window menu, the layout menu and the Dock's menu. The light list of a display's desktops
   (`Compositor.desktopsOn`, no window records) serves the menu bar and the menus; the Overview keeps `Compositor.spacesOn`.

**Amendment (2026-12-24, audit U6; replaces decision 3).** The cahier asks for persistent desktops (§ 6.4), and the name went with the
last window. A name now lasts until the person takes it away: by renaming the desktop to nothing, or by removing it in the Overview
(an empty named desktop has a round x and answers Delete). Meanwhile Hyprland keeps the desktop while it is empty and makes it again
at the next login: the shell sends one `hl.workspace_rule({workspace, persistent = true})` per name as a single Lua call
(`Minimized.keptDesktopsCall`, `Compositor.keptDesktops`), held in a global of the configuration's Lua state so that a name that goes
takes its rule with it (`set_enabled(false)`), again after a reload. No monitor is given: a desktop stays on its display. "+" never
takes the id of a named desktop. Where Hyprland refuses the call the names still last, and an empty named desktop comes back when its
id does. The signals `desktopAdded` and `desktopRemoved` are gone.

**Amendment (2026-12-25, audit A3-24, A3-25).** The keys follow the number shown. ADR-0098 bound Super+Ctrl+2 to Hyprland's workspace 2, which is not
"Desktop 2" once a desktop went, nor ever on a second display. The shell resolves the key now (`WindowTiling.desktopTarget`, the IPC target `desktops`): the n-th
desktop of the row of the display in use, and past the last one a single new desktop, as the three-finger swipe does (`docs/specs/shortcuts.md` KS11).

## Consequences
- `config/schema/grassfield.schema.json` gains the `desktops` section (`desktops.names`) and `dock.currentDesktopOnly` (R-4.2.5:
  the Dock's lines count the windows of the current desktop only); `SettingsStore` gains the `desktops` revision section.
- The names are personal data in the user's own file, like the Dock's lists; nothing leaves the machine.
- (Until the amendment of 2026-12-24.) A desktop's name did not come back after the desktop went.
- Tests: `tests/unit/tst_desktopnames.qml` (the rules), `tests/shell/overview_desktops.sh` (the real Overview offscreen: rename
  in place, default back, the name stop of the keyboard), the settings suites (`desktops.names`, `dock.currentDesktopOnly`).

## Alternatives
- **Hyprland's workspace name as the store** (option 1): rejected for the reasons above; the shell could mirror its names to it
  later for tools that read Hyprland (nothing in Grassfield does).
- **Names by position** ("the second desktop is Mail"): a removed desktop would hand its name to the next one, against § 6.4.
- **Pruning the names of absent ids when the shell starts**: rejected; an incomplete workspace list at start (the shell's
  first read can come before Hyprland's) would erase names, and the create event already covers a reused id.

## Not verified, open questions
- Everything that needs a compositor: the events' order on a real session (a workspace created by "+", by a key, by the plugin's
  Split View), the names after a shell restart in a nested session. Not run (no nested session in the integrator's container).
- (Answered by the amendment of 2026-12-24.) **Empty named desktops kept by Hyprland**: Hyprland 0.56.2 has persistent workspaces (`workspace_rule` with `persistent`,
  `CWorkspace::setPersistent`); a named desktop could be kept while empty and come back at each login with its name. It needs a
  way to remove a desktop in the Overview and runtime rules the shell can add and remove: a follow-up, not part of lot 5.
