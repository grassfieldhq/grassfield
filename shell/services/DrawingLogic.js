.pragma library

// Pure logic of Drawing.qml (cahier des charges 5.2; audit of 2026-12-25, A11-43): what a computer that draws without a graphics card
// gets. Unit-tested in tests/unit/tst_drawing.qml.
//
// `software`: what this session draws with (true the processor, false a graphics card). `now`: {lowered, level, reduceMotion}, the
// settings in force. Returns the settings to write, {} for none.
//   - the first time on the processor: the Opaque level and reduced motion, in place of the defaults only (a Light Mist was chosen);
//     `lowered` remembers it, so what the person sets back stays theirs at the next login;
//   - a graphics card draws again: the two defaults come back, in place of what was lowered only.
function changes(software, now) {
    const out = {};
    if (software === true && now.lowered !== true) {
        out["material.lowered"] = true;
        if (now.level === "mist")
            out["material.level"] = "opaque";
        if (now.reduceMotion === false)
            out["accessibility.reduceMotion"] = true;
    } else if (software === false && now.lowered === true) {
        out["material.lowered"] = false;
        if (now.level === "opaque")
            out["material.level"] = "mist";
        if (now.reduceMotion === true)
            out["accessibility.reduceMotion"] = false;
    }
    return out;
}

// The answer of `omarchy-hw-software-rendering`: 0 the processor, 1 a graphics card, anything else no answer (null: nothing changes).
function answer(exitCode) {
    return exitCode === 0 ? true : exitCode === 1 ? false : null;
}
