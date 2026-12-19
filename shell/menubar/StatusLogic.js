.pragma library

// Pure decisions of the menu bar's status area (no Quickshell types, tested by tests/unit/tst_statuslogic.qml).

// StatusNotifierItem Status as Quickshell numbers it (Passive, Active, NeedsAttention).
var PASSIVE = 0;
var NEEDS_ATTENTION = 2;

// A tray item gets a slot while it is alive and not Passive (the SNI spec: a Passive item "should be hidden or moved to
// an overflow"). `item` is the Quickshell SystemTrayItem; anything that is not an object (a dead handle) has no slot.
function trayShown(item) {
    if (!item || typeof item !== "object")
        return false;
    // No icon: nothing to draw yet (before the first GetAll) or never (a broken item); a slot would be a phantom.
    if (typeof item.icon !== "string" || item.icon === "")
        return false;
    return item.status !== PASSIVE;
}

function needsAttention(item) {
    return !!item && item.status === NEEDS_ATTENTION;
}

// What a press does, per the SNI semantics: ItemIsMenu (onlyMenu) means the primary click is the menu; otherwise the
// primary click is Activate, and the menu is the context menu (right click). The middle button is SecondaryActivate.
// button: "left" | "right" | "middle". Returns "menu" | "activate" | "secondary" | "none".
function clickAction(item, button) {
    if (!item)
        return "none";
    var menu = !!item.hasMenu;
    if (button === "middle")
        return "secondary";
    if (button === "right")
        return menu ? "menu" : "none";
    if (item.onlyMenu)
        return menu ? "menu" : "activate";
    return "activate";
}

// A hovering pointer may switch to this item's menu while another bar menu is open.
function opensMenu(item) {
    return !!item && !!item.hasMenu;
}

// Status-item panels (Quick Settings, Now Playing, In Progress): they stay open when the pointer leaves them or
// crosses the bar; only menus follow the pointer to another title or status item (docs/specs/menubar.md 2a).
var HOVER_PANELS = ["controlcenter", "nowplaying", "ongoing"];

function hoverTracks(kind) {
    return typeof kind === "string" && kind !== "" && HOVER_PANELS.indexOf(kind) < 0;
}

// A symbolic theme icon ("pods-buds-symbolic"): a one-colour glyph the freedesktop icon spec lets the host recolour, so
// the bar draws it in its own text colour, as dark or as light as the bar under it. An app's pixels are never recoloured.
function symbolicIcon(icon) {
    const value = String(icon || "");
    if (!value.startsWith("image://icon/"))
        return false;
    const rest = value.slice(13);
    const q = rest.indexOf("?");
    return /-symbolic$/.test(q < 0 ? rest : rest.slice(0, q));
}

// Accessible name: the app's title, else the tooltip, else its id.
function accessibleName(item) {
    if (!item)
        return "";
    var parts = [item.title, item.tooltipTitle, item.id];
    for (var i = 0; i < parts.length; i++) {
        if (typeof parts[i] === "string" && parts[i].trim() !== "")
            return parts[i].trim();
    }
    return "";
}

// Now Playing item (shown while the app has a session, i.e. playing or paused with a track loaded).
function nowPlayingShown(enabled, available, playing, title) {
    return !!enabled && !!available && (!!playing || (typeof title === "string" && title !== ""));
}

// Crowding (status items that would collide with the menus are hidden). items are in bar order, left to right:
// [{key, width, optional}]. `available` is the width the status area may use (the space between the application
// menus' right edge and the screen's right inset). Optional items are dropped leftmost first until the rest fits;
// mandatory ones stay. Returns {key: true} for every hidden item. `gap` is the margin kept per item.
function hiddenItems(available, items, gap) {
    var hidden = {};
    var total = 0;
    for (var i = 0; i < items.length; i++)
        total += items[i].width + (gap || 0);
    for (var at = 0; at < items.length && total > available; at++) {
        if (items[at].optional) {
            hidden[items[at].key] = true;
            total -= items[at].width + (gap || 0);
        }
    }
    return hidden;
}

// The application's own menus in the bar (UI audit 2026-12-09 § 10.2, R-8.5): `widths` are the titles' widths in the app's
// order, `room` the width they may use after the application name, `overflowWidth` the width of the overflow title. Every
// title shows when they all fit; otherwise the overflow title takes its room first and the titles that still fit show, in
// order, the trailing ones going into the overflow menu (so none leaves the keyboard cycle). Returns {shown, overflow}.
function menusShown(room, widths, overflowWidth) {
    var list = Array.isArray(widths) ? widths : [];
    var total = 0;
    for (var i = 0; i < list.length; i++)
        total += list[i];
    if (total <= room)
        return {shown: list.length, overflow: false};
    var left = room - overflowWidth;
    var n = 0;
    for (var k = 0; k < list.length; k++) {
        left -= list[k];
        if (left < 0)
            break;
        n++;
    }
    return {shown: n, overflow: true};
}

// The left titles the keyboard cycle reaches (Ctrl+F2, then Left/Right), in bar order: `titles` are the bar's children as
// [{name: objectName, visible, enabled}] (objectName "menubar-<kind>" or "menubar-<kind>:<title>"; an enabled of false
// skips the title). Returns [{kind, at}] with `at` the child's index, and `bridge` the index of an app menu among the app's
// menus (a hidden one, past the bar's room, is reached through the overflow title instead).
function cycleTitles(titles) {
    var out = [];
    var bridge = 0;
    var list = Array.isArray(titles) ? titles : [];
    for (var i = 0; i < list.length; i++) {
        var name = String(list[i].name || "");
        if (name.indexOf("menubar-") !== 0)
            continue;
        var sep = name.indexOf(":");
        var kind = sep < 0 ? name.slice(8) : name.slice(8, sep);
        var at = kind === "bridge" ? bridge++ : -1;
        if (!list[i].visible || list[i].enabled === false)
            continue;
        out.push({kind: kind, at: i, bridge: at});
    }
    return out;
}

// One step of the bar's keyboard cycle (R-8.3; docs/specs/menubar.md 2a): every item of the bar in bar order, the titles
// (the overflow title in the hidden titles' place), the status items and the clock. `opensMenu` holds, per item, whether it
// opens a menu; `at` is the item the keyboard is on (its menu open, or its focus ring shown); `direction` is +1 (Right) or
// -1 (Left), wrapping; `menuOpen` is true while a menu of the bar is open. With a menu open, a step onto an item that opens a
// menu opens it; onto any other item, and every step while no menu is open, it moves the focus ring there. Returns
// {at, action: "open" | "focus"}, or null when there is nowhere to go.
function cycleStep(opensMenu, at, direction, menuOpen) {
    var list = Array.isArray(opensMenu) ? opensMenu : [];
    if (list.length < 2 || at < 0 || at >= list.length || (direction !== 1 && direction !== -1))
        return null;
    var next = (at + direction + list.length) % list.length;
    return {at: next, action: menuOpen && list[next] === true ? "open" : "focus"};
}
