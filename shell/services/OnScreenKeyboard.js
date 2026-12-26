.pragma library

// The session's keyboard layouts as squeekboard reads them, GNOME's `sources` setting: "[('xkb','fr'),('xkb','ch+fr')]", the one in use
// first. `list`: Hyprland's [{layout, variant}]; `active`: the position of the one in use, -1 when it is not known. A name that is not an
// xkb name is left out; "us" when nothing is left.
function sourcesText(list, active) {
    const name = /^[A-Za-z0-9_-]{1,40}$/;
    const all = (list || []).slice();
    if (active > 0 && active < all.length)
        all.unshift(all.splice(active, 1)[0]);
    const ids = [];
    for (const s of all) {
        if (!s || !name.test(s.layout) || (s.variant && !name.test(s.variant)))
            continue;
        const id = s.variant ? s.layout + "+" + s.variant : s.layout;
        if (ids.indexOf(id) < 0)
            ids.push(id);
    }
    return "[" + (ids.length > 0 ? ids : ["us"]).map(id => "('xkb','" + id + "')").join(",") + "]";
}
