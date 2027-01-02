.pragma library

// Pure decisions of the menu bar's status area (no Quickshell types, tested by tests/unit/tst_statuslogic.qml).

// StatusNotifierItem Status as Quickshell numbers it (Passive, Active, NeedsAttention).
var PASSIVE = 0;
var NEEDS_ATTENTION = 2;

// A wheel's or a touchpad's movement in whole notches of 120, as a mouse wheel turns: `rest` is what earlier events left over,
// `delta` this event's angle. Returns {delta: the whole notches now, rest}. Turning back starts from nothing.
var NOTCH = 120;
function wheelNotches(rest, delta) {
    var total = (rest !== 0 && delta !== 0 && (rest > 0) !== (delta > 0) ? 0 : rest) + delta;
    var whole = Math.trunc(total / NOTCH) * NOTCH;
    return {delta: whole === 0 ? 0 : whole, rest: total - whole};
}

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

// Status-item panels (Quick Settings, Now Playing, In Progress, José): they stay open when the pointer leaves them or
// crosses the bar; only menus follow the pointer to another title or status item (docs/specs/menubar.md 2a).
var HOVER_PANELS = ["controlcenter", "nowplaying", "ongoing", "jose"];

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
// mandatory ones stay. Returns {key: true} for every hidden item. `gap` is the margin kept per item; `moreWidth` the width of the
// overflow item that holds the hidden ones and takes its room as soon as there is one.
function hiddenItems(available, items, gap, moreWidth) {
    var hidden = {};
    var total = 0;
    for (var i = 0; i < items.length; i++)
        total += items[i].width + (gap || 0);
    if (total > available)
        total += moreWidth || 0;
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

// The names applications give their Window menu, in their own languages (they translate it, Grassfield does not): lower case.
var WINDOW_TITLES = ["window", "windows", "fenêtre", "fenêtres", "fenster", "ventana", "ventanas", "finestra", "finestre", "janela",
    "janelas", "venster", "vensters", "fönster", "vindue", "vinduer", "vindu", "vinduer", "ikkuna", "ikkunat", "okno", "okna", "okná",
    "окно", "вікно", "прозорец", "прозор", "ablak", "pencere", "fereastră", "παράθυρο", "langas", "logs", "aken", "ウィンドウ",
    "窗口", "視窗", "창", "窓", "หน้าต่าง", "cửa sổ", "jendela", "نافذة", "חלון"];

// The application's own Window menu with Grassfield's window commands `own` at its end, after a line (L-12). The windows themselves
// (rows with a `ref`) are left out when the application lists every one of them already, by the same title.
function joinedWindowMenu(rows, own) {
    if (rows.length === 0)
        return own;
    var windows = own.filter(function (r) { return r.ref !== undefined; });
    var listed = windows.length > 0 && windows.every(function (w) { return rows.some(function (r) { return r.text === w.text; }); });
    var tail = listed ? own.filter(function (r) { return r.ref === undefined; }) : own.slice();
    while (listed && tail.length > 0 && tail[tail.length - 1].separator)
        tail.pop();
    return rows.concat([{separator: true}], tail);
}

// The place of the app's own Window menu among its menus' titles, -1 for none; `own` is Grassfield's word for it.
function windowMenuAt(titles, own) {
    var list = Array.isArray(titles) ? titles : [];
    for (var i = list.length - 1; i >= 0; i--) {
        var t = String(list[i]).trim().toLowerCase();
        if (t !== "" && (t === String(own || "").trim().toLowerCase() || WINDOW_TITLES.indexOf(t) >= 0))
            return i;
    }
    return -1;
}

// The names applications give their Help menu, in their own languages: lower case.
var HELP_TITLES = ["help", "aide", "hilfe", "ayuda", "aiuto", "ajuda", "hulp", "hjälp", "hjælp", "hjelp", "ohje", "pomoc", "pomoč", "nápověda",
    "pomocník", "справка", "помощь", "довідка", "помощ", "помоћ", "súgó", "yardım", "ajutor", "βοήθεια", "žinynas", "palīdzība", "abi",
    "ヘルプ", "帮助", "說明", "说明", "도움말", "วิธีใช้", "trợ giúp", "bantuan", "مساعدة", "עזרה"];

// Whether the last of an app's menus is its Help: Grassfield's Window title goes before it then, where a Window menu is looked for.
function helpIsLast(titles, own) {
    var list = Array.isArray(titles) ? titles : [];
    var t = list.length > 0 ? String(list[list.length - 1]).trim().toLowerCase() : "";
    return t !== "" && (t === String(own || "").trim().toLowerCase() || HELP_TITLES.indexOf(t) >= 0);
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
