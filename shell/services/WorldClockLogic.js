.pragma library
.import "../widgets/Weather.js" as Weather

// The World Clock (docs/specs/menubar.md item 6, "World Clock"): the list of cities, the arithmetic of a row (its distance
// from your own time, its day, its daylight) and the weather request and answer. Pure functions, no I/O and no clock: the
// caller passes the instant (tests/unit/tst_worldclocklogic.qml). A city is its tzdata zone ("Asia/Tokyo"); its name and its
// wall time come from Grassfield.I18n's TimeZones, its point from zone1970.tab (TimeOfDay.reference).

const DAY_MS = 86400000;
const MINUTE_MS = 60000;
// A tzdata zone name; the settings contract checks the same (scripts/dev/gen-settings.py, rule zoneIds).
const ZONE_ID = /^[A-Za-z][A-Za-z0-9_+-]{0,31}(\/[A-Za-z0-9_+-]{1,32}){0,2}$/;

// The stored list as the clock reads it: good zone names, each once, at most `max`.
function zoneList(value, max) {
    const out = [];
    for (const v of Array.isArray(value) ? value : []) {
        if (out.length >= max)
            break;
        if (typeof v === "string" && ZONE_ID.test(v) && out.indexOf(v) < 0)
            out.push(v);
    }
    return out;
}

// The list with `zone` added at the end; the list as it is when the zone is bad, already there, your own, or the list full.
function added(list, zone, home, max) {
    const l = zoneList(list, max);
    if (typeof zone !== "string" || !ZONE_ID.test(zone) || zone === home || l.indexOf(zone) >= 0 || l.length >= max)
        return l;
    return l.concat([zone]);
}

// The list without `zone`.
function removed(list, zone, max) {
    return zoneList(list, max).filter(z => z !== zone);
}

// A city's distance from your own time, in minutes (its UTC offset less yours): {minutes, sign ("+", "-" or ""), hours,
// rest}, rest the minutes past the whole hours (India +5 h 30, Nepal +5 h 45). The caller words it (qsTr).
function distance(cityOffsetSeconds, homeOffsetSeconds) {
    const minutes = Math.round((cityOffsetSeconds - homeOffsetSeconds) / 60);
    const a = Math.abs(minutes);
    return {minutes: minutes, sign: minutes > 0 ? "+" : minutes < 0 ? "-" : "", hours: Math.floor(a / 60), rest: a % 60};
}

// How many calendar days the city's date is from yours (-1 yesterday, 0 today, 1 tomorrow), from two {year, month, day}.
function dayDelta(city, home) {
    if (!city || !home)
        return 0;
    return Math.round((Date.UTC(city.year, city.month - 1, city.day) - Date.UTC(home.year, home.month - 1, home.day)) / DAY_MS);
}

// The sun's declination (radians) on day `n` of the year: the NOAA series TimeOfDay.sun uses.
function declination(n) {
    const g = 2 * Math.PI / 365 * (n - 1);
    return 0.006918 - 0.399912 * Math.cos(g) + 0.070257 * Math.sin(g) - 0.006758 * Math.cos(2 * g) + 0.000907 * Math.sin(2 * g)
        - 0.002697 * Math.cos(3 * g) + 0.00148 * Math.sin(3 * g);
}

