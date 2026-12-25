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
