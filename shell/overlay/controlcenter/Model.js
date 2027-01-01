.pragma library

// Pure logic of Quick Settings (no QML types, unit-tested in tests/unit/tst_ccmodel.qml).

// Wi-Fi rows: {name, strength 0..1, secured, enterprise, connected, known, connecting, net}.
// Hidden (empty) names are dropped, duplicates (same SSID on several access points) keep the
// strongest one, the connected network comes first, then by strength, then by name.
function sortNetworks(rows) {
    const best = {};
    for (let i = 0; i < rows.length; i++) {
        const r = rows[i];
        if (!r || r.name === "")
            continue;
        const prev = best[r.name];
        if (!prev || (r.connected && !prev.connected) || (r.connected === prev.connected && r.strength > prev.strength))
            best[r.name] = r;
    }
    return Object.keys(best).map(k => best[k]).sort((a, b) => {
        if (a.connected !== b.connected)
            return a.connected ? -1 : 1;
        if (a.strength !== b.strength)
            return b.strength - a.strength;
        return a.name.localeCompare(b.name);
    });
}

// The glyph of a network's strength (0 to 1): one, two or three arcs, the same thresholds as the menu bar's.
function signalIcon(strength) {
    return strength < 0.34 ? "wifi-1" : (strength < 0.67 ? "wifi-2" : "wifi-3");
}

// What clicking a Wi-Fi row does: "details" | "connect" | "password" | "signin".
// The network in use shows its details, where Disconnect is a button of its own: a click never cuts a connection. A network
// that asks for an account (802.1X) has more to fill in than a password: Settings has its form.
function networkAction(row) {
    if (row.connected)
        return "details";
    if (row.known || !row.secured)
        return "connect";
    return row.enterprise ? "signin" : "password";
}

// The notification of a network that wants a sign-in, as notify-send's argument vector: one action, a click on it (the network's name
// is anyone's text: an argument after "--", never an option, and libnotify's markup characters written out).
function signInNotice(title, body, open) {
    const plain = t => String(t).replace(/[\u0000-\u001f\u007f]/g, " ").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    return ["notify-send", "--app-name=Grassfield", "--icon=network-wireless", "--action=default=" + String(open), "--", String(title).replace(/[\u0000-\u001f\u007f]/g, " "), plain(body)];
}

// How strong a signal is, as a key the views word: "strong" | "fair" | "weak" (the thirds of the Wi-Fi symbol).
function signalKey(strength) {
    return strength < 0.34 ? "weak" : strength < 0.67 ? "fair" : "strong";
}

// Paired Bluetooth devices: {name, paired, connected, battery (0..1 or -1), dev}; connected first, then by name.
function sortDevices(rows) {
    return rows.filter(r => r.paired).sort((a, b) => {
        if (a.connected !== b.connected)
            return a.connected ? -1 : 1;
        return a.name.localeCompare(b.name);
    });
}

// A list that does not re-sort under the pointer (UI audit of 2026-12-12, M6): while the pointer or the keyboard is on the list,
// the rows keep the order they are shown in. `shown` is the order on screen, `fresh` the newly sorted rows, `keyOf` a row's
// identity (its network name, its device). A row still there keeps its place and takes its fresh values; a row gone leaves;
// a new row comes last, in the fresh order. With nothing on screen the fresh order is the order.
function holdOrder(shown, fresh, keyOf) {
    if (!shown || shown.length === 0)
        return fresh;
    const key = keyOf || (r => r.name);
    // No prototype: the keys are network names, anyone's strings ("constructor").
    const byKey = Object.create(null);
    for (let i = 0; i < fresh.length; i++)
        byKey[key(fresh[i])] = fresh[i];
    const out = [];
    const placed = Object.create(null);
    for (let i = 0; i < shown.length; i++) {
        const k = key(shown[i]);
        if (byKey[k] !== undefined && !placed[k]) {
            out.push(byKey[k]);
            placed[k] = true;
        }
    }
    for (let i = 0; i < fresh.length; i++) {
        const k = key(fresh[i]);
        if (!placed[k]) {
            out.push(fresh[i]);
            placed[k] = true;
        }
    }
    return out;
}

