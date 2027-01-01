.pragma library

// The popup kinds the Overlay draws (shell/overlay/Overlay.qml, its Loader's switch): Popups.open refuses any other, so no
// caller, IPC included, can map an empty overlay that takes the keyboard (the retired "about" did, review of ce69dc6).
// Unit-tested in tests/unit/tst_popupkinds.qml, which also holds this list to the Overlay's.

const kinds = ["system", "app", "appfile", "appwindow", "appbridge", "tray", "ongoing", "nowplaying", "agentusage", "systemstats", "worldclock", "jose", "josebeside", "volume", "network", "battery",
    "controlcenter", "dock", "dockstack", "forcequit", "confirm", "appabout", "notice", "tiling", "tilingSuggest", "sharePicker", "screenshare", "inputuse", "stayawake", "statusmore", "input",
    "windowsets", "windowsetsave", "emoji", "barnav", "shortcuts", "power", "help", "resume", "agentRequest", "wirelessDisplay", "phoneCamera"];

function known(kind) {
    return kinds.indexOf(kind) >= 0;
}

// The popups that only lock or end the session: the Grassfield menu (Lock Screen, Log Out, Restart, Shut Down) and the
// confirmation those last three ask (a "confirm" whose action is one of them; Empty Trash and Force Quit confirmations are
// not). Popups.open refuses them only while the lock is confirmed (SessionState.refusesConfirmed): while the UI reads locked
// only because the security process is down, Lock Screen must still reach it (ADR-0041 S2, the opus review of 77a0ceb3,
// MAJOR-1). Unit-tested in tests/unit/tst_popupkinds.qml.
const sessionActions = ["logout", "restart", "shutdown"];

function endsOrLocks(kind, payload) {
    if (kind === "system")
        return true;
    return kind === "confirm" && payload !== null && typeof payload === "object" && sessionActions.indexOf(payload.action) >= 0;
}

// Whether the Overlay keeps the keyboard and the output's input: a popup is open, of a kind the Overlay draws, and its Loader is
// not in error. Not tied to the loaded item: a swap of one popup for another (Left/Right in a menu) destroys the old item
// before the new one exists, and the keyboard mode and input mask would flap Exclusive -> None -> Exclusive, each change
// committed to the compositor, which gives the focus back to the window under it (R7-FUN-08 / GF-002).
function holdsKeyboard(open, kind, loaderFailed) {
    return open === true && known(kind) && loaderFailed !== true;
}

// The panels of the Overlay: each leaves by its own PanelMotion (shell/platform/PanelMotion.qml; lot D), held by the Overlay
// while its presence lasts. tests/unit/tst_popupkinds.qml holds this list to the Overlay's.
const panels = ["controlcenter", "nowplaying", "agentusage", "systemstats", "worldclock", "jose", "ongoing", "emoji"];

// Whether a closed popup of `kind` leaves by the Overlay's fade of motion.fast on the standard curve (docs/design-system.md
// section 8, "Menus: instant; 120 ms fade out"): every kind the Overlay draws but the panels (their own exit) and the bar's
// keyboard mode (`barnav`: nothing drawn). Popups keeps its kind and payload through the fade (leavingKind).
function fadesOut(kind) {
    return known(kind) && kind !== "barnav" && panels.indexOf(kind) < 0;
}

// The kinds drawn as a Dialog (shell/overlay/Dialog.qml): an alert or a sheet, each with its own corner. tests/unit/
// tst_overlayblur.qml holds this list to the Overlay's components: a new kind built on Dialog that is not here fails it.
const dialogs = ["forcequit", "confirm", "appabout", "notice", "sharePicker", "shortcuts", "power", "help", "windowsets", "windowsetsave", "resume", "agentRequest", "wirelessDisplay", "phoneCamera"];

// Whether a popup of `kind` enters by the Overlay's sprout (owner decision Q-54; docs/design-system.md section 8): every kind the
// Overlay draws but the dialogs (an alert's entrance, from motion.alertFrom), the bar's keyboard mode (`barnav`: nothing drawn)
// and the panels with an entrance of their own (PanelMotion); Now Playing, a popover whose PanelMotion has no entrance ("none"),
// sprouts from its bar item and leaves by its own fade. It grows from its source (Popups' payload `source`: a menu's title, a
// status item, a Dock tile, the zoom light) or, with none, fades in (SproutPath.form).
const sproutingPanels = ["nowplaying", "agentusage", "systemstats", "worldclock", "jose"];

function sprouts(kind) {
    return (fadesOut(kind) && dialogs.indexOf(kind) < 0) || sproutingPanels.indexOf(kind) >= 0;
}

// The symbol a notice shows (ADR-0040 IQ-B1 B: its subject's, never the Grassfield mark): `symbol` when it names one, the
// information symbol otherwise. A caller that leaves it out passes undefined, or "undefined" through a string-typed parameter
// (Qt 6.11; the review of 52b2bec): both read as none.
function noticeSymbol(symbol) {
    return typeof symbol === "string" && symbol !== "" && symbol !== "undefined" && symbol !== "null" ? symbol : "info";
}

