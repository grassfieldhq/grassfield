pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The windows and tabs that come back at the next start (ADR-0086 B): what was open when Files stopped. Main.qml says when a window
// changes, closes or is asked for; FilesApp keeps the list (src/windowsstore.h).
QtObject {
    id: root

    required property var app
    // Main.qml: its windows, oldest first (BrowserWindow.kept is what each one gives), and newWindow.
    required property var manager
    // This process keeps them (the one that has the name of Files on the bus, ADR-0086 A), and the person wants them back (FilesSettings.qml).
    readonly property bool active: root.app.remembersWindows === true && root.app.restoresWindows !== false
    // Started for an address, Files keeps nothing: the windows of last time wait for a start without one.
    property bool held: false
    // Windows closed a moment ago, oldest first: {at, index, kept}. They may be the first of all that a logout closes one by one.
    property var closing: []
    property int keepFor: Tokens.filesWindowsKeepDelay
    readonly property var open: root.manager.windows.map(w => w.kept).filter(kept => !!kept)

    onOpenChanged: root.changed()
    onActiveChanged: {
        root.held = false;
        root.closing = [];
        root.delay.stop();
        root.changed();
    }

    function changed(): void {
        if (root.active && !root.held && root.manager.windows.length > 0 && !root.delay.running)
            root.delay.start();
    }

    property Timer delay: Timer {
        interval: root.keepFor
        onTriggered: root.write()
    }

    // A window closed, the `index`th; `kept` is null when its tabs went to another one.
    function closed(kept: var, index: int): void {
        if (!root.active || root.held)
            return;
        if (kept)
            root.closing = root.closing.concat([{at: Date.now(), index: index, kept: kept}]);
        // The last one: what is left to write is what the person had, and Files may stop at any time from now on.
        if (root.manager.windows.length === 0) {
            root.delay.stop();
            root.write();
        } else {
            root.delay.start();
        }
    }

    function write(): void {
        const now = Date.now();
        const gone = root.manager.windows.length === 0;
        const lately = root.closing.filter((c, i) => now - c.at < root.keepFor || (gone && i === root.closing.length - 1));
        const list = root.open.slice();
        // Each one back at its place: the last closed first.
        for (let i = lately.length - 1; i >= 0; i--)
            list.splice(Math.min(lately[i].index, list.length), 0, lately[i].kept);
        root.closing = gone ? [] : lately;
        root.app.saveWindows(list);
        if (root.closing.length > 0)
            root.delay.start();
    }

    // Before a window opens for an address: with none open, those of last time are not replaced.
    function hold(): void {
        if (root.active && root.manager.windows.length === 0)
            root.held = root.app.savedWindows().length > 0;
    }

    // Started, or asked for, without an address: opens the windows of last time and returns the last of them. Null when there is none, or
    // when Files has its windows already: a new one is wanted.
    function restore(): var {
        if (!root.active || (root.manager.windows.length > 0 && !root.held))
            return null;
        let last = null;
        for (const kept of root.app.openSavedWindows())
            last = root.manager.restoreWindow(kept) ?? last;
        root.held = false;
        root.closing = [];
        root.delay.start();
        return last;
    }
}
