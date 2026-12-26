pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.search

// The real Search with a sentence about a file (docs/specs/search.md "Find"), against a stand-in for Files (tests/shell/search_find.sh).
ShellRoot {
    id: root

    property var failures: []
    readonly property string files: Quickshell.env("GRASSFIELD_SEARCH_ROOT")

    function check(name: string, ok: bool): void {
        if (!ok) {
            failures.push(name);
            console.log("  not so: " + name + " " + JSON.stringify([search.findState, search.findLacks, search.selected, search.items.map(i => [i.groupId, i.title, i.subtitle])]).slice(0, 700));
        }
    }

    Search {
        id: search
    }

    // Types `query`, then asks `then` once its searches ended.
    function type(query: string, then: var): void {
        search.show("");
        search.setQuery(query);
        waiting = {ready: () => !search.filesPending, then: then, what: query};
    }

    function when(what: string, ready: var, then: var): void {
        waiting = {ready: ready, then: then, what: what};
    }

    property var waiting: null
    property int waited: 0

    Timer {
        interval: 20
        repeat: true
        running: root.waiting !== null
        onTriggered: {
            const w = root.waiting;
            if (!w.ready()) {
                if (++root.waited > 500) {
                    root.check("in time: " + w.what, false);
                    root.finish();
                }
                return;
            }
            root.waited = 0;
            root.waiting = null;
            w.then();
        }
    }

    function finish(): void {
        waiting = null;
        console.log("search-find: " + (failures.length === 0 ? "PASS" : "FAIL " + failures.join("; ")));
        Qt.exit(failures.length === 0 ? 0 : 1);
    }

    function titles(group: string): var {
        return search.items.filter(i => i.groupId === group).map(i => i.title);
    }

    // The filters' row, null without one.
    function row(): var {
        return search.items.find(i => i.kind === "find") ?? null;
    }

    Timer {
        interval: 300
        running: true
        onTriggered: root.found()
    }

    function found(): void {
        search.show("");
        search.setQuery("the devis of last week");
        when("the search", () => search.findState === "searching", () => {
            check("the filters at once", row() !== null && row().title === "devis · Modified last week" && row().subtitle === "Searching…" && search.items.length === 1);
            when("the files", () => !search.filesPending, () => {
                check("the files, and only those of the home folder", JSON.stringify(titles("top").concat(titles("files"))) === '["devis.odt","devis lilas.pdf"]');
                check("the first file is chosen, not the filters", search.selected === 0 && search.items[0].kind === "file");
                check("the filters after them", search.items[search.items.length - 1].kind === "find" && row().subtitle === "Show in Files, where each filter can be changed");
                nothing();
            });
        });
    }

    function nothing(): void {
        type("nothing of yesterday", () => {
            check("nothing found: the filters stay", search.items.length === 1 && row().title === "nothing · Modified yesterday" && row().subtitle === "No file found. Show in Files to change the filters");
            type("budget of yesterday", () => {
                check("stopped", row().subtitle === "Stopped before the end. Show in Files to search in one folder");
                type("secret notes that say hello", () => {
                    check("what they hold", row() !== null && row().title.startsWith("secret notes · contains “hello”"));
                    type("the secret that says hello", () => {
                        check("contents that can't be read", row().subtitle === "What files hold can’t be read here. Show in Files to change the filters");
                        type("broken of yesterday", () => {
                            check("a search that fails leaves no row", row() === null && search.findState === "failed");
                            weak();
                        });
                    });
                });
            });
        });
    }

    // A kind and words, without a date: they may be anything's name.
    function weak(): void {
        search.show("");
        search.setQuery("account picture");
        check("a setting of that name: nothing is searched", search.find !== null && !search.find.sure && !search.finding && titles("top").concat(titles("settings")).indexOf("Users") >= 0);
        type("photos of nobody", () => {
            check("no file, no row", row() === null);
            type("photos of Léa", () => {
                check("a file, and the filters", row() !== null && row().title === "Léa · Images" && search.items[0].title === "a.jpg");
                type("the name of yesterday", () => {
                    check("a name written as the sentence comes first", search.items[0].title === "the name of yesterday.txt");
                    type("many of yesterday", () => {
                        check("many files, a few rows", titles("top").length + titles("files").length === 20 && row() !== null);
                        stop();
                    });
                });
            });
        });
    }

    function stop(): void {
        search.show("");
        search.setQuery("slow of yesterday");
        when("the slow one", () => search.foundFiles.length === 1, () => {
            search.setQuery("slow");
            check("another query forgets it", search.find === null && search.foundFiles.length === 0 && row() === null);
            search.setQuery("slow of yesterday");
            when("the slow one again", () => search.foundFiles.length === 1, () => {
                search.hide();
                check("closing too", search.foundFiles.length === 0 && !search.filesPending);
                type("devis of yesterday", () => {
                    search.activate(row(), false);
                    check("Return closes Search", !search.open);
                    search.showDocuments = false;
                    search.show("");
                    search.setQuery("devis of today");
                    check("no documents in Search, no Find", search.find === null);
                    search.showDocuments = true;
                    search.filesCommand = [];
                    type("devis of today", () => {
                        check("without Files, no Find", search.find === null && row() === null);
                        search.filesCommand = ["/nonexistent/grassfield-files"];
                        type("devis of today", () => {
                            check("Files that cannot start leaves no row", row() === null && search.findState === "failed" && !search.filesPending);
                            finish();
                        });
                    });
                });
            });
        });
    }
}
