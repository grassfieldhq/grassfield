.pragma library

// What the window controls (the capsule) and the toolbar do to their window (ADR-0015; cahier des charges R-4.1). Pure functions over a QtQuick Window (or a
// stand-in with the same methods), unit-tested in tests/unit/tst_windowcontrols.qml. Every action is a plain xdg-toplevel
// request made by Qt (close, set_minimized, set_maximized / unset_maximized, set_fullscreen / unset_fullscreen,
// move): no compositor plugin is needed to send them, the plugin only completes minimize (ADR-0015, Q4).

// QWindow::Visibility.
const MAXIMIZED = 4;
const FULL_SCREEN = 5;

// A window's first extent on its screen (UI audit 2026-12-09 § 10.2, R-8.5): the size its token asks for, made smaller to fit
// the screen's free area (`available`: the screen's available extent, less `reserved`: what the menu bar, the Dock and the
// title-bar margin of config/hypr/grassfield/placement.lua's fit keep), never under the window's minimum. No screen known
// (0): the token's size.
function initialExtent(want, minimum, available, reserved) {
    if (!(available > 0))
        return want;
    return Math.max(minimum, Math.min(want, Math.floor(available - reserved)));
}

function isFullScreen(win) {
    return !!win && win.visibility === FULL_SCREEN;
}

function close(win) {
    if (win)
        win.close();
}

function minimize(win) {
    if (win)
        win.showMinimized();
}

// Zoom: the window fills the work area (menu bar and Dock stay), or goes back. With `fullScreen` (Option/Alt held)
// it is the true full screen instead, which a second request leaves.
//
// Hyprland toggles the maximized mode on any maximize request, whatever its value, and in the Grassfield session it
// sends the xdg "maximized" state to a floating window, so Qt believes a normal window is Maximized: showNormal() is then
// the request that reaches the compositor, and it toggles (spike step 4, ADR-0015). Where the compositor tracks the state
// honestly (no Grassfield session), the same branch sends set_maximized for a normal window. The decision therefore reads
// Qt's state only to choose the request, never to draw anything.
function zoom(win, fullScreen) {
    if (!win)
        return;
    if (fullScreen) {
        if (win.visibility === FULL_SCREEN)
            win.showNormal();
        else
            win.showFullScreen();
        return;
    }
    if (win.visibility === FULL_SCREEN || win.visibility === MAXIMIZED)
        win.showNormal();
    else
        win.showMaximized();
}

// A double-click on empty toolbar space does what `windows.titlebarDoubleClick` says: "fill" (the default since ADR-0036
// D78) and "zoom" are the zoom light's request, "minimize" or "none". Anything else counts as "zoom". With the compositor
// plugin's window-tiling the zoom request is Grassfield's Zoom, which fills the window with the tiling margins and brings
// back its box (ADR-0015 Q4 amended); without it, Hyprland's maximized mode. Returns what it did.
function doubleClick(win, action, canMinimize) {
    const what = action === "minimize" || action === "none" ? action : "zoom";
    if (what === "minimize") {
        if (canMinimize === false)
            return "none";
        minimize(win);
    } else if (what === "zoom") {
        zoom(win, false);
    }
    return what;
}

// The menu of the other button on the empty space of a window's bar: `t` the words {minimize, zoom, fullScreen, close}. A window of fixed
// size neither fills the screen nor goes full screen. The zoom row says both ways: Qt cannot tell which one it is (see `zoom`).
function menuRows(canMinimize, resizable, t) {
    const rows = [{id: "minimize", text: t.minimize, enabled: canMinimize !== false}];
    if (resizable)
        rows.push({id: "zoom", text: t.zoom}, {separator: true}, {id: "fullScreen", text: t.fullScreen});
    return rows.concat([{separator: true}, {id: "close", text: t.close}]);
}

function runMenu(win, id) {
    if (id === "minimize")
        minimize(win);
    else if (id === "zoom" || id === "fullScreen")
        zoom(win, id === "fullScreen");
    else if (id === "close")
        close(win);
}

// Which glyph the zoom button shows: "zoom" (the square) normally, "arrows" while Option/Alt is held (the click then asks for
// true full screen; the capsule is hidden once the window is in full screen).
function zoomGlyph(altHeld) {
    return altHeld ? "arrows" : "zoom";
}

// Geometry of the capsule (cahier des charges R-4.1.3, R-4.1.5; docs/design-system.md, the Capsule component), from the
// tokens: `tokens` = {height, button, padding, gap, insetUnified, insetTitlebar, unifiedHeight, titlebarHeight}. The capsule is
// centred in its row (style "unified": 52 px, "titlebar": 32 px), `inset` from the window's side; `side` "right" puts it at the
// right end of an item as wide as the capsule plus its inset (the host places that item at the window's right edge).
// Returns {x0, y0, width, height, button, pitch, padding, inset, extent}: x0/y0 the capsule's top-left in the item, pitch from
// one button to the next, extent the item's width (capsule and inset).
function capsuleGeometry(style, side, tokens) {
    const row = style === "titlebar" ? tokens.titlebarHeight : tokens.unifiedHeight;
    const inset = style === "titlebar" ? tokens.insetTitlebar : tokens.insetUnified;
    const width = 2 * tokens.padding + 3 * tokens.button + 2 * tokens.gap;
    return {
        x0: side === "right" ? 0 : inset,
        y0: (row - tokens.height) / 2,
        width: width,
        height: tokens.height,
        button: tokens.button,
        pitch: tokens.button + tokens.gap,
        padding: tokens.padding,
        inset: inset,
        extent: width + inset
    };
}

// The row height of a style.
function rowHeight(style, tokens) {
    return style === "titlebar" ? tokens.titlebarHeight : tokens.unifiedHeight;
}

// A press on the zoom button longer than the layout menu's delay (`window.capsuleMenuDelayMs`) is a long press: it opens the
// layout menu (the compositor plugin, which sees the pointer rest over the button, R-4.1.3) and never zooms.
function zoomOnRelease(heldMs, delayMs) {
    return heldMs < delayMs;
}

// ADR-0015 Q4(b): minimize needs the compositor plugin (Hyprland does nothing on set_minimized), so an app greys its
// minimize light when the plugin is absent, as every unavailable action is greyed. The shell writes its capabilities to one
// small file (apps/chromecaps.h holds the location and the same rule in C++). `text` is the file's content, "" when there is
// none. Only a readable file that says the plugin is absent, or lacks the "minimize" feature, greys the light; anything else
// is "not known" and leaves it enabled.
function minimizeAvailable(text) {
    let o = null;
    try {
        o = JSON.parse(text);
    } catch (e) {
        return true;
    }
    if (!o || typeof o !== "object" || o.v !== 1 || typeof o.pluginPresent !== "boolean")
        return true;
    if (!o.pluginPresent)
        return false;
    if (!Array.isArray(o.features))
        return true;
    return o.features.indexOf("minimize") >= 0;
}
