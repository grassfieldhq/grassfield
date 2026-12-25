pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../../apps/files/qml"

// The windows and tabs that come back at the next start of Files (apps/files/qml/WindowsMemory.qml, ADR-0086 B): what is written, and when.
// Main.qml and FilesApp are stand-ins; windowsstore.cpp has its own tests, and the real windows are in tst_filesbrowser.qml.
TestCase {
    id: test
    name: "FilesWindows"

    // The file, as FilesApp gives it.
    Component {
        id: appComponent
        QtObject {
            property bool remembersWindows: true
            property bool restoresWindows: true
            property var file: []
            property bool opening: false
            property int writes: 0
            function savedWindows(): var {
                return opening ? [] : file;
            }
            function openSavedWindows(): var {
                const windows = savedWindows();
                opening = windows.length > 0;
                return windows;
            }
            function saveWindows(windows: var): void {
                file = windows;
                opening = false;
                writes++;
            }
        }
    }

    Component {
        id: managerComponent
        QtObject {
            id: files
            property var app
            property var windows: []
            property WindowsMemory memory: WindowsMemory {
                app: files.app
                manager: files
                keepFor: 150
            }
            function open(name: string): var {
                const w = windowComponent.createObject(files, {kept: {name: name}});
                files.windows = files.windows.concat([w]);
                return w;
            }
            function restoreWindow(kept: var): var {
                return files.open(kept.name);
            }
            // Main.qml's forgetWindow.
            function close(name: string): void {
                const index = files.windows.findIndex(w => w.kept && w.kept.name === name);
                const kept = files.windows[index].kept;
                files.windows = files.windows.filter((w, i) => i !== index);
                files.memory.closed(kept, index);
            }
        }
    }

    Component {
        id: windowComponent
        QtObject {
            property var kept
        }
    }

    property var app: null

    function init(): void {
        test.app = appComponent.createObject(test); // it outlives the managers of the test
    }

    // Files started: a new process on the same file.
    function start(): var {
        return createTemporaryObject(managerComponent, test, {app: test.app});
    }

    function names(): string {
        return test.app.file.map(w => w.name).join(" ");
    }

    function test_whatIsOpenIsWrittenAMomentAfterAChange() {
        const files = test.start();
        const a = files.open("a");
        files.open("b");
        compare(test.app.writes, 0);
        tryCompare(test.app, "writes", 1);
        compare(test.names(), "a b");
        a.kept = {name: "a2"}; // another folder, a tab, a size
        tryCompare(test.app, "writes", 2);
        compare(test.names(), "a2 b");
        wait(300);
        compare(test.app.writes, 2, "nothing changes, nothing is written");
    }

    // Files' settings: a new window at each start, and nothing kept meanwhile; chosen again, what is open is kept.
    function test_nothingIsKeptWhenANewWindowIsWanted() {
        test.app.restoresWindows = false;
        test.app.file = [{name: "old"}];
        const files = test.start();
        compare(files.memory.restore(), null, "a new window");
        files.open("a");
        wait(300);
        compare(test.app.writes, 0);
        test.app.restoresWindows = true;
        tryCompare(test.app, "writes", 1);
        compare(test.names(), "a");
        test.app.restoresWindows = false;
        files.open("b");
        files.close("a");
        wait(300);
        compare(test.app.writes, 1);
    }

    // A window closed on its own, while others stay, does not come back.
    function test_aWindowClosedOnItsOwnIsForgotten() {
        const files = test.start();
        files.open("a");
        files.open("b");
        tryCompare(test.app, "writes", 1);
        files.close("a");
        tryVerify(() => test.names() === "b", 2000);
        files.close("b");
        compare(test.names(), "b", "the last one was where the person is");
    }

    // A logout closes the windows one by one, and Files stops with the last.
    function test_windowsClosedTogetherComeBackTogether() {
        const files = test.start();
        for (const name of ["a", "b", "c"])
            files.open(name);
        tryCompare(test.app, "writes", 1);
        files.close("b");
        wait(40);
        files.close("a");
        files.close("c");
        compare(test.names(), "a b c", "in their order");
        const next = test.start();
        verify(next.memory.restore() === next.windows[2]);
        compare(next.windows.map(w => w.kept.name).join(" "), "a b c");
        verify(test.app.opening);
        tryVerify(() => !test.app.opening, 2000, "they opened: the next start may open them");
        compare(test.names(), "a b c");
    }

    // Its tabs went to another window: it is not one more.
    function test_anEmptiedWindowIsNotKept() {
        const files = test.start();
        const a = files.open("a");
        files.open("b");
        a.kept = null;
        files.windows = files.windows.slice(1);
        files.memory.closed(null, 0);
        tryVerify(() => test.app.writes > 0 && test.names() === "b", 2000);
    }

    // Started to show an address, Files neither opens the windows of last time nor replaces them.
    function test_aStartForAnAddressLeavesTheOthersWaiting() {
        test.app.file = [{name: "a"}, {name: "b"}];
        const files = test.start();
        files.memory.hold();
        files.open("shown");
        files.close("shown");
        files.open("shown");
        wait(300);
        compare(test.app.writes, 0);
        compare(test.names(), "a b");
        // Asked for without an address: they come, once.
        verify(files.memory.restore() !== null);
        compare(files.windows.length, 3);
        tryVerify(() => test.names() === "shown a b", 2000);
        verify(files.memory.restore() === null, "Files has its windows: a new one is wanted");
    }

    // Nothing to protect: the windows of a start for an address are kept as any.
    function test_aStartForAnAddressWithNothingKept() {
        const files = test.start();
        files.memory.hold();
        files.open("shown");
        tryVerify(() => test.names() === "shown", 2000);
        verify(files.memory.restore() === null);
    }

    // The last window closed, a copy goes on: the same process is asked for windows again.
    function test_theSameProcessOpensThemAgain() {
        const files = test.start();
        files.open("a");
        files.close("a");
        compare(test.names(), "a");
        files.memory.hold();
        files.open("shown");
        files.close("shown");
        compare(test.names(), "a");
        verify(files.memory.restore() !== null);
        compare(files.windows[0].kept.name, "a");
    }

    // A Files without the name on the bus (the first one does not answer) reads and writes nothing.
    function test_anotherProcessLeavesTheFileAlone() {
        test.app.file = [{name: "a"}];
        test.app.remembersWindows = false;
        const files = test.start();
        files.memory.hold();
        verify(files.memory.restore() === null);
        files.open("b");
        files.close("b");
        wait(300);
        compare(test.app.writes, 0);
        compare(test.names(), "a");
    }
}
