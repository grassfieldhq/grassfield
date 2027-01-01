.pragma library

// Pure logic of Le Fil / The Feed (unit-tested, tests/unit/tst_notifcenter.qml).

// Key of the card that takes the keyboard focus when the focused card `lost` ({key, app, rank}: its group and its rank from the
// group's top, noted while it was displayed) LEFT the displayed rows (hidden by an arrival pushing it out of a collapsed group,
// by "Show Less" or a collapse, removed by a clear, an expiry or the app, any number of them in one event-loop turn). `oldKeys`
// are the displayed keys in display order as of the last settled state, `rows` the displayed rows NOW ({key, appName}). Only
// `rows` decides what exists; `oldKeys` only gives the visual neighbourhood. In order:
//  1. the card now in the same slot of the same group (same rank, clamped to the group's last displayed card);
//  2. else (the group is gone) the first card after the lost one's old place that is still displayed (the next group);
//  3. else the nearest card before it; else the first row; "" when no card is left.
function focusAfterGone(lost, oldKeys, rows) {
    const group = rows.filter(r => r.appName === lost.app);
    if (group.length > 0)
        return group[Math.min(Math.max(lost.rank, 0), group.length - 1)].key;
    const alive = {};
    rows.forEach(r => alive[r.key] = true);
    const at = oldKeys.indexOf(lost.key);
    if (at >= 0) {
        for (let i = at + 1; i < oldKeys.length; i++) {
            if (alive[oldKeys[i]])
                return oldKeys[i];
        }
        for (let i = at - 1; i >= 0; i--) {
            if (alive[oldKeys[i]])
                return oldKeys[i];
        }
    }
    return rows.length > 0 ? rows[0].key : "";
}

// Pointer-over counts per app: a card, and the x that sticks out of its corner, each count while hovered, so the
// group controls stay while any part of any card of the app is under the pointer, whatever order the enter and
// leave events arrive in. Returns the new counts (never negative); the input is not changed.
function hoverStep(counts, app, over) {
    // No prototype: an app may be named "constructor" or "__proto__".
    const next = Object.assign(Object.create(null), counts);
    next[app] = Math.max(0, (next[app] || 0) + (over ? 1 : -1));
    return next;
}

function isHovered(counts, app) {
    return (counts[app] || 0) > 0;
}

// Where the widget gallery sits on an output of w x h px (docs/specs/widgets.md: a panel at the bottom left that never covers the
// Dock). `t` carries the tokens {menubar, inset, insetLeft, width, maxHeight, fraction} and `dock` the Dock's footprint {left,
// right, bottom} on this output (zeros when the Dock is on another one). The panel keeps clear of the Dock on whichever edge it is, even while the Dock is
// auto-hidden (it would otherwise be covered the moment the Dock reveals). Returns {x, y, width, height}.
function galleryRect(w, h, t, dock) {
    const height = Math.max(0, Math.min(t.maxHeight, (h - t.menubar - dock.bottom) * t.fraction));
    return {
        x: t.insetLeft + dock.left,
        y: h - height - t.inset - dock.bottom,
        width: t.width,
        height: height
    };
}

// Where Tab goes around the Feed's head (ADR-0039 step 7; docs/design-system.md 12.11): its stops come before the cards, from left to
// right: Undo (`undoReady`: after a clear), Calm's switch (`calmReady`), then Clear All (`clearReady`: shown while there are
// notifications, and enabled), and under the head the day's card (`dayReady`; "day") and the timers' card (`timersReady`; "timers": its field, then its rows). `at`: "panel" (nothing focused yet), "close" (the footer's close disc), "undo", "calm", "clear",
// "cardsStart" (leaving the first card's region backwards) or "cardsEnd" (leaving the last card's region forwards). Answers "undo",
// "calm", "clear", "day", "timers", "firstCard" (the top card; with none, Qt's chain, or the edit button after the head), "close", "edit", or "" for
// Qt's own focus chain.
function headStep(at, forward, calmReady, clearReady, undoReady, timersReady, dayReady) {
    const ready = {undo: undoReady === true, calm: calmReady === true, clear: clearReady === true, day: dayReady === true, timers: timersReady === true};
    const order = ["undo", "calm", "clear", "day", "timers"];
    const stops = order.filter(s => ready[s]);
    switch (at) {
    case "panel":
        return forward ? (stops[0] || "firstCard") : "close";
    case "close":
        return forward ? (stops[0] || "firstCard") : "";
    case "cardsStart":
        return forward ? "" : (stops[stops.length - 1] || "close");
    case "cardsEnd":
        return forward ? "edit" : "";
    }
    const place = order.indexOf(at);
    if (place < 0)
        return "";
    if (forward)
        return order.slice(place + 1).find(s => ready[s]) || "firstCard";
    return order.slice(0, place).reverse().find(s => ready[s]) || "close";
}

// What a click on a card or a banner does (S1-16, S1-17). `c`: {own: the shell's own notice has something to do, action: the live
// notification has a default action, app: the application it comes from is installed or open, windows: how many windows it has open,
// feed: the click is in the Feed}. Returns {stay: nothing can be done, the card stays; run: run the notice's or the notification's
// action; show: "window" (the application's last used one comes forward, unless it did by itself), "launch" or ""}.
//   - a default action runs, and the application's window comes forward (an application without a window opens its own);
//   - without one the application comes forward or starts, whatever other actions the notification has (they are its buttons);
//   - from no application anyone knows and with nothing to run: a card of the Feed stays (it leads nowhere and would only be lost),
//     a banner goes.
function clickPlan(c) {
    if (c.own)
        return {stay: false, run: true, show: ""};
    if (!c.action && !c.app)
        return {stay: c.feed === true, run: false, show: ""};
    return {stay: false, run: c.action === true, show: c.windows > 0 ? "window" : c.action ? "" : "launch"};
}

// How far the banners go down to come under the In Progress capsule (Popups.capsuleHang {screen, left, right, foot}, null without one): 0 when
// it hangs on another display or clear of their column (columnWidth from the display's right edge), else to `gap` under its foot, from `top`, where
// they would rest.
function underCapsule(hang, screen, columnWidth, top, gap) {
    if (!hang || !screen || hang.screen !== screen.name || hang.right <= screen.width - columnWidth)
        return 0;
    return Math.max(0, hang.foot + gap - top);
}
