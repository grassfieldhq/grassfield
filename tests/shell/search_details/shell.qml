pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.search

// The detail view on the REAL Search controller (palette P11; scripts/dev/test.sh: `qs -p tests/shell/search_details`, offscreen,
// a dev session; prints "search-details: PASS" or the failures). It opens over the results only while Search is open and not in
// the Clipboard view, goes back one level at a time, takes a late answer only for a level still open, moves its ring, and closes
// with a new query, the Clipboard view, a lock and the end of the panel's fade.
ShellRoot {
    id: root

    property var failures: []

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    function level(id: string): var {
        return {id: id, title: "Title " + id, text: "Text " + id, actions: [{id: "copy", text: "Copy"}, {id: "other", text: "Other"}]};
    }

    Search {
        id: search
    }

    function run(): void {
        check("closed: no detail view", !search.openDetail(level("a")) && search.detail === null);
        search.show("");
        search.setQuery("abc");
        check("open: it shows", search.openDetail(level("a")) && search.detail.id === "a");
        check("the query stays", search.query === "abc");
        check("a level without a title is refused", !search.openDetail({id: "x"}) && search.detail.id === "a");

        // Levels.
        check("a second level covers it", search.openDetail(level("b")) && search.detail.id === "b" && search.details.length === 2);
        search.updateDetail("a", {text: "late"});
        check("the covered level is filled where it is", search.detail.id === "b" && search.details[0].text === "late");
        search.leaveDetail();
        check("back shows the first one", search.detail.id === "a" && search.detail.text === "late");
        search.updateDetail("b", {text: "too late"});
        check("nothing for a closed level", search.details.length === 1 && search.detail.id === "a");
        search.leaveDetail();
        check("back again closes it, Search stays", search.detail === null && search.open && search.query === "abc");
        search.leaveDetail();
        check("back with none open does nothing", search.detail === null && search.open);

        // The ring.
        search.openDetail(level("a"));
        search.ringDetail(1);
        check("the ring on a button", search.zone === "detail" && search.detailAction === 1);
        search.updateDetail("a", {actions: [{id: "copy", text: "Copy"}]});
        check("a button that went away gives the ring back", search.zone === "field" && search.detailAction === -1);
        search.ringDetail(0);
        search.openDetail(level("b"));
        check("another level starts in the field", search.zone === "field" && search.detailAction === -1);
        search.runDetailAction("nope");
        check("an action the level does not show does nothing", !search.detailCopied && search.open);
        search.updateDetail("b", {text: ""});
        search.runDetailAction("copy");
        check("nothing to copy", !search.detailCopied);

        // What closes it.
        search.ringDetail(0);
        search.setQuery("abcd");
        check("a new query closes every level", search.details.length === 0 && search.zone === "field");
        search.openDetail(level("a"));
        search.enterClipboard();
        check("the Clipboard view closes it", search.detail === null && search.clipboardView);
        check("and opens none", !search.openDetail(level("a")) && search.detail === null);
        search.leaveClipboard();
        search.openDetail(level("a"));
        search.hide();
        check("it stays through the fade", !search.open && search.detail !== null);
        search.released();
        check("and is dropped once the panel is gone", search.detail === null);
        search.show("");
        search.openDetail(level("a"));
        search.closeForLock();
        check("a lock closes Search and drops it at once", !search.open && search.query === "" && search.detail === null);

    }

    Timer {
        interval: 200
        running: true
        onTriggered: {
            root.run();
            console.log(root.failures.length === 0 ? "search-details: PASS" : "search-details: FAIL " + root.failures.join(", "));
            Qt.exit(root.failures.length === 0 ? 0 : 1);
        }
    }
}
