pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Quickshell
import qs.search

// The real Search, its files read by the real find-files.py, and a window that shows the results as its panel does (P4:
// tests/shell/search_files_time.sh reads the "search keystroke->files" lines this makes).
ShellRoot {
    id: root

    property var failures: []

    function check(name: string, ok: bool): void {
        if (!ok) {
            failures.push(name);
            console.log("  not so: " + name + " " + JSON.stringify([search.query, search.filesKeyMs, search.filesListed, search.items.map(i => [i.kind, i.title])]).slice(0, 700));
        }
    }

    Search {
        id: search
    }

    Window {
        id: panel
        width: 400
        height: 300
        visible: true

        Column {
            Repeater {
                model: search.items

                Text {
                    required property var modelData
                    text: modelData.title
                }
            }
        }

        FilesFrame {
            controller: search
            window: search.open ? panel : null
        }
    }

    // What the list showed of a query's files, each time it was made again: their number, and whether a source was still to answer.
    property var shown: []

    Connections {
        target: search

        function onItemsChanged(): void {
            if (root.files() > 0)
                root.shown.push([root.files(), search.liveSearches.length > 0 && !search.liveSearches[0].whole]);
        }
    }

    // As the field does on a key.
    function key(text: string): void {
        search.keyStartMs = Date.now();
        search.setQuery(text);
        search.keyStartMs = 0;
    }

    function files(): int {
        return search.items.filter(i => i.kind === "file").length;
    }

    // One step after the other, each once its searches ended and a frame had the time to be shown.
    property int step: 0
    property int waited: 0
    property int quiet: 0
    readonly property var steps: [() => {
        search.show("");
        console.log("probe: found");
        shown = [];
        key("report");
    }, () => {
        check("three files", files() === 3);
        check("the same files are not drawn again when the whole disk was read " + JSON.stringify(shown), shown.length === 1);
        check("nothing waits once they are shown", search.filesKeyMs === 0 && search.filesListed === "");
        console.log("probe: none");
        key("nothinghasthisname");
    }, () => {
        check("no file", files() === 0 && search.filesListed === "");
        console.log("probe: replaced");
        key("repo");
        key("report");
    }, () => {
        check("the second query's files", files() === 3);
        console.log("probe: slow");
        key("nothinghasthisname");
        shown = [];
        key("three");
    }, () => {
        // By its name at once, then the one that answers by what it holds, from a source that takes a second.
        check("a file is shown while a source is still to answer " + JSON.stringify(shown), shown.length === 2 && shown[0][0] === 1 && shown[0][1] && shown[1][0] === 2);
        console.log("probe: untyped");
        search.setQuery("report");
    }, () => {
        check("files of a query nobody typed", files() === 3 && search.filesListed === "");
        // The files that answer the new words too stay while the search runs again, and no other does.
        console.log("probe: kept");
        key("report t");
        check("the same files stay when a letter changes nothing", files() === 3);
        key("report th");
        check("the file that still answers stays alone", files() === 1 && search.items.some(i => i.title === "report three.txt"));
        key("deepnote");
        check("none of the words before answers other words", files() === 0);
        key("quux");
    }, () => {
        check("two files for other words", files() === 2);
        key("zorblat");
        check("they answer these words too", files() === 2 && search.items[search.selected].title === "quux zorblat.txt");
    }, () => {
        check("the best of the new answer takes the place of a row nobody chose", files() === 3 && search.items[search.selected].title === "zorblat.txt");
        key("quux");
    }, () => {
        key("zorblat");
        search.selected = search.items.findIndex(i => i.title === "quux zorblat b.txt");
    }, () => {
        check("a row that was chosen stays chosen", files() === 3 && search.items[search.selected].title === "quux zorblat b.txt");
        // A search that runs when its words grow (a stand-in, so that no clock decides) goes on, and is read with the new words.
        key("nothinghasthisname");
        const running = {term: "repor", whole: false, running: true, seq: -1};
        search.liveSearches = [running];
        key("report t");
        check("its words grew: it goes on", running.running && running.seq === search.fileSeq);
        key("report th");
        search.filesRead(running, ["one", "three"].map(n => "f\t1\t" + search.filesRoot + "/report " + n + ".txt").join("\n"));
        check("what it says is read with the new words", files() === 1 && search.items.some(i => i.title === "report three.txt"));
        key("quux");
        check("other words: it ends, and nothing of it stays", !running.running && files() === 0);
    }, () => {
        check("the search of the last words is the one that answers", files() === 2);
        console.log("probe: disk");
        key("deepnote");
    }, () => {
        check("the file only the whole reading finds", files() === 1);
        console.log("probe: closed");
        search.hide();
        check("nothing of a closed Search is kept", search.filesFound.length === 0);
        key("report");
    }, () => {
        check("a closed Search shows nothing", files() === 3 && search.filesListed === "index");
        console.log("probe: end");
        console.log("search-files-time: " + (failures.length === 0 ? "PASS" : "FAIL " + failures.join("; ")));
        Qt.exit(failures.length === 0 ? 0 : 1);
    }]

    Timer {
        interval: 25
        repeat: true
        running: true
        onTriggered: {
            root.quiet = search.filesPending ? 0 : root.quiet + 1;
            if (++root.waited > 600) {
                console.log("search-files-time: FAIL step " + root.step + " did not end");
                Qt.exit(1);
            } else if (root.quiet >= 8) {
                root.waited = 0;
                root.quiet = 0;
                root.steps[root.step++]();
            }
        }
    }
}
