.pragma library

// The size of an output in LOGICAL pixels, the unit window positions and sizes are in (Hyprland's `at` / `size`, the Overview's
// layout area). A Hyprland monitor reports its size in device pixels, so on an output with scale 1.5 or 2 it is 1.5 or 2 times too
// large and a desktop miniature drawn from it shrinks the windows by the same factor.
//   screens: the shell's screens (name, width, height: logical), monitor: the Hyprland monitor ({width, height, lastIpcObject})
// Returns {w, h}; {w: 0, h: 0} when neither is known.
function logicalSize(screens, name, monitor) {
    if (screens) {
        for (let i = 0; i < screens.length; i++) {
            const s = screens[i];
            if (s && s.name === name && s.width > 0 && s.height > 0)
                return {w: s.width, h: s.height};
        }
    }
    if (!monitor || !(monitor.width > 0) || !(monitor.height > 0))
        return {w: 0, h: 0};
    const ipc = monitor.lastIpcObject;
    const scale = ipc && ipc.scale > 0 ? ipc.scale : 1;
    return {w: monitor.width / scale, h: monitor.height / scale};
}

// Whether one of `windows` (Hyprland's data of each: {at, size, mapped, hidden}, in the layout's coordinates) lies over `strip`
// ({x, y, width, height} of the output `monitor`). A window without a place yet (no data) does not count; one that only touches
// the strip's edge does not either.
function covered(windows, monitor, strip) {
    return !!monitor && windows.some(w => {
        if (!w || !w.at || !w.size || w.mapped === false || w.hidden === true)
            return false;
        const x = w.at[0] - monitor.x;
        const y = w.at[1] - monitor.y;
        return x < strip.x + strip.width && strip.x < x + w.size[0] && y < strip.y + strip.height && strip.y < y + w.size[1];
    });
}
