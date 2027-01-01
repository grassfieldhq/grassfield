import qs.lib
import qs.widgets
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import "../widgets/Weather.js" as Weather

// The weather of an answer (ADR-0127 D-3; docs/specs/jose.md section 11): asked once, when the person asks for it, of the service of the Weather widget (wttr.in), over the internet, which
// the panel says. "" is the place of the widget: its sampler answers, and keeps what it knows for half an hour. Nothing is asked again by itself.
Scope {
    id: root

    // The answer: {place, report (Weather.parseReport)}, or why there is none: "offline", "place" (not known there), "silent".
    signal came(string place, var report, string why)

    property string place: ""
    property bool asking: false
    readonly property bool here: root.asking && root.place === ""
    readonly property bool held: root.here
    onHeldChanged: WeatherSampler.users += root.held ? 1 : -1

    function ask(place: string): void {
        root.drop();
        root.place = Weather.cleanName(place);
        root.asking = true;
        if (root.place === "") {
            Qt.callLater(root.look);
            return;
        }
        if (!Mode.dev && !Connectivity.fullyConnected) {
            Qt.callLater(root.end, null, "offline");
            return;
        }
        const url = WeatherSampler.baseUrl === "" ? "" : Weather.reportUrl(WeatherSampler.baseUrl, Weather.locationQuery({name: root.place, latitude: null, longitude: null}));
        const args = url === "" ? null : Weather.fetchArgs(url, Tokens.widgetWeatherFetchSeconds, Tokens.widgetWeatherMaxBytes);
        if (args === null) {
            Qt.callLater(root.end, null, "silent");
            return;
        }
        fetcher.command = args;
        fetcher.running = true;
    }

    function drop(): void {
        root.asking = false;
        fetcher.running = false;
    }

    function end(report: var, why: string): void {
        if (!root.asking)
            return;
        const place = root.place === "" ? WeatherSampler.place : report !== null && report.area !== "" ? report.area : root.place;
        root.asking = false;
        root.came(place, report, why);
    }

    // The sampler has an answer, or says that there is none.
    function look(): void {
        if (!root.here)
            return;
        if (WeatherSampler.status === "ok")
            root.end(WeatherSampler.report, "");
        else if (WeatherSampler.status === "unavailable" && WeatherSampler.sched.lastTryAt > 0)
            root.end(null, WeatherSampler.offline ? "offline" : WeatherSampler.placeUnknown ? "place" : "silent");
    }
    Connections {
        target: WeatherSampler
        enabled: root.here

        function onStatusChanged(): void {
            Qt.callLater(root.look);
        }
        function onSchedChanged(): void {
            Qt.callLater(root.look);
        }
    }

    Process {
        id: fetcher
        stdout: StdioCollector {
            id: said
        }
        // qmllint disable signal-handler-parameters
        onExited: code => {
            // qmllint enable signal-handler-parameters
            Qt.callLater(() => {
                const report = code === 0 ? WeatherSampler.parse(said.text) : null;
                root.end(report, report !== null ? "" : Weather.unknownPlace(said.text) ? "place" : "silent");
            });
        }
    }
}
