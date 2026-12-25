import QtQuick
import QtTest
import "../../shell/overlay/ForceQuitRows.js" as Rows

// Stop an App: one row per process (A4-35, A3-23).
TestCase {
    name: "ForceQuitRows"

    function show(windows) {
        return Rows.group(windows).map(r => r.appId + ":" + r.pid + "x" + r.count + (r.title !== "" ? "[" + r.title + "]" : "") + "@" + r.first).join(" ");
    }

    function test_oneRowPerProcess() {
        compare(show([
            {pid: 10, appId: "chrome", title: "A"}, {pid: 20, appId: "foot", title: "~"}, {pid: 10, appId: "chrome", title: "B"}
        ]), "chrome:10x2@0 foot:20x1@1", "a browser's windows are one row; an app alone needs no title");
        compare(show([{pid: 20, appId: "foot", title: "~"}, {pid: 21, appId: "foot", title: "vim"}]), "foot:20x1[~]@0 foot:21x1[vim]@1", "two terminals are told apart");
        compare(show([]), "");
    }

    function test_aProcessNotKnownYet() {
        compare(show([{pid: 0, appId: "foot", title: "a"}, {pid: 0, appId: "foot", title: "b"}, {pid: 0, appId: "kate", title: "c"}]), "foot:0x2@0 kate:0x1@2");
    }

    function test_thePanelUsesThem() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/overlay/ForceQuitPanel.qml"), false);
        xhr.send();
        const panel = xhr.responseText;
        verify(/model: root\.rows/.test(panel));
        verify(/NotResponding\.isMarked\(row\.modelData\.pid\)/.test(panel));
    }
}
