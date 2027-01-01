.pragma library

// Hills drawn by rule (docs/design-system.md section 12.30): the landscape of a day, where each event is a hill, and the hills that rise from the field while the microphone is open. Pure.

const POINTS = 90;

// The hours that a day's landscape shows: whole hours, from `from` to `to` at least, and every event of it. `events`: [{start, end}] in hours of the day.
function span(events, from, to) {
    return {from: Math.max(0, Math.floor(Math.min(from, ...events.map(e => e.start)))), to: Math.min(24, Math.ceil(Math.max(to, ...events.map(e => e.end))))};
}

// How high the ground stands over the base at an hour: the longer an event, the wider and the higher its hill. 0 to 1.
function rise(events, hour) {
    return Math.min(1, events.reduce((sum, e) => {
        const length = Math.max(0.5, e.end - e.start);
        const wide = 0.5 + length * 0.42;
        return sum + Math.min(1, 0.5 + length * 0.17) * Math.exp(-Math.pow((hour - (e.start + e.end) / 2) / wide, 2));
    }, 0));
}

// The outline of the ground as an SVG path, in a picture of `w` x `h`: `far` for the hills behind. `room`: the height of the highest hill.
function ground(events, s, w, h, far, room) {
    const at = hour => far ? 26 + 9 * Math.sin(hour * 0.9 + 1) + room * 0.62 * rise(events, hour + 0.55) : 13 + 3 * Math.sin(hour * 1.6) + room * rise(events, hour);
    return _path(w, h, x => at(s.from + x * (s.to - s.from)));
}

// The top of the front hill at an hour, from the top of the picture.
function top(events, hour, h, room) {
    return h - (13 + 3 * Math.sin(hour * 1.6) + room * rise(events, hour));
}

// The sun at an hour: its height over the day, 0 at its ends and 1 in the middle.
function sun(hour, s) {
    return Math.sin(Math.PI * Math.max(0, Math.min(1, (hour - s.from) / Math.max(1, s.to - s.from))));
}

// One of the three hills of the microphone, `phase` in radians going round: it goes from one edge to the other and breathes, `level` 0 to 1.
function swell(i, phase, level, w, h) {
    const slow = [1.1, 1.7, 2.3][i], shift = [0.4, 2.1, 4.2][i], tall = [1, 0.74, 0.46][i];
    return _path(w, h, x => level * h * tall * Math.sin(Math.PI * x) * (0.62 + 0.2 * Math.sin(slow * Math.PI * x + shift + phase) + 0.18 * Math.sin(phase + shift)));
}

function _path(w, h, height) {
    let d = "M0 " + h;
    for (let i = 0; i <= POINTS; i++) {
        const x = i / POINTS;
        d += "L" + (x * w).toFixed(1) + " " + (h - Math.max(0, height(x))).toFixed(1);
    }
    return d + "L" + w + " " + h + "Z";
}
