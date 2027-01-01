import QtQuick
import QtTest
import "../../shell/widgets/Weather.js" as Weather
import "../../shell/widgets/Registry.js" as Registry

// The Weather widget's rules (shell/widgets/Weather.js; ADR-0045 OC-14, docs/specs/widgets.md), offline: a j1 report written
// for the test (tests/unit/fixtures/weather-j1.json, Paris at 4:15 PM on 2026-11-04; no network), Omarchy's location file,
// the wttr.in request and curl's vector, Edit Location…'s command, the condition of every WWO code, the unit of the formats
// and the fetch schedule.
TestCase {
    name: "Weather"

    readonly property int maxBytes: 1048576

    function fixture() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("fixtures/weather-j1.json"), false);
        xhr.send();
        return xhr.responseText;
    }

    function fixtureWith(change) {
        const data = JSON.parse(fixture());
        change(data);
        return JSON.stringify(data);
    }

    // ---- the location -------------------------------------------------------------------------

    function test_locationFile() {
        compare(Weather.parseLocationFile('{"name": "Malibu"}'), {name: "Malibu", latitude: null, longitude: null}, "a name alone");
        compare(Weather.parseLocationFile('{"name": " Lyon ", "latitude": 45.76, "longitude": 4.84}'), {name: "Lyon", latitude: 45.76, longitude: 4.84});
        compare(Weather.parseLocationFile('{"name": "X", "latitude": "45.5", "longitude": "4.5"}').latitude, 45.5, "coordinates as text");
        compare(Weather.parseLocationFile('{"name": "X", "latitude": 95, "longitude": 4}').latitude, null, "a latitude out of range");
        compare(Weather.parseLocationFile('{"name": "X", "latitude": 45}').latitude, null, "half a pair");
        const unset = {name: "", latitude: null, longitude: null};
        for (const text of ["", "   ", "{", "null", "[]", "42", '"Paris"', '{"name": 42}'])
            compare(Weather.parseLocationFile(text), unset, JSON.stringify(text));
        compare(Weather.parseLocationFile('{"name": "a\\nb\\u0007c"}').name, "a b c", "control characters");
        compare(Weather.parseLocationFile(JSON.stringify({name: "x".repeat(500)})).name.length, Weather.NAME_MAX, "a long name is cut");
    }

    function test_locationQueryAndUrl() {
        compare(Weather.locationQuery({name: "", latitude: null, longitude: null}), "", "unset: the IP address's place");
        compare(Weather.locationQuery({name: "Saint-Étienne", latitude: null, longitude: null}), "Saint-%C3%89tienne");
        compare(Weather.locationQuery({name: "a/b?c#d e", latitude: null, longitude: null}), "a%2Fb%3Fc%23d%20e", "no path, query or fragment");
        compare(Weather.locationQuery({name: "Lyon", latitude: 45.76, longitude: 4.84}), "45.76,4.84", "coordinates first");
        compare(Weather.reportUrl(Weather.BASE_URL, ""), "https://wttr.in/?format=j1");
        compare(Weather.reportUrl(Weather.BASE_URL, "Lyon"), "https://wttr.in/Lyon?format=j1");
        compare(Weather.reportUrl("http://127.0.0.1:8123", "Lyon"), "http://127.0.0.1:8123/Lyon?format=j1", "a dev session's test server");
        compare(Weather.reportUrl("https://example.com", "Lyon"), "", "no other host");
        compare(Weather.reportUrl("http://127.0.0.1:8123/x", "Lyon"), "", "a loopback origin only");
        compare(Weather.devBaseUrl("http://127.0.0.1:8123"), "http://127.0.0.1:8123");
        for (const bad of ["", "http://localhost:8123", "https://127.0.0.1:8123", "http://127.0.0.1", "http://10.0.0.1:80", "http://127.0.0.1:8123/"])
            compare(Weather.devBaseUrl(bad), "", bad);
    }

    function test_fetchArgs() {
        const args = Weather.fetchArgs("https://wttr.in/Lyon?format=j1", 10, maxBytes);
        compare(args[0], "curl");
        // Security review LOW 5: -q first (curl honours it only there), so no ~/.curlrc can turn off certificate checks, add a
        // proxy or write the answer elsewhere.
        compare(args[1], "-q", "no curlrc");
        compare(args.indexOf("-q"), 1, "once");
        // What a place is asked for is on no command line, which every other program of the session can read (docs/specs/widgets.md).
        compare(args.slice(-2), ["--config", "-"], "the address comes on the standard input");
        verify(!args.join(" ").includes("Lyon") && !args.join(" ").includes("wttr"), "and is nowhere else");
        compare(Weather.fetchInput("https://wttr.in/Lyon?format=j1"), "url = \"https://wttr.in/Lyon?format=j1\"\n");
        const odd = Weather.fetchInput(Weather.reportUrl(Weather.BASE_URL, Weather.locationQuery({name: "a\" \\\noutput = x", latitude: null, longitude: null})));
        verify(/^url = "[^"\\\n]+"\n$/.test(odd), "one line, whatever the name holds: " + odd);
        verify(args.indexOf("--fail-with-body") > 0 && args.indexOf("-sS") > 0, "fail on HTTP errors with their words, quiet");
        compare(args[args.indexOf("--proto") + 1], "=https", "https only");
        compare(args[args.indexOf("--proto-redir") + 1], "=https", "redirects too");
        compare(args[args.indexOf("--max-time") + 1], "10");
        compare(args[args.indexOf("--max-filesize") + 1], String(maxBytes));
        const loop = Weather.fetchArgs("http://127.0.0.1:8123/Lyon?format=j1", 10, maxBytes);
        compare(loop[1], "-q");
        compare(loop[loop.indexOf("--proto") + 1], "=http", "the loopback test server");
        for (const bad of ["", "http://wttr.in/Lyon", "https://wttr.in.example.com/x", "https://evil.example/https://wttr.in/", "file:///etc/passwd"])
            compare(Weather.fetchArgs(bad, 10, maxBytes), null, bad);
    }

    function test_locationArgs() {
        compare(Weather.locationArgs("Lyon", 100), ["omarchy-weather-location", "--set", "Lyon"]);
        compare(Weather.locationArgs("  New York ", 100), ["omarchy-weather-location", "--set", "New York"], "trimmed");
        compare(Weather.locationArgs("--clear", 100), ["omarchy-weather-location", "--set", "--clear"], "a name is the argument after --set, whatever it says");
        compare(Weather.locationArgs("", 100), ["omarchy-weather-location", "--clear"], "empty: back to the IP address's place");
        compare(Weather.locationArgs("   ", 100), ["omarchy-weather-location", "--clear"]);
        compare(Weather.locationArgs("x".repeat(101), 100), null, "too long");
    }

    // ---- the report ---------------------------------------------------------------------------

    function test_parseReport() {
        const r = Weather.parseReport(fixture(), maxBytes, 5);
        verify(r !== null);
        compare(r.area, "Paris");
        compare(r.observed, {date: "2026-11-04", minutes: 16 * 60 + 15});
        compare(r.current.tempC, 12);
        compare(r.current.tempF, 54);
        compare(r.current.code, 116);
        compare(r.current.night, false, "4:15 PM is before the 5:16 PM sunset");
        compare(r.current.windKmph, 15);
        compare(r.high, {c: 14, f: 57});
        compare(r.low, {c: 7, f: 44});
        // The slots after 4:15 PM: 6 PM and 9 PM today, then midnight, 3 AM, 6 AM tomorrow.
        compare(r.hours.map(h => h.date + " " + h.minutes), ["2026-11-04 1080", "2026-11-04 1260", "2026-11-05 0", "2026-11-05 180", "2026-11-05 360"]);
        compare(r.hours.map(h => h.code), [266, 113, 113, 143, 248]);
        compare(r.hours.map(h => h.night), [true, true, true, true, true], "all after sunset and before sunrise");
        compare(r.hours.map(h => h.tempC), [11, 9, 7, 5, 3]);
        compare(Weather.parseReport(fixture(), maxBytes, 9).hours[5].night, false, "9 AM tomorrow is day");
        compare(Weather.parseReport(fixture(), maxBytes, 100).hours.length, 18, "every slot left of the three days, the unknown code too");
    }

    // A4-30: wttr.in no longer says the local time of the observation: the hours after now, at the place, all the same.
    function test_theNextHoursWithoutTheObservationTime() {
        const text = fixtureWith(d => delete d.current_condition[0].localObsDateTime);
        // Paris (longitude 2.333, sun 7:58 to 17:16), 4 November 2026, 13:40 UTC: 14:40 there, whatever this computer's zone.
        const now = Date.UTC(2026, 10, 4, 13, 40);
        for (const own of [0, 60, -300, 840]) {
            const r = Weather.parseReport(text, maxBytes, 5, now, own);
            compare(r.observed.date, "2026-11-04");
            compare(r.observed.minutes, 14 * 60 + 40, "this computer's own offset " + own + " is not read");
            compare(r.hours[0].minutes, 15 * 60, "the first slot is the next one");
            compare(r.hours[0].date, "2026-11-04");
        }
        // No sun and no longitude: this computer's clock.
        const bare = fixtureWith(d => {
            delete d.current_condition[0].localObsDateTime;
            d.nearest_area = null;
        });
        compare(Weather.parseReport(bare, maxBytes, 5, now, 60).observed.minutes, 14 * 60 + 40);
        compare(Weather.parseReport(bare, maxBytes, 5, now, 0).observed.minutes, 13 * 60 + 40);
    }

    // The place's clock from its sun, over the year and the world, half-hour zones and summer time included.
    function test_placeClock_data() {
        return [
            {tag: "Douala, December", lon: "9.70", rise: "06:23 AM", set: "06:12 PM", utc: [2026, 11, 25, 7, 13], want: "2026-12-25 08:13"},
            {tag: "Paris, July", lon: "2.35", rise: "05:58 AM", set: "09:52 PM", utc: [2026, 6, 10, 22, 30], want: "2026-07-11 00:30"},
            {tag: "New York, February", lon: "-74.0", rise: "06:56 AM", set: "05:25 PM", utc: [2026, 1, 10, 3, 0], want: "2026-02-09 22:00"},
            {tag: "Mumbai, May", lon: "72.88", rise: "06:04 AM", set: "07:05 PM", utc: [2026, 4, 15, 12, 0], want: "2026-05-15 17:30"},
            {tag: "Auckland, January", lon: "174.76", rise: "06:10 AM", set: "08:43 PM", utc: [2026, 0, 5, 12, 0], want: "2026-01-06 01:00"}
        ];
    }
    function test_placeClock(data) {
        const at = Weather.placeClock({astronomy: [{sunrise: data.rise, sunset: data.set}]}, data.lon, Date.UTC(...data.utc), 0);
        const two = n => (n < 10 ? "0" : "") + n;
        compare(at.date + " " + two(Math.floor(at.minutes / 60)) + ":" + two(at.minutes % 60), data.want);
    }

    // A11-55: tomorrow and the day after, for the large size.
    function test_nextDays() {
        const r = Weather.parseReport(fixture(), maxBytes, 5);
        compare(r.days.length, 2);
        compare(r.days.map(d => d.date).join(), "2026-11-05,2026-11-06");
        verify(r.days.every(d => d.high.c >= d.low.c && d.code > 0));
        compare(Weather.parseReport(fixtureWith(d => d.weather.length = 1), maxBytes, 5).days.length, 0);
    }

    // S1-24: a name the service does not know is not a service that is down.
    function test_unknownPlace() {
        verify(Weather.unknownPlace('{"data":{"error":[{"msg":"location not found: location not found"}]}}'));
        verify(Weather.unknownPlace("Unknown location; please try ~48.85,2.35"));
        verify(!Weather.unknownPlace("<html>502 Bad Gateway</html>"));
        verify(!Weather.unknownPlace(""));
        verify(!Weather.unknownPlace(undefined));
        verify(!Weather.unknownPlace(fixture()), "a whole report is an answer");
    }

    function test_parseReportNight() {
        const text = fixtureWith(d => d.current_condition[0].localObsDateTime = "2026-11-04 10:40 PM");
        const r = Weather.parseReport(text, maxBytes, 3);
        verify(r.current.night, "after sunset");
        compare(r.hours[0].date + " " + r.hours[0].minutes, "2026-11-05 0", "the next slot is tomorrow's");
        compare(Weather.condition(r.current.code, r.current.night).symbol, "cloud-moon");
    }

    function test_parseReportRefusals() {
        compare(Weather.parseReport("", maxBytes, 5), null, "empty");
        compare(Weather.parseReport("<html>wttr.in is down</html>", maxBytes, 5), null, "not JSON");
        compare(Weather.parseReport(fixture(), 100, 5), null, "larger than the cap");
        compare(Weather.parseReport("[]", maxBytes, 5), null, "not an object");
        compare(Weather.parseReport('{"current_condition": []}', maxBytes, 5), null, "no current condition");
        compare(Weather.parseReport(fixtureWith(d => d.current_condition[0].temp_C = "n/a"), maxBytes, 5), null, "no temperature");
        compare(Weather.parseReport(fixtureWith(d => delete d.current_condition[0].weatherCode), maxBytes, 5), null, "no code");
    }

    function test_parseReportDegrades() {
        const noWeather = Weather.parseReport(fixtureWith(d => d.weather = "x"), maxBytes, 5);
        compare(noWeather.high, null, "no forecast: no high and low");
        compare(noWeather.hours, []);
        compare(noWeather.current.tempC, 12, "the current values still");
        const polar = Weather.parseReport(fixtureWith(d => d.weather[0].astronomy[0].sunset = "No sunset"), maxBytes, 5);
        compare(polar.current.night, false, "no sunset known: the hour decides, 4:15 PM is day");
        compare(polar.hours[1].night, true, "and 9 PM is night");
        const noAstronomy = Weather.parseReport(fixtureWith(d => {
            d.current_condition[0].localObsDateTime = "2026-11-04 09:40 PM";
            delete d.weather[0].astronomy;
        }), maxBytes, 1);
        compare(noAstronomy.current.night, true, "no astronomy: night by the hour");
        const noTime = Weather.parseReport(fixtureWith(d => d.current_condition[0].localObsDateTime = "later"), maxBytes, 2);
        compare(noTime.observed, null);
        compare(noTime.hours.map(h => h.minutes), [0, 180], "no observation time: the first day's slots from midnight");
        const noArea = Weather.parseReport(fixtureWith(d => d.nearest_area = null), maxBytes, 5);
        compare(noArea.area, "");
        const badSlot = Weather.parseReport(fixtureWith(d => d.weather[0].hourly[6].tempC = ""), maxBytes, 1);
        compare(badSlot.hours[0].minutes, 1260, "a slot without a temperature is skipped");
        const shuffled = Weather.parseReport(fixtureWith(d => d.weather[0].hourly.reverse()), maxBytes, 2);
        compare(shuffled.hours.map(h => h.minutes), [1080, 1260], "slots in time order");
        const area = Weather.parseReport(fixtureWith(d => d.nearest_area[0].areaName[0].value = "Pa\u0000ris\n"), maxBytes, 1);
        compare(area.area, "Pa ris", "an answer's name is cleaned");
    }

    // ---- conditions, units, text ----------------------------------------------------------------

    function test_conditions() {
        const expected = {
            113: ["clear", "sun", "moon"], 116: ["partlyCloudy", "cloud-sun", "cloud-moon"], 119: ["cloudy", "cloud", "cloud"],
            122: ["cloudy", "cloud", "cloud"], 143: ["fog", "cloud-fog", "cloud-fog"], 248: ["fog", "cloud-fog", "cloud-fog"],
            260: ["fog", "cloud-fog", "cloud-fog"], 176: ["rain", "cloud-rain", "cloud-rain"], 263: ["drizzle", "cloud-drizzle", "cloud-drizzle"],
            266: ["drizzle", "cloud-drizzle", "cloud-drizzle"], 293: ["rain", "cloud-rain", "cloud-rain"], 308: ["heavyRain", "cloud-rain", "cloud-rain"],
            185: ["freezingDrizzle", "cloud-sleet", "cloud-sleet"], 314: ["freezingRain", "cloud-sleet", "cloud-sleet"],
            320: ["sleet", "cloud-sleet", "cloud-sleet"], 326: ["snow", "cloud-snow", "cloud-snow"], 338: ["heavySnow", "cloud-snow", "cloud-snow"],
            227: ["blowingSnow", "cloud-snow", "cloud-snow"], 230: ["blizzard", "cloud-snow", "cloud-snow"],
            200: ["thunderstorms", "cloud-bolt", "cloud-bolt"], 395: ["thunderstorms", "cloud-bolt", "cloud-bolt"]
        };
        for (const code in expected) {
            const e = expected[code];
            compare(Weather.condition(code, false), {key: e[0], symbol: e[1]}, code + " by day");
            compare(Weather.condition(Number(code), true), {key: e[0], symbol: e[2]}, code + " by night");
        }
        compare(Weather.condition(999, false), {key: "unknown", symbol: "cloud"});
        compare(Weather.condition("n/a", true), {key: "unknown", symbol: "cloud"});
        // Every code WWO documents has a condition (wttr.in's constants), none twice.
        const all = [113, 116, 119, 122, 143, 176, 179, 182, 185, 200, 227, 230, 248, 260, 263, 266, 281, 284, 293, 296, 299, 302, 305, 308, 311,
                     314, 317, 320, 323, 326, 329, 332, 335, 338, 350, 353, 356, 359, 362, 365, 368, 371, 374, 377, 386, 389, 392, 395];
        const seen = {};
        for (const c of Weather.CONDITIONS) {
            for (const k of c.codes) {
                verify(!(k in seen), "code " + k + " once");
                seen[k] = true;
            }
        }
        for (const k of all)
            verify(Weather.condition(k, false).key !== "unknown", "code " + k);
    }

    function test_symbolsExist() {
        const symbols = {};
        for (const c of Weather.CONDITIONS) {
            symbols[c.day] = true;
            symbols[c.night] = true;
        }
        symbols["location-fill"] = true;
        for (const s in symbols) {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl("../../branding/icons/symbolic/" + s + ".svg"), false);
            xhr.send();
            verify(xhr.responseText.indexOf("<svg") === 0, s + ".svg in the symbolic set");
        }
    }

    function test_units() {
        // "auto": the system's measurement locale decides, not the language (a US English session measuring in Canadian units).
        verify(!Weather.fahrenheitFor("auto", "en_CA.UTF-8"), "auto with a metric LC_MEASUREMENT is °C");
        verify(Weather.fahrenheitFor("auto", "en_US.UTF-8"), "auto with a US LC_MEASUREMENT is °F");
        verify(!Weather.fahrenheitFor("auto", ""), "nothing set is °C");
        verify(Weather.fahrenheitFor("en_US", "en_CA"), "formats chosen in Settings keep their rule");
        verify(!Weather.fahrenheitFor("en_CA", "en_US"));
        compare(Weather.measurementLocale(undefined, "en_CA.UTF-8", "en_US.UTF-8"), "en_CA.UTF-8", "LC_MEASUREMENT before LANG");
        compare(Weather.measurementLocale("C.UTF-8", "en_US", "en_US"), "C.UTF-8", "LC_ALL first");
        compare(Weather.measurementLocale("", null, "en_US.UTF-8"), "en_US.UTF-8", "LANG last");
        compare(Weather.measurementLocale(undefined, undefined, undefined), "");
        verify(Weather.useFahrenheit("en_US"));
        verify(Weather.useFahrenheit("en_US.UTF-8"));
        verify(Weather.useFahrenheit("en-US"));
        verify(Weather.useFahrenheit("en_LR"));
        verify(Weather.useFahrenheit("my_MM"));
        for (const name of ["fr_FR", "fr_CA", "en_GB", "en_CA", "en", "de_DE", "C", "", "en_USX", "mya_XX"])
            verify(!Weather.useFahrenheit(name), name);
        verify(!Weather.fahrenheitFor("auto", "en_CA.UTF-8"), "auto with a metric LC_MEASUREMENT is °C");
        verify(Weather.fahrenheitFor("auto", "en_US.UTF-8"), "auto with a US LC_MEASUREMENT is °F");
        verify(!Weather.fahrenheitFor("auto", ""), "nothing set is °C");
        verify(Weather.fahrenheitFor("en_US", "en_CA"), "formats chosen in Settings keep their rule");
        verify(!Weather.fahrenheitFor("en_CA", "en_US"));
        compare(Weather.measurementLocale(undefined, "en_CA.UTF-8", "en_US.UTF-8"), "en_CA.UTF-8", "LC_MEASUREMENT before LANG");
        compare(Weather.measurementLocale("C.UTF-8", "en_US", "en_US"), "C.UTF-8", "LC_ALL first");
        compare(Weather.measurementLocale("", null, "en_US.UTF-8"), "en_US.UTF-8", "LANG last");
        compare(Weather.measurementLocale(undefined, undefined, undefined), "");
        const r = Weather.parseReport(fixture(), maxBytes, 1);
        compare(Weather.pick({c: r.current.tempC, f: r.current.tempF}, true), 54);
        compare(Weather.pick(r.high, false), 14);
        compare(Weather.pick(r.hours[0], true), 52);
        compare(Weather.pick(null, true), null);
        compare(Weather.tempText(12), "12°");
        compare(Weather.tempText(-2.6), "-3°");
        compare(Weather.tempText(-0.4), "0°", "no minus zero");
        compare(Weather.tempText(null), "--");
        compare(Weather.tempText(NaN), "--");
    }

    // Night by the hour, when the place's sunrise and sunset are not known (the polar day and night, an answer without them).
    // The widget has no sky of its own any more (UI audit 2026-12-09, 5.3: a Mist tile like every widget).
    function test_nightByHour() {
        verify(Weather.nightByHour(0));
        verify(Weather.nightByHour(5 * 60 + 59));
        verify(!Weather.nightByHour(6 * 60));
        verify(!Weather.nightByHour(17 * 60 + 59));
        verify(Weather.nightByHour(18 * 60));
        verify(!Weather.nightByHour(null), "unknown time: day");
    }

    function test_place() {
        const r = Weather.parseReport(fixture(), maxBytes, 1);
        compare(Weather.placeName({name: "Lyon", latitude: null, longitude: null}, r), "Lyon", "the saved name");
        compare(Weather.placeName({name: "", latitude: null, longitude: null}, r), "Paris", "the answer's area");
        compare(Weather.placeName({name: "", latitude: null, longitude: null}, null), "");
    }

    // ---- the schedule ---------------------------------------------------------------------------

    function test_schedule() {
        const refresh = 1800000;
        const retry = 120000;
        let s = Weather.emptyState();
        compare(Weather.nextDelay(s, 1000, refresh, retry), 0, "the first fetch at once");
        compare(Weather.status(s, null), "loading");
        s = Weather.afterFetch(s, 1000, true);
        compare(Weather.nextDelay(s, 1000, refresh, retry), refresh, "then every 30 minutes");
        compare(Weather.nextDelay(s, 1000 + refresh - 5, refresh, retry), 5);
        compare(Weather.nextDelay(s, 1000 + 3 * refresh, refresh, retry), 0, "overdue (a suspended machine): at once");
        compare(Weather.status(s, {}), "ok");
        s = Weather.afterFetch(s, 5000, false);
        compare(s.lastOkAt, 1000, "the last good time stays");
        compare(Weather.status(s, {}), "unavailable", "a failure: unavailable, the last values greyed");
        compare(Weather.nextDelay(s, 5000, refresh, retry), retry, "first retry");
        s = Weather.afterFetch(s, 6000, false);
        compare(Weather.nextDelay(s, 6000, refresh, retry), 2 * retry, "doubled");
        for (let i = 0; i < 30; i++)
            s = Weather.afterFetch(s, 7000, false);
        compare(Weather.nextDelay(s, 7000, refresh, retry), refresh, "never longer than the refresh");
        s = Weather.afterFetch(s, 8000, true);
        compare(s.failures, 0);
        compare(Weather.status(s, {}), "ok", "a success clears it");
    }

    // ---- the registry ---------------------------------------------------------------------------

    function test_registry() {
        const m = Registry.find("weather");
        verify(m !== null, "registered");
        compare(m.sizes, ["small", "medium", "large"]);
        compare(m.permissions, ["weather"]);
        compare(Registry.validateManifest(m), "");
        compare(Registry.validateManifest(Object.assign({}, m, {permissions: ["network"]})), "unknown permission network", "network is still no permission");
    }
}
