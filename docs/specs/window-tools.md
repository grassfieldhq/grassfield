# Window tools

Keep on Top, Live Miniature and Mise en place: cahier des charges R-6.14.9, ADR-0079 section 4 (lot 10). Each is part of the
session: rows of the Window menu and of the capsule's menu (`shell/menubar/model/AppMenuModel.qml`, `windowToolRows`), commands of
Search, no app and no shortcut of its own.

## 1. Keep on Top

- **WT1.** The row **Keep on Top** of the Window menu and of the capsule's menu, checked while the window is kept. Search has **Keep
  Window on Top** and **Stop Keeping Window on Top**. Without the plugin (feature `keep-on-top`) there is neither.
- **WT2.** A kept window stays above the other windows of its desktop when they come forward. It is an ordinary window for the rest:
  focus, tiling, the Overview, the Plateaus, its desktop, minimize. Several can be kept: they keep their own order.
- **WT3.** Never above a full-screen window, a sheet or a dialog of the window in front, the Dock, the menu bar or the lock.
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
  staying in place. Close is at its top left, on hover.
- **WT13.** A click brings the window forward, on its desktop.
- **WT14.** It shows over the windows of every desktop, under a full-screen window (it then reads nothing) and under the Overview, Search and the menus.
  It takes no keyboard: Search and the menus open and close it.
- **WT15.** While the session is locked none shows and none reads its window; they come back after it. Each closes with its
  window. Nothing is stored.
- **WT16.** *Part of Window…* draws a frame over the window: a drag chooses the part at once; from the keyboard the arrows move the frame,
  Shift and the arrows resize it by `miniature.partStep`, Return opens it, Esc leaves. The part is kept as fractions of the window: it follows a resize.
- **WT17.** The picture is the window's own, captured by Hyprland each time the window changes (`ScreencopyView`, live). P1 and P2 are
  measured with 3 open (`docs/testing/gates.md`): **not measured yet** (it needs a display).

Code: `shell/services/Miniatures.qml` (which, where), `MiniaturesLogic.js` (the rules), `shell/miniature/` (the surfaces, layer
`grassfield-miniature`; the part picker, `grassfield-miniature-part`). While a miniature is dragged the shell follows the pointer Hyprland
reports, once per frame (`shell/platform/PointerFollow.qml`): a surface that moves under the pointer cannot follow its own positions.
