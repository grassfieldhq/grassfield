.pragma library

// Who listens to a microphone or looks through a camera, from PipeWire's links (InputUse.qml; tests/unit/tst_inputuse.qml).

// `links`: [{source: {name, audio, video, sink, stream}, target: {id, stream, props}}], one per linked pair of nodes. A source of sound
// that is a device (never an output's monitor: a visualizer hears what the computer plays, not the person) linked to a program's
// stream is a microphone in use, a source of pictures that is no shared screen a camera. Left out: a filter's own stream (noise
// cancelling, echo cancelling: `node.link-group`; the program that listens to the filter counts) and a level meter
// (`stream.monitor`). Returns [{kind: "microphone" | "camera", id}], each stream once.
function streams(links) {
    const out = [];
    for (const l of Array.isArray(links) ? links : []) {
        const s = l ? l.source : null;
        const t = l ? l.target : null;
        if (!s || !t || s.sink || s.stream)
            continue;
        const p = t.props || {};
        if (p["node.link-group"] !== undefined || p["stream.monitor"] === "true")
            continue;
        const kind = s.video && s.name !== "xdg-desktop-portal-hyprland" ? "camera" : s.audio && t.stream ? "microphone" : "";
        if (kind !== "" && !out.some(o => o.kind === kind && o.id === t.id))
            out.push({kind: kind, id: t.id});
    }
    return out;
}

// The rows of the item's menu: the names of the programs of each kind, each once, in the order they came.
function programs(uses, kind) {
    const out = [];
    for (const u of uses) {
        if (u.kind === kind && out.indexOf(u.program) < 0)
            out.push(u.program);
    }
    return out;
}
