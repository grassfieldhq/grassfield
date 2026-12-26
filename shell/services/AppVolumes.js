.pragma library

// The volume of each app (AppVolumes.qml; tests/unit/tst_appvolumes.qml): the streams that play, by program.

// Streams that belong to no app a person would look for: a sound of the session (an alert, a notification, a preview: their level is in
// Settings > Sound), and a filter's own (noise cancelling, an equaliser).
function shown(props) {
    const p = props || {};
    const role = String(p["media.role"] || "");
    return role !== "Notification" && role !== "event" && role !== "Event" && p["node.link-group"] === undefined;
}

// `streams`: [{id, program, volume, muted}]. One row a program, in the order its first stream came: {program, ids, volume (the loudest of
// its streams), muted (all of them)}. `held`: the names of the rows on screen, which keep their places while someone looks at them.
function rows(streams, held) {
    // No prototype: a program may be named "constructor".
    const byName = Object.create(null);
    const order = [];
    for (const s of streams || []) {
        const r = byName[s.program];
        if (r === undefined) {
            order.push(s.program);
            byName[s.program] = {program: s.program, ids: [s.id], volume: s.volume, muted: s.muted === true};
        } else {
            r.ids.push(s.id);
            r.volume = Math.max(r.volume, s.volume);
            r.muted = r.muted && s.muted === true;
        }
    }
    const kept = (held || []).filter(n => byName[n] !== undefined);
    return kept.concat(order.filter(n => kept.indexOf(n) < 0)).map(n => byName[n]);
}