// The daylight of the city's date on its own 24 hours, from `sun` (TimeOfDay.sun's {rise, set} in epoch ms, or null for a
// polar day or night), the city's local midnight in epoch ms and its latitude:
// {kind: "normal"|"polarDay"|"polarNight"|"unknown", spans: [{from, to}] in 0..1 of the day, rise, set (epoch ms or 0)}.
// A sunset after midnight (or a sunrise before it, in another day's terms) lights both ends of the strip.
function daylight(sun, midnightMs, lat, year, month, day) {
    if (!isFinite(midnightMs))
        return {kind: "unknown", spans: [], rise: 0, set: 0};
    if (sun === null || sun === undefined) {
        if (!isFinite(lat))
            return {kind: "unknown", spans: [], rise: 0, set: 0};
        const n = Math.round((Date.UTC(year, month - 1, day) - Date.UTC(year, 0, 1)) / DAY_MS) + 1;
        // Summer at the pole the sun stays up: the latitude and the declination on the same side of the equator.
        const polarDay = (lat >= 0) === (declination(n) >= 0);
        return {kind: polarDay ? "polarDay" : "polarNight", spans: polarDay ? [{from: 0, to: 1}] : [], rise: 0, set: 0};
    }
    const from = (sun.rise - midnightMs) / DAY_MS;
    const to = (sun.set - midnightMs) / DAY_MS;
    const spans = [];
    // The lit stretch may cross either edge of the day: draw what lies inside, and wrap what lies outside to the other end.
    for (const shift of [-1, 0, 1]) {
        const a = Math.max(0, from + shift), b = Math.min(1, to + shift);
        if (b > a)
            spans.push({from: a, to: b});
    }
    return {kind: "normal", spans: spans, rise: sun.rise, set: sun.set};
}

// Where now falls on the city's day (0..1).
function dayFraction(nowMs, midnightMs) {
    return Math.max(0, Math.min(1, (nowMs - midnightMs) / DAY_MS));
}

// Whether `fraction` of the day is inside a lit span.
function lit(spans, fraction) {
    return (spans || []).some(s => fraction >= s.from && fraction < s.to);
}

// Whether `minutes` past midnight is within ["HH:MM", "HH:MM") (the artwork's fixed hours, Tokens.wallpaperPhaseFixed*).
function withinHours(minutes, from, to) {
    const m = t => {
        const x = /^(\d{1,2}):(\d{2})$/.exec(String(t || ""));
        return x ? Number(x[1]) * 60 + Number(x[2]) : NaN;
    };
    const a = m(from), b = m(to);
    return isFinite(a) && isFinite(b) && minutes >= a && minutes < b;
}

// The ms until the next whole minute (a clock that shows minutes wakes then).
function untilNextMinute(nowMs) {
    return MINUTE_MS - (nowMs % MINUTE_MS) + 50;
}

// The weather: wttr.in's compact report (format j2: the current conditions and three days, about 3 KB) for the city's
// point, one request per city through the Weather widget's own curl vector (Weather.fetchArgs: no ~/.curlrc, https only,
// bounded time and size). The same service as the Weather widget (ADR-0045 OC-14). "" for a base that is neither wttr.in
// nor a loopback test server (Weather.devBaseUrl), or a point that is not one.
function reportUrl(base, point) {
    if ((base !== Weather.BASE_URL && Weather.devBaseUrl(base) === "") || !point || !isFinite(point.lat) || !isFinite(point.lon))
        return "";
    return base + "/" + point.lat.toFixed(2) + "," + point.lon.toFixed(2) + "?format=j2";
}

// The report's current conditions: {tempC, tempF, code} (code a WWO code, Weather.condition's), or null when it is not one.
function parseCurrent(text, maxBytes) {
    if (typeof text !== "string" || text.length > maxBytes)
        return null;
    let data;
    try {
        data = JSON.parse(text);
    } catch (e) {
        return null;
    }
    const c = data && Array.isArray(data.current_condition) ? data.current_condition[0] : null;
    if (!c || typeof c !== "object")
        return null;
    const n = v => (typeof v === "string" && /^-?\d+(\.\d+)?$/.test(v.trim()) ? Number(v) : NaN);
    const tempC = n(c.temp_C), tempF = n(c.temp_F), code = n(c.weatherCode);
    if (!isFinite(tempC) || !isFinite(code))
        return null;
    return {tempC: tempC, tempF: isFinite(tempF) ? tempF : tempC * 9 / 5 + 32, code: code};
}

// The zones whose reading is missing or older than `refreshMs` at `nowMs`, in the order shown (readings: {zone: {at}}).
function due(zones, readings, nowMs, refreshMs) {
    return (zones || []).filter(z => {
        const r = readings ? readings[z] : null;
        return !r || !(r.at > 0) || nowMs - r.at >= refreshMs;
    });
}