// A device's charge (0..1) in whole percent, -1 when it does not say. The sign is the view's (qsTr("%1%")): it is written with a space in
// some languages.
function batteryPercent(battery) {
    return battery >= 0 ? Math.round(battery * 100) : -1;
}

// Audio rows: nodes → {label, isDefault, node}, alphabetical.
function audioRows(nodes, defaultNode, describe) {
    return nodes.map(n => ({label: describe(n), isDefault: n === defaultNode, node: n}))
        .sort((a, b) => a.label.localeCompare(b.label));
}

// Next index for arrow navigation over `count` items (no wrap).
function stepIndex(current, count, delta) {
    if (count <= 0)
        return -1;
    if (current < 0)
        return delta > 0 ? 0 : count - 1;
    return Math.max(0, Math.min(count - 1, current + delta));
}

// Spatial arrow navigation between focusable controls (Quick Settings): rects are {x, y, w, h} in one
// coordinate space, `current` the index of the focused one, (dx, dy) the direction (one of them non-zero).
// A candidate must lie wholly beyond the current control in that direction (and, sideways, share a row with it);
// vertically, those that overlap it in x win over the others, then the smallest gap, then the closest centre. Returns -1 when there is none.
function navTarget(rects, current, dx, dy) {
    if (current < 0 || current >= rects.length)
        return -1;
    const c = rects[current];
    const horizontal = dx !== 0;
    let best = -1;
    let bestKey = null;
    for (let i = 0; i < rects.length; i++) {
        if (i === current)
            continue;
        const r = rects[i];
        let gap;
        let overlap;
        let off;
        if (horizontal) {
            gap = dx > 0 ? r.x - (c.x + c.w) : c.x - (r.x + r.w);
            overlap = Math.min(c.y + c.h, r.y + r.h) - Math.max(c.y, r.y) > 0;
            off = Math.abs((r.y + r.h / 2) - (c.y + c.h / 2));
        } else {
            gap = dy > 0 ? r.y - (c.y + c.h) : c.y - (r.y + r.h);
            overlap = Math.min(c.x + c.w, r.x + r.w) - Math.max(c.x, r.x) > 0;
            off = Math.abs((r.x + r.w / 2) - (c.x + c.w / 2));
        }
        if (gap < -1 || (horizontal && !overlap))
            continue;
        const key = [overlap ? 0 : 1, Math.max(0, gap), off];
        if (bestKey === null || key[0] < bestKey[0] || (key[0] === bestKey[0] && (key[1] < bestKey[1] || (key[1] === bestKey[1] && key[2] < bestKey[2])))) {
            best = i;
            bestKey = key;
        }
    }
    return best;
}

// Subtitle of the Appearance tile for the stored setting; `labels` = {light, dark, auto} (translated by the caller).
function appearanceLabel(setting, labels) {
    return setting === "light" ? labels.light : (setting === "auto" ? labels.auto : labels.dark);
}

// Quickshell ConnectionFailReason (enum order: Unknown, NoSecrets, WifiClientDisconnected,
// WifiClientFailed, WifiAuthTimeout, WifiNetworkLost) -> a stable key the UI translates.
function failReasonKey(reason) {
    switch (reason) {
    case 1: return "noSecrets";
    case 2: return "disconnected";
    case 3: return "failed";
    case 4: return "timeout";
    case 5: return "lost";
    default: return "unknown";
    }
}

// The columns of the grid (docs/design-system.md section 12.12).
const COLUMNS = 4;

// Whether a toggle that can be reached another way (Wireless Display) is shown after `cells` cells of tiles: always on a display with room for
// one row more, else only in the place beside the last tile, which would have a row of its own.
function spareTile(cells, roomy) {
    return roomy === true || cells % COLUMNS === 0;
}

// How wide the toggles' last tile is after `cells` cells of tiles: what is left of the row they end in, so no hole
// closes the grid; a row of its own when nothing is left, or one cell only (its state is in words, which take two at least).
function closingCols(cells) {
    const left = COLUMNS - cells % COLUMNS;
    return left === 1 ? COLUMNS : left;
}

// A menu's rows with one rule between two groups, whatever is hidden between them, and none first or last.
function oneRule(items) {
    return items.filter((item, at) => !item.separator || (at > 0 && !items[at - 1].separator && items.slice(at).some(next => !next.separator)));
}
