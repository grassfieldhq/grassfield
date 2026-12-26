pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.search
import qs.services

// The commands a person keeps (ADR-0094 D-13), on the REAL Search, store and services over the test's own files (tests/shell/search_keep.sh).
// Prints "search-keep: PASS" or the failures. KEEP_PART: "make" starts without a file, "read" with one written by hand.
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
        console.log(failures.length === 0 ? "search-keep: PASS" : "search-keep: FAIL " + failures.join("; "));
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
            // Counted first: a condition that throws ends the test too. Longer than a list waits for a window that never opens.
            if (++root.ticks * interval > Tokens.searchStepWindowWaitMs * 2) {
                root.check("waited in vain for " + root.waited, false);
                root.until = null;
                root.finish();
            } else if (u.cond()) {
                root.until = null;
                u.then();
            }
        }
    }

    // The compositor: no window at first.
    QtObject {
        id: fakeWindows

        property bool canTile: true
        property bool canArrange: true
        property var toplevels: ({values: []})
        property var calls: []

        function toplevelByAddress(address: string): var {
            return toplevels.values.find(t => t.address === address) ?? null;
        }
        function addressOf(top: var): string {
            return top.address;
        }
        function isMinimized(top: var): bool {
            return false;
        }
        function mostRecent(list: var): var {
            return list.length > 0 ? list[list.length - 1] : null;
        }
        function tile(top: var, place: string): bool {
            calls.push("tile " + top.address + " " + place);
            return true;
        }
    }

    // The plugin's reply about the windows' places, one event-loop turn later as the real one.
    QtObject {
        id: fakeTiling

        property var places: ({})
        signal placesRead

        function refresh(): void {
            Qt.callLater(() => placesRead());
        }
    }

    Search {
        id: search
    }

    property int resets: 0

    Connections {
        target: search

        function onQueryReset(): void {
            root.resets++;
        }
    }

    function row(title: string): var {
        return search.items.find(i => i.title === title);
    }

    function press(title: string): bool {
        const it = row(title);
        if (it === undefined)
            return false;
        search.activate(it, false);
        return true;
    }

    function act(title: string, action: string): void {
        search.selected = search.items.findIndex(i => i.title === title);
        root.check("the actions of " + title, search.openActions());
        search.runAction("x:" + action);
    }

    readonly property var file: search.commandStore.data.kept

    function make(): void {
        search.show("keep");
        check("nothing to keep before a list ran", row("Keep as a Command…") === undefined);
        search.hide();
        check("a list runs", Steps.run([{action: "appearance", value: "dark"}, {action: "open", value: "org.test.Paper"}, {action: "settings", value: "sound"}]));
        when("the list to end", () => Settings.dark && Steps.goOn === null, () => {
            search.show("keep");
            const offer = row("Keep as a Command…");
            check("the last list can be kept", offer !== undefined && offer.subtitle === "Dark Appearance, Open Paper, Open Settings: Sound");
            check("the row runs", press("Keep as a Command…"));
            check("Search stays open and asks for a name", search.open && search.naming && root.resets === 1);
            check("with what the list does as a name to start from", search.query === "Dark Appearance, Open Paper, Open Settings: Sound");
            check("one row: what Return does", search.items.length === 1 && search.items[0].kind === "keep" && search.items[0].title.startsWith("Keep “"));
            search.setQuery("   ");
            check("no name, no command", search.items[0].title === "Type a name for this command");
            search.activateSelected(false);
            check("nothing kept without a name", search.naming && root.file.length === 0);
            // Words that find something while Search searches find nothing while a name is typed.
            search.setQuery("Work mode");
            check("still one row", search.items.length === 1 && search.items[0].title === "Keep “Work mode”");
            search.activateSelected(false);
            check("kept", !search.naming && root.file.length === 1 && root.file[0].name === "Work mode" && /^kept\.[0-9a-f]{32}$/.test(root.file[0].id));
            check("its list, checked", JSON.stringify(root.file[0].steps) === JSON.stringify([{action: "appearance", value: "dark"}, {action: "open", value: "org.test.Paper"}, {action: "settings", value: "sound"}]));
            check("Search shows it", search.query === "Work mode" && search.items[0].title === "Work mode" && search.items[0].subtitle === "Dark Appearance, Open Paper, Open Settings: Sound");
            Settings.setAppearance("light");
            when("the light appearance", () => !Settings.dark, () => runKept());
        });
    }

    function runKept(): void {
        check("the command runs", press("Work mode"));
        check("Search closed", !search.open);
        when("the list again", () => Settings.dark && Steps.goOn === null, () => {
            // A window in front, and one of an app, go into the file without an address.
            fakeWindows.toplevels = {values: [{appId: "org.test.Paper", address: "a1"}]};
            check("a list of windows runs", Steps.run([{action: "place", value: "left", app: "org.test.Paper"}, {action: "place", value: "right", window: "a1"}]));
            when("the windows", () => Steps.goOn === null && fakeWindows.calls.length === 2, () => rename());
        });
    }

    function rename(): void {
        search.show("keep");
        press("Keep as a Command…");
        search.setQuery("work MODE");
        check("the same name replaces that command", search.items[0].title === "Replace “work MODE”");
        search.setQuery("Side by side");
        search.activateSelected(false);
        check("no address in the file", root.file.length === 2 && JSON.stringify(root.file[1].steps) === JSON.stringify([{action: "place", value: "left", app: "org.test.Paper"}, {action: "place", value: "right", front: true}]));
        // No window is in front of this Search: the command says so and runs nothing.
        const calls = fakeWindows.calls.length;
        press("Side by side");
        check("what is missing is said", search.open && search.clipNotice.startsWith("Can’t run: no such window is open") && fakeWindows.calls.length === calls);
        act("Side by side", "rename");
        check("rename asks", search.naming && search.query === "Side by side" && search.items[0].title === "Rename to “Side by side”");
        search.setQuery("Work Mode");
        check("a name that is taken", search.items[0].title === "“Work Mode” is already a command");
        search.activateSelected(false);
        check("changes nothing", search.naming && root.file[1].name === "Side by side");
        search.setQuery("Two halves");
        search.activateSelected(false);
        check("renamed", !search.naming && root.file.length === 2 && root.file[1].name === "Two halves");
        act("Two halves", "rename");
        search.cancelNaming();
        check("given up", !search.naming && search.query === "" && root.file[1].name === "Two halves");
        search.setQuery("Two halves");
        act("Two halves", "delete");
        check("deleted, and gone from the rows", root.file.length === 1 && root.row("Two halves") === undefined && search.open);
        search.hide();
        when("the file to be written", () => !search.commandStore.writing, () => finish());
    }

    function read(): void {
        check("the file is read", root.file.length === 3);
        // An app that is gone: the whole list stays undone, its first step included.
        search.show("gone");
        press("Gone app");
        check("a missing app is said", search.open && search.clipNotice.startsWith("Can’t run: the app is not installed") && !Settings.dark);
        // A window of an app that an earlier step opens is no obstacle.
        search.setQuery("open and place");
        press("Open and place");
        check("it runs", !search.open);
        when("its end", () => Settings.dark, () => finish());
    }

    Component.onCompleted: {
        // Not the Ollama of the computer that runs the test: its rows would join the results.
        search.localModel.enabled = false;
        Steps.windows = fakeWindows;
        Steps.tiling = fakeTiling;
        // Not what the hour says.
        Settings.setAppearance("light");
        when("the file", () => search.commandStore.status !== "loading" && !Settings.dark, () => Quickshell.env("KEEP_PART") === "read" ? read() : Quickshell.env("KEEP_PART") === "bad" ? bad() : make());
    }

    function bad(): void {
        check("the whole file is refused", search.commandStore.status === "invalid" && root.file.length === 0);
        Steps.run([{action: "appearance", value: "dark"}]);
        when("the list to end", () => Settings.dark, () => {
            search.show("keep");
            press("Keep as a Command…");
            search.setQuery("Mine");
            search.activateSelected(false);
            check("nothing is written over it", search.naming && search.clipNotice === "Your commands could not be read, so nothing was changed");
            finish();
        });
    }
}