// The corner of the Overlay's blur region behind a popup of `kind` (ADR-0039 step 4, G2): a dialog's own (`dialogCorner`,
// radius.alert or radius.sheet, read from the loaded Dialog; a menu's while it is not loaded), the popovers' (radius.popover,
// the popovers' role: Now Playing and In Progress on Grassfield.Ui's Popover, docs/design-system.md section 12.10, In
// Progress's tail a region of its own beside it in the Overlay; the Emoji & Symbols
// popover, ADR-0045 OC-3, ADR-0039 rule 2; the tiling suggestions, UI audit of 2026-12-12, K6), a Dock stack's Mist panel's (radius.panel: cahier des charges R-4.2.3, R-4.5.1;
// shell/overlay/StackPopup.qml), a menu's for the rest.
function blurCorner(kind, dialogCorner, tokens) {
    if (dialogs.indexOf(kind) >= 0 && typeof dialogCorner === "number")
        return dialogCorner;
    if (kind === "nowplaying" || kind === "agentusage" || kind === "systemstats" || kind === "worldclock" || kind === "jose" || kind === "josebeside" || kind === "ongoing" || kind === "emoji" || kind === "tilingSuggest")
        return tokens.radiusPopover;
    if (kind === "dockstack")
        return tokens.radiusPanel;
    return tokens.radiusMenu;
}

// Log Out, Restart and Shut Down confirm with a countdown (ADR-0040 ID-21): left alone, the confirmation proceeds by
// itself after session.exitCountdownSeconds. The other confirmations (Force Quit, Empty Trash) never act without a click.
const countdowns = ["logout", "restart", "shutdown"];

function countsDown(action) {
    return countdowns.indexOf(action) >= 0;
}

// The sentence of a confirmation that counts down, `seconds` left: English's one second is its own string, the others a %n
// plural (docs/specs/i18n.md). "" for an action that does not count down.
function countdownMessage(action, seconds) {
    const one = seconds === 1;
    switch (action) {
    case "logout":
        return one ? qsTranslate("PopupKinds", "If you do nothing, you will be logged out automatically in 1 second.") : qsTranslate("PopupKinds", "If you do nothing, you will be logged out automatically in %n seconds.", "", seconds);
    case "restart":
        return one ? qsTranslate("PopupKinds", "If you do nothing, the computer will restart automatically in 1 second.") : qsTranslate("PopupKinds", "If you do nothing, the computer will restart automatically in %n seconds.", "", seconds);
    case "shutdown":
        return one ? qsTranslate("PopupKinds", "If you do nothing, the computer will shut down automatically in 1 second.") : qsTranslate("PopupKinds", "If you do nothing, the computer will shut down automatically in %n seconds.", "", seconds);
    }
    return "";
}

// A press on a bar title opens its menu while the button is down; the release then runs the row under the pointer. A release
// still on the bar (y above its bottom edge, output coordinates) never does: the menu stays open, as docs/specs/menubar.md 2c
// says. The menu sprouts from its title (Q-54) and takes input from its first frame, so while it grows its first row can lie
// under the title: a quick click on the Grassfield mark ran About Grassfield (reported 2026-12-13, PR #96). Unit-tested in
// tests/unit/tst_popupkinds.qml.
function releaseRunsRow(y, barHeight) {
    return y >= barHeight;
}

// Whether the pointer moved since `last` ({x, y}): one pixel or more. A surface that maps under a pointer at rest, or swaps the
// popup under it, reports the pointer again without any motion; walking the bar's menus with Left and Right then went back to the
// title under the pointer (audit of 2026-12-25, docs/specs/menubar.md 2a). `last` is null before the first report on the
// surface: that one counts as a motion only when the pointer opened the popup (`byPointer`).
function pointerMoved(last, x, y, byPointer) {
    if (last === null || last === undefined)
        return byPointer === true;
    return Math.abs(x - last.x) >= 1 || Math.abs(y - last.y) >= 1;
}

// The top of a popup centred on the output (a dialog, a sheet): raised a little (`raise`, a share of the output's height), and
// never over the menu bar: `margin` under it, whatever its height. {output, popup, raise, bar, margin} in px.
function centredTop(m) {
    return Math.max(m.bar + m.margin, (m.output - m.popup) / 2 - m.output * m.raise);
}

// The top of a popup kept inside the output: `wanted`, its foot `margin` from the bottom edge at the lowest, and never over the menu bar
// for one that is centred or that opens above its anchor when there is no room below (`free`: the emoji panel at the pointer; audit
// A4-27). A menu of the bar keeps its own place under it. {wanted, output, popup, free, bar, margin} in px.
function keptTop(m) {
    return Math.max(m.free ? m.bar + m.margin : 0, Math.min(m.output - m.popup - m.margin, m.wanted));
}

// The most a list inside a centred popup may be tall so that the popup fits between the menu bar and the bottom edge: `wanted`, or
// what is left once the rest of the popup (`chrome`) has its place; never under `least`.
function listRoom(m) {
    return Math.max(m.least, Math.min(m.wanted, m.output - m.bar - 2 * m.margin - m.chrome));
}
