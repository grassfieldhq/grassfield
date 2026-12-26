pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.notifications
import qs.search
import qs.services

// The states Search sets (ADR-0094 D-10), on the REAL Search and services, in a session that is not a dev one but whose files, mixer
// and Night Light are the test's own (tests/shell/search_steps.sh). Prints "search-steps: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var until: null
    property string waited: ""
    property int ticks: 0

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    function when(name: string, cond: var, then: var): void {
        waited = name;
        until = {cond: cond, then: then};
        ticks = 0;
    }

    function finish(): void {
        console.log(failures.length === 0 ? "search-steps: PASS" : "search-steps: FAIL " + failures.join("; "));
        Qt.exit(failures.length === 0 ? 0 : 1);
    }

    Timer {
        interval: 20
        repeat: true
        running: true
        onTriggered: {
            const u = root.until;
            if (u === null)
                return;
            if (u.cond()) {
                root.until = null;
                u.then();
            } else if (++root.ticks > 400) {
                root.check("waited in vain for " + root.waited, false);
                root.until = null;
                root.finish();
            }
        }
    }

    component Mixer: QtObject {
        property real volume: 0.5
        property bool muted: false
    }

    // The output.
    QtObject {
        id: fakeSink
        property Mixer audio: Mixer {}
        property var properties: ({})
        property string name: "fake"
        property string description: "Fake"
        property string nickname: ""
        property int id: 1
        property bool ready: true
    }

    // The compositor: two windows of Paper (the second one used last) and one of an app without an entry.
    QtObject {
        id: fakeWindows

        property bool canTile: true
        property bool canArrange: true
        property var toplevels: ({values: [{appId: "org.test.Paper", address: "a1"}, {appId: "org.test.Paper", address: "a2"}, {appId: "unknown", address: "b1"}]})
        property var gone: []
        property var calls: []

        function toplevelByAddress(address: string): var {
            return toplevels.values.find(t => t.address === address) ?? null;
        }
        function addressOf(top: var): string {
            return top.address;
        }
        function isMinimized(top: var): bool {
            return gone.indexOf(top.address) >= 0;
        }
        function mostRecent(list: var): var {
            return list.length > 0 ? list[list.length - 1] : null;
        }
        function tile(top: var, place: string): bool {
            calls.push("tile " + top.address + " " + place);
            return true;
        }
        function arrange(top: var, layout: string): bool {
            calls.push("arrange " + top.address + " " + layout);
            return true;
        }
        function minimize(top: var): bool {
            calls.push("minimize " + top.address);
            gone.push(top.address);
            return true;
        }
        function unminimize(top: var): void {
            calls.push("unminimize " + top.address);
            gone = gone.filter(a => a !== top.address);
        }
        function placeInZone(top: var, layout: string, zone: int): bool {
            calls.push("zone " + top.address + " " + layout + " " + zone);
            return true;
        }
    }

    // The plugin's reply about the windows' places, one event-loop turn later as the real one.
    QtObject {
        id: fakeTiling

        property var places: ({})
        property int reads: 0
        signal placesRead

        function refresh(): void {
            reads++;
            Qt.callLater(() => placesRead());
        }
    }

    property var ends: []

    Connections {
        target: Steps

        function onEnded(results: var): void {
            root.ends.push(results.map(r => r.step.action + (r.done ? "" : " no")).join(" "));
        }
    }

    // The calls the compositor got since the last look.
    function got(): string {
        const c = fakeWindows.calls.join(",");
        fakeWindows.calls = [];
        return c;
    }

    Search {
        id: search
        showApps: false
        showDocuments: false
        showRecents: false
        showSettings: false
    }

    // Runs the first row of `query`, as Return does; its title.
    function run(query: string): string {
        if (!search.open)
            search.show("");
        search.setQuery(query);
        const title = search.items.length > 0 ? search.items[0].title : "";
        search.activateSelected(false);
        return title;
    }

    function has(query: string, title: string): bool {
        if (!search.open)
            search.show("");
        search.setQuery(query);
        return search.items.some(i => i.title === title);
    }

    Component.onCompleted: {
        // Not the Ollama of the computer that runs the test: its rows would join the results.
        search.localModel.enabled = false;
        check("not a dev session", !Audio.devSession);
        check("no volume row without a mixer", !has("volume 40", "Set Volume to 40%"));
        Audio.sinkOverride = fakeSink;
        when("the settings and Night Light", () => Settings.loaded && NightShift.available, volumes);
    }

    function volumes(): void {
        check("a level", run("volume 40") === "Set Volume to 40%" && Math.round(fakeSink.audio.volume * 100) === 40 && !search.open);
        check("silence", run("volume 0%") === "Set Volume to 0%" && fakeSink.audio.volume === 0);
        check("too loud is no row", !has("volume 140", "Set Volume to 140%") && !has("volume 140", "Set Volume to 100%"));
        check("mute", run("mute") === "Mute" && fakeSink.audio.muted);
        check("then unmute", run("mute") === "Unmute" && !fakeSink.audio.muted);
        // A new session starts dark.
        check("what is there is not offered", Settings.appearance === "dark" && !has("dark appearance", "Dark Appearance"));
        check("light", run("light mode") === "Light Appearance");
        when("the light appearance", () => Settings.appearance === "light" && !Settings.dark, () => {
            check("automatic", run("automatic appearance") === "Automatic Appearance");
            when("the automatic appearance", () => Settings.appearance === "auto", () => {
                check("dark", run("dark appearance") === "Dark Appearance");
                when("the dark appearance", () => Settings.appearance === "dark" && Settings.dark, calm);
            });
        });
    }

    function calm(): void {
        check("Calm", run("calm") === "Turn Calm On");
        when("Calm", () => Notifications.calm, () => {
            check("without an end", Notifications.calmUntil === 0);
            check("Calm off", run("calm") === "Turn Calm Off");
            when("Calm off", () => !Notifications.calm, () => {
                check("for an hour", run("calm for 1 hour") === "Calm for 1 Hour");
                when("Calm for an hour", () => Notifications.calm && Notifications.calmUntil > Date.now(), () => {
                    check("off again", run("calm") === "Turn Calm Off");
                    when("no deadline left", () => !Notifications.calm && Notifications.calmUntil === 0, night);
                });
            });
        });
    }

    function night(): void {
        check("Night Light", run("night light") === "Turn Night Light On");
        when("Night Light", () => NightShift.on, () => {
            check("Night Light off", run("night light") === "Turn Night Light Off");
            when("Night Light off", () => !NightShift.on, windows);
        });
    }

    function windows(): void {
        Steps.windows = fakeWindows;
        Steps.tiling = fakeTiling;
        when("the app's entry", () => Apps.lookup("org.test.Paper") !== null, () => {
            check("a named window", run("put Paper on the left") === "Move Paper: Left");
            when("the place", () => fakeWindows.calls.length > 0, named);
        });
    }

    function named(): void {
        check("the one used last, its place read first", got() === "tile a2 left" && fakeTiling.reads === 1);
        fakeTiling.places = {a2: {place: "left", layout: "", zone: -1, group: 0}};
        check("undo", run("undo") === "Undo");
        when("the place put back", () => fakeWindows.calls.length > 0, () => {
            check("it is free again", got() === "tile a2 previous");
            check("once only", !has("undo", "Undo"));
            fakeTiling.places = {};
            check("minimize it", run("minimize paper") === "Minimize Paper" && got() === "minimize a2");
            check("undo a minimize", run("undo") === "Undo" && got() === "unminimize a2");
            fakeWindows.gone = ["a2"];
            check("then the other one", run("paper top right") === "Move Paper: Top Right");
            when("the other one's place", () => fakeWindows.calls.length > 0, refusals);
        });
    }

    function refusals(): void {
        check("the other window", got() === "tile a1 top-right");
        check("a second list ends one that waits, and wins", Steps.run([{action: "arrange", value: "left-right", window: "a1"}]) && Steps.run([{action: "mute", value: "on"}]) && got() === "" && fakeSink.audio.muted);
        check("an unknown step refuses the whole list", !Steps.run([{action: "mute", value: "off"}, {action: "shutdown", value: "on"}]) && fakeSink.audio.muted);
        check("an empty list", !Steps.run([]) && !Steps.run(null));
        Steps.undo();
        root.ends = [];
        list();
    }

    // A whole list, then its undo after the person changed one of its states.
    function list(): void {
        fakeSink.audio.volume = 0.8;
        fakeTiling.places = {a1: {place: "", layout: "thirds", zone: 2, group: 3}};
        const steps = [{action: "appearance", value: "light"}, {action: "volume", value: 40}, {action: "mute", value: "on"}, {action: "calm", value: "hour"}, {action: "volume", value: 20},
            {action: "place", value: "left", app: "org.test.Paper"}, {action: "place", value: "left", app: "org.test.Nowhere"}, {action: "settings", value: "sound"}];
        fakeWindows.gone = ["a2"];
        check("the list starts", Steps.run(steps));
        when("the list", () => root.ends.length > 0 && Settings.appearance === "light" && Notifications.calm, () => {
            check("each step told, the one without its window as not done", String(root.ends) === "appearance volume mute calm volume place place no settings");
            check("every state is there", Math.round(fakeSink.audio.volume * 100) === 20 && fakeSink.audio.muted && got() === "tile a1 left");
            const row = has("undo all", "Undo All") ? search.items.find(i => i.title === "Undo All") : null;
            check("undo says what", row !== null && row.subtitle === "Light Appearance, Set Volume to 40%, Mute, Calm for 1 Hour, Set Volume to 20%, Move Paper: Left");
            fakeTiling.places = {a1: {place: "left", layout: "", zone: -1, group: 0}};
            // The person chooses another appearance since.
            Settings.setAppearance("auto");
            when("the person's choice", () => Settings.appearance === "auto", undone);
        });
    }

    function undone(): void {
        check("undo all", run("undo all") === "Undo All");
        when("everything back", () => !Notifications.calm && fakeWindows.calls.length > 0, () => {
            check("the volume of before", Math.round(fakeSink.audio.volume * 100) === 80);
            check("the sound of before", !fakeSink.audio.muted);
            check("the window in its zone", got() === "zone a1 thirds 2");
            check("no deadline is left", Notifications.calmUntil === 0);
            calmEnd();
        });
    }

    // Calm with an end, turned off by a command, gets its end back.
    function calmEnd(): void {
        const until = Date.now() + 3600000;
        Notifications.setCalmUntil(until);
        when("Calm with an end", () => Notifications.calm, () => {
            check("off", Steps.run([{action: "calm", value: "off"}]));
            when("Calm off again", () => !Notifications.calm, () => {
                check("its end is forgotten", Notifications.calmUntil === 0 && Steps.undo());
                when("Calm back", () => Notifications.calm, () => {
                    check("until the same time", Notifications.calmUntil === until);
                    check("what the person chose stayed", Settings.appearance === "auto");
                    openThenPlace();
                });
            });
        });
    }

    // An app that opens in the list: its window is awaited, then placed.
    function openThenPlace(): void {
        root.ends = [];
        const all = fakeWindows.toplevels.values;
        check("open, then place", Steps.run([{action: "open", value: "org.test.Other"}, {action: "place", value: "right", app: "org.test.Other"}]) && root.ends.length === 0);
        late.start();
        when("the window that opened", () => root.ends.length > 0, () => {
            check("placed once it is there", String(root.ends) === "open place" && got() === "tile o1 right");
            check("an app that opened is not undone", Steps.undoable.length === 1 && Steps.undoable[0].step.action === "place");
            fakeWindows.toplevels = {values: all};
            last();
        });
    }

    Timer {
        id: late
        interval: 300
        onTriggered: fakeWindows.toplevels = {values: fakeWindows.toplevels.values.concat([{appId: "org.test.Other", address: "o1"}])}
    }

    function last(): void {
        check("an app without a window is no row", !has("other left", "Move Other: Left"));
        check("a closed window is dropped", !Steps.apply({action: "place", value: "left", window: "c1"}));
        check("an app without a window is refused", !Steps.apply({action: "place", value: "left", app: "org.test.Other"}));
        check("an app that is not there", !Steps.apply({action: "open", value: "org.test.Nowhere"}));
        check("open", Steps.apply({action: "open", value: "org.test.Paper"}));
        fakeSink.audio.volume = 0;
        check("nothing while locked", locked());
        finish();
    }

    function locked(): bool {
        SessionState.locked = true;
        const refused = ["volume 10", "paper left"].every(q => {
            search.setQuery(q);
            search.activateSelected(false);
            return true;
        }) && !Steps.run([{action: "volume", value: 10}]) && !Steps.undo() && !Steps.apply({action: "volume", value: 10}) && !Steps.apply({action: "open", value: "org.test.Paper"}) && fakeSink.audio.volume === 0;
        SessionState.locked = false;
        return refused;
    }
}
