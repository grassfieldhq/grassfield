# Window tools

Keep on Top, Live Miniature and Mise en place: cahier des charges R-6.14.9, ADR-0079 section 4 (lot 10). Each is part of the
session: rows of the Window menu and of the capsule's menu (`shell/menubar/model/AppMenuModel.qml`, `windowToolRows`), commands of
Search, no app and no shortcut of its own. Mise en place has a sheet besides, opened from Search and the Overview.

## 1. Keep on Top

- **WT1.** The row **Keep on Top** of the Window menu and of the capsule's menu, checked while the window is kept. Search has **Keep
  Window on Top** and **Stop Keeping Window on Top**. Without the plugin (feature `keep-on-top`) there is neither.
- **WT2.** A kept window stays above the other windows of its desktop when they come forward. It is an ordinary window for the rest:
  focus, tiling, the Overview, the Plateaus, its desktop, minimize. Several can be kept: they keep their own order.
- **WT3.** Never above a full-screen window, a sheet or a dialog of the window in front, a question of the system (a permission, the
  panels and alerts of the desktop portal), the Dock, the menu bar or the lock.
- **WT4.** Until the window closes, or the row is unchecked. Nothing is stored.

How the order is held: `docs/specs/compositor.md` "Keep on Top". The shell reads the set from the plugin (`kept`), and asks for it when
it starts (`Compositor.keptAddresses`).

## 2. Live Miniature

A small floating picture of a window, or of a part of it, that follows it: a video, a build, a call. **It shows; it takes no click
for the window** (ADR-0079 section 4: Wayland gives no way to do so).

- **WT10.** **Live Miniature ›** in the Window menu and in the capsule's menu: **Whole Window**, **Part of Window…**, and **Close Miniature**
  once the window has one. The one that shows is checked. Search has **Open Live Miniature** for the window, and **Close Live
  Miniatures** while there are some.
- **WT11.** At most `miniature.maxOpen` (3). A fourth is refused with a notice, as is a window hidden from captures (the rule
  `no_screen_share`: password managers, protected classes). Were a window protected later, Hyprland gives a capture no pixel of it.
- **WT12.** A new one is `miniature.side` (320) on its longer side, in the shape of what it shows, at the bottom right of the window's
  display, above the Dock and above the others. It is dragged anywhere on a display, or to another one; the wheel over it and its
  buttons **Smaller** and **Larger** change its size between `miniature.sideMin` and `miniature.sideMax`, the corner nearest to the display's
  staying in place. Close is at its top left, on hover. Its blur comes from the layer rule
  `gf-fading-blur`, over its shadow: at the first pixel the shadow was a halo round it (VQ-048).
- **WT13.** A click brings the window forward, on its desktop.
- **WT14.** It shows over the windows of every desktop, under a full-screen window (it then reads nothing) and under the Overview, Search and the menus.
  It takes no keyboard: Search and the menus open and close it.
- **WT15.** While the session is locked none shows and none reads its window; they come back after it. Each closes with its
  window. Nothing is stored.
- **WT16.** *Part of Window…* draws a frame over the window: a drag chooses the part at once; from the keyboard the arrows move the frame,
  Shift and the arrows resize it by `miniature.partStep`, Return opens it, Esc leaves. The part is kept as fractions of the window: it follows a resize.
- **WT17.** The picture is the window's own, captured by Hyprland (`ScreencopyView`). Hyprland copies it at the display's next frame,
  changed or not, and drawing the copy is one more frame: asked for at once (`live`), it kept the display drawing for as long as a
  miniature was open (VQ-054). So a miniature asks at most every `miniature.intervalMs` (20 pictures a second), and looks again every
  `miniature.restIntervalMs` at a window that rests, so the last change shows within a second (`tests/shell/miniature_rest.sh`). P1 and P2 are
  measured with 3 open (`docs/testing/gates.md`): **not measured yet** (it needs a display).

Code: `shell/services/Miniatures.qml` (which, where), `MiniaturesLogic.js` (the rules), `shell/miniature/` (the surfaces, layer
`grassfield-miniature`; the part picker, `grassfield-miniature-part`). While a miniature is dragged the shell follows the pointer Hyprland
reports, once per frame (`shell/platform/PointerFollow.qml`): a surface that moves under the pointer cannot follow its own positions.

## 3. Mise en place

A named set of apps, each with its place, opened again at will (ADR-0079 section 4). It is not a session restore: nothing opens at login.

- **WT20. What it keeps.** For each window: its app (the desktop entry id), its display (its identity, ADR-0044), its desktop's number on
  that display, its frame in thousandths of the display below the menu bar, and its tile when it had one place or one zone, or a number shared by the windows that were joined
  (`docs/specs/tiling.md` TL43). **Never** a title, a document, an address or a command line. At most 16 sets of 24 windows, in `grassfield.json` (`windows.sets`), written by the
  shell only.
- **WT21. Saving.** **Save Mise en Place…** in Search, or **Save Windows…** in the sheet: a name (one that is taken gets the next free
  number, here and in Rename) and the list of the windows on the
  desktops, those of the desktops shown checked, the others not. Left out of the list: a window in the Dock or of a hidden app, a Split
  View, a dialog of another window, an app that has no desktop entry (it could not be started again). From the tab of joined windows
  (tiling.md TL44), theirs alone are checked.
- **WT22. Opening.** From Search, **Mise en Place: *name***; from Search (**Mise en Place…**) or the Overview (the round button beside
  **Add Desktop**), the sheet that lists them. It opens, renames (F2) and removes (Delete, asked first) them.
- **WT23. The windows.** Those already open are used first: one on the place's desktop, then one on its display, then any, those in the Dock
  included; the others are not touched. A place without a window starts its app (`Apps.launch`, ADR-0011), one window at a time for an
  app. A window that comes goes to its desktop, then to its place.
- **WT24. The places.** A display that is not there gives its places to the main display; a desktop number beyond those there are makes
  new desktops, at the end. Each display shows the desktop of its front window. A zone keeps its layout and its tile group
  (`docs/specs/tiling.md` TL29); on a desktop that is not shown, where the plugin places nothing (TL9), the window has the zone's frame
  and takes the tile when the desktop shows, unless the person took it to another desktop meanwhile. A layout that is gone, or no
  plugin: the frame. Joined windows are joined again once all those that come are in place. The Layout Editor's Save takes a removed layout out of the sets too, since a later one may get its id.
- **WT25. What does not come.** An app that brings no window in `windowSet.appWait` (30 s), or that is not installed any more, is left aside and
  named in the Feed.
- **WT26.** An opening ends when the session locks: what is there stays where it is.

Code: `shell/lib/WindowSets.js` (the rules), `shell/services/WindowSets.qml` (what is on the desktops, the opening), `shell/overlay/WindowSetsPanel.qml`
and `WindowSetSavePanel.qml`.
