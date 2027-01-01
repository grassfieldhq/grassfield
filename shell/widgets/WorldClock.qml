pragma ComponentBehavior: Bound
pragma Singleton
import qs.lib
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import Grassfield.I18n
import "WorldClockLogic.js" as Logic
import "Weather.js" as Weather

// The World Clock (docs/specs/menubar.md item 6, "World Clock"): your own city (the system's time zone, DayPhase.zone) and
// the cities of menubar.worldClockZones, each with its wall time (Grassfield.I18n's TimeZones, tzdata through QTimeZone),
// its day against yours, its daylight (sunrise and sunset at the zone's zone1970.tab point, TimeOfDay.sun) and its weather.
// Everything runs only while a popover shows it (`users` > 0): the clock wakes at each minute, and the weather of a city is
// read when it is missing or older than worldClock.weatherRefreshMs, one wttr.in request at a time (the Weather widget's
// service and curl vector, ADR-0045 OC-14), never while the session is locked or the network is down. A dev session fetches
// only from the Weather widget's loopback test server (GRASSFIELD_WEATHER_BASE_URL), never wttr.in.
Singleton {
    id: root

    // Open popovers.
    property int users: 0
    readonly property bool active: root.users > 0

    readonly property int maxCities: Tokens.worldClockMaxCities
    readonly property string home: DayPhase.zone !== "" ? TimeZones.normalizeId(DayPhase.zone) : ""
    // Your cities besides your own, in order.
    readonly property var zones: Logic.zoneList(Settings.menubarWorldClockZones, root.maxCities).filter(z => z !== root.home)
    readonly property var shown: (root.home !== "" ? [root.home] : []).concat(root.zones)
    readonly property bool full: root.zones.length >= root.maxCities

    readonly property string localeName: Settings.regionFormats !== "auto" ? Settings.regionFormats : Qt.locale().name
    readonly property bool fahrenheit: Weather.fahrenheitFor(Settings.regionFormats, Weather.measurementLocale(Quickshell.env("LC_ALL"), Quickshell.env("LC_MEASUREMENT"), Quickshell.env("LANG")))

    // The instant the rows show; moved at each minute while a popover is open.
    property double nowMs: Date.now()
    // {zone: {at, tempC, tempF, code, failed}}: the last reading of each city, kept while the shell runs.
    property var readings: ({})

    // The rows, your own first: {zone, here, city, info (TimeZones.info), distance (Logic.distance), dayDelta, daylight
    // (Logic.daylight), fraction (now on the city's day, 0..1), lit, weather ({temp, key, symbol}) or null}.
    readonly property var rows: {
        const out = [];
        const tables = DayPhase.tables;
        const homeInfo = root.home !== "" ? TimeZones.info(root.home, root.nowMs, root.localeName) : null;
        for (const zone of root.shown) {
            const i = TimeZones.info(zone, root.nowMs, root.localeName);
            if (!i.valid)
                continue;
            const point = tables ? TimeOfDay.reference(zone, tables.z1970, tables.ztab, tables.links) : null;
            const midnight = Date.UTC(i.year, i.month - 1, i.day) - i.offsetSeconds * 1000;
            const sun = point ? TimeOfDay.sun(i.year, i.month, i.day, point.lat, point.lon) : null;
            const daylight = Logic.daylight(sun, midnight, point ? point.lat : NaN, i.year, i.month, i.day);
            const fraction = Logic.dayFraction(root.nowMs, midnight);
            // No point for the zone: the artwork's fixed hours of day.
            const lit = daylight.kind === "unknown" ? Logic.withinHours(i.hour * 60 + i.minute, Tokens.wallpaperPhaseFixedDay, Tokens.wallpaperPhaseFixedEvening) : Logic.lit(daylight.spans, fraction);
            const r = root.readings[zone];
            const c = r && isFinite(r.tempC) ? Weather.condition(r.code, !lit) : null;
            out.push({
                zone: zone,
                here: zone === root.home,
                city: i.cityLocal !== "" ? i.cityLocal : i.city,
                info: i,
                distance: homeInfo && homeInfo.valid ? Logic.distance(i.offsetSeconds, homeInfo.offsetSeconds) : Logic.distance(0, 0),
                dayDelta: homeInfo && homeInfo.valid ? Logic.dayDelta(i, homeInfo) : 0,
                daylight: daylight,
                fraction: fraction,
                lit: lit,
                weather: c ? {temp: root.fahrenheit ? r.tempF : r.tempC, key: c.key, symbol: c.symbol} : null
            });
        }
        return out;
    }

    function add(zone: string): void {
        Settings.setMenubarWorldClockZones(Logic.added(root.zones, TimeZones.normalizeId(zone), root.home, root.maxCities));
    }

    function remove(zone: string): void {
        Settings.setMenubarWorldClockZones(Logic.removed(root.zones, zone, root.maxCities));
    }

    // Cities for the search field: TimeZones.find's cities, those not shown yet.
    function search(query: string): var {
        const q = query.trim();
        if (q === "")
            return [];
        return TimeZones.find(q, Tokens.worldClockSearchResults * 2, root.localeName).filter(m => m.kind === "city" && root.shown.indexOf(m.id) < 0).slice(0, Tokens.worldClockSearchResults);
    }

    onActiveChanged: {
        if (!root.active)
            return;
        root.nowMs = Date.now();
        tick.interval = Logic.untilNextMinute(root.nowMs);
        root.fetchNext();
    }
    onShownChanged: root.fetchNext()

    Timer {
        id: tick
        running: root.active
        onTriggered: {
            root.nowMs = Date.now();
            tick.interval = Logic.untilNextMinute(root.nowMs);
            tick.restart();
        }
    }

    // ---- Weather ----
    readonly property string baseUrl: Mode.dev ? Weather.devBaseUrl(Mode.devValue("WEATHER_BASE_URL")) : Weather.BASE_URL
    property string fetching: ""
    property string fetchOut: ""
    property int fetchExit: -1
    property bool gotOut: false
    property bool gotExit: false
    // Observable by tests and the journal.
    property int fetchCount: 0

    Timer {
        interval: Tokens.worldClockWeatherRefreshMs
        running: root.active
        repeat: true
        onTriggered: root.fetchNext()
    }

    Connections {
        target: SessionState
        function onLockedChanged(): void {
            root.fetchNext();
        }
    }

    Connections {
        target: Connectivity
        function onFullyConnectedChanged(): void {
            root.fetchNext();
        }
    }

    // The next city whose reading is due, if any may be fetched now.
    function fetchNext(): void {
        if (!root.active || fetchProc.running || root.fetching !== "" || SessionState.locked || root.baseUrl === "")
            return;
        if (!Mode.dev && !Connectivity.fullyConnected)
            return;
        const tables = DayPhase.tables;
        if (!tables)
            return;
        for (const zone of Logic.due(root.shown, root.readings, Date.now(), Tokens.worldClockWeatherRefreshMs)) {
            const point = TimeOfDay.reference(zone, tables.z1970, tables.ztab, tables.links);
            const url = point ? Logic.reportUrl(root.baseUrl, point) : "";
            if (Weather.fetchArgs(url, Tokens.worldClockWeatherFetchSeconds, Tokens.worldClockWeatherMaxBytes) === null)
                continue;
            root.fetching = zone;
            root.fetchCount++;
            root.fetchOut = "";
            root.fetchExit = -1;
            root.gotOut = false;
            root.gotExit = false;
            fetchProc.didStart = false;
            fetchTimeout.interval = 2 * Tokens.worldClockWeatherFetchSeconds * 1000;
            fetchTimeout.restart();
            fetchProc.ask(url, Tokens.worldClockWeatherFetchSeconds, Tokens.worldClockWeatherMaxBytes);
            return;
        }
    }

    function fetchDone(): void {
        if (!(root.gotOut && root.gotExit) || root.fetching === "")
            return;
        joinTimer.stop();
        fetchTimeout.stop();
        const zone = root.fetching;
        const parsed = root.fetchExit === 0 ? Logic.parseCurrent(root.fetchOut, Tokens.worldClockWeatherMaxBytes) : null;
        const previous = root.readings[zone] || {tempC: NaN, tempF: NaN, code: -1};
        const next = Object.assign({}, root.readings);
        // A failure keeps the last good values and waits for the next round.
        next[zone] = parsed !== null ? Object.assign({at: Date.now(), failed: false}, parsed) : Object.assign({}, previous, {at: Date.now(), failed: true});
        if (parsed === null)
            console.warn("world clock: no weather for " + zone + " (" + (root.fetchExit !== 0 ? "curl exit " + root.fetchExit : "unreadable answer") + ")");
        root.readings = next;
        root.fetchOut = "";
        root.fetching = "";
        Qt.callLater(root.fetchNext);
    }

    PlaceFetch {
        id: fetchProc
        // Set by started: a run that ends without it never started (curl missing).
        property bool didStart: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.fetchOut = text;
                root.gotOut = true;
                root.fetchDone();
            }
        }
        onStarted: didStart = true
        // Quickshell sends no `exited` when a start fails, only running going back to false without a `started`.
        onRunningChanged: {
            if (!running && !didStart) {
                root.fetchExit = 127;
                root.gotOut = true;
                root.gotExit = true;
                root.fetchDone();
            }
        }
        // qmllint disable signal-handler-parameters
        onExited: exitCode => {
            root.fetchExit = exitCode;
            root.gotExit = true;
            // The output may never arrive when the process could not start at all.
            joinTimer.start();
            root.fetchDone();
        }
        // qmllint enable signal-handler-parameters
    }

    Timer {
        id: joinTimer
        interval: Tokens.motionFast
        onTriggered: {
            root.gotOut = true;
            root.fetchDone();
        }
    }

    // curl stops itself at --max-time; a run that outlives twice that is killed.
    Timer {
        id: fetchTimeout
        onTriggered: {
            if (fetchProc.running)
                fetchProc.signal(9);
        }
    }
}
