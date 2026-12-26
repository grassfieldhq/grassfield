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
        when("the app's entry", () => Apps.lookup("org.test.Paper") !== null, () => {
            check("a named window", run("put Paper on the left") === "Move Paper: Left");
            check("the one used last", String(fakeWindows.calls) === "tile a2 left");
            check("minimize it", run("minimize paper") === "Minimize Paper");
            check("then the other one", run("paper top right") === "Move Paper: Top Right");
            check("by address", Steps.apply({action: "arrange", value: "left-right", window: "a1"}));
            check("each reached the compositor", String(fakeWindows.calls) === "tile a2 left,minimize a2,tile a1 top-right,arrange a1 left-right");
            check("an app without a window is no row", !has("other left", "Move Other: Left"));
            check("a closed window is dropped", !Steps.apply({action: "place", value: "left", window: "c1"}));
            check("an app without a window is refused", !Steps.apply({action: "place", value: "left", app: "org.test.Other"}));
            check("an app that is not there", !Steps.apply({action: "open", value: "org.test.Nowhere"}));
            check("open", Steps.apply({action: "open", value: "org.test.Paper"}));
            check("nothing while locked", locked());
            finish();
        });
    }

    function locked(): bool {
        SessionState.locked = true;
        const refused = ["volume 10", "paper left"].every(q => {
            search.setQuery(q);
            search.activateSelected(false);
            return true;
        }) && !Steps.apply({action: "volume", value: 10}) && !Steps.apply({action: "open", value: "org.test.Paper"}) && fakeSink.audio.volume === 0;
        SessionState.locked = false;
        return refused;
    }
}
