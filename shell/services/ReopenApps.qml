pragma ComponentBehavior: Bound
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.lib
import qs.platform
import "ReopenApps.js" as Logic

// The apps that were open when the person left are started again at their next login (Settings > General > Login Items;
// session.reopenApps, off by default; ADR-0095). Each app decides what its window shows: no document is promised, and none is written here.
//   Kept: while the setting is on, the list of the open apps (their desktop entries) is written a moment after a window opened or closed,
//   and once more as the session ends, before the apps are asked to close (`freeze`, Power.endSession): the windows that go then are not
//   taken for apps the person closed.
//   Started: once a session (the file names the one that wrote it; a restart of the shell starts nothing), after the login items had
//   their time, one app after another; one that is open already is left alone. The file is emptied first and written again only once the
//   apps have been up a while, so an app that takes the session down with it is not started at every login.
// Off: nothing is read or watched, and the file goes.
Singleton {
    id: root

    // Set by shell.qml once the settings are read.
    property bool ready: false
    readonly property bool on: root.ready && Settings.reopenApps && !Mode.dev
    readonly property string file: Mode.stateDir + "/open-apps.json"
    readonly property string session: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ?? ""
    readonly property int count: Compositor.toplevels ? Compositor.toplevels.values.length : 0
    property bool frozen: false
    // Written from now on (not before the apps of last time are up).
    property bool settled: false
    property var queue: []

    function openIds(): var {
        const ids = [];
        for (const t of Compositor.toplevels ? Compositor.toplevels.values : []) {
            const entry = Apps.lookup(Compositor.appIdOf(t));
            if (entry && Apps.isListed(entry) && ids.indexOf(entry.id) < 0)
                ids.push(entry.id);
        }
        return ids;
    }

    function write(ids: var): void {
        writer.command = ["sh", Quickshell.shellPath("services/write-private.sh"), Mode.stateDir, root.file, Logic.serialize(root.session, ids)];
        writer.running = false;
        writer.running = true;
    }

    function save(): void {
        if (root.on && root.settled && !root.frozen)
            root.write(root.openIds());
    }

    // The session ends: this is the list, whatever closes from now on. An end that an app refused, or the person took back, is over by then.
    function freeze(): void {
        if (!root.on || !root.settled || root.frozen)
            return;
        root.save();
        root.frozen = true;
        thaw.restart();
    }

    onCountChanged: {
        if (root.on)
            soon.restart();
    }

    onOnChanged: {
        if (!root.on) {
            for (const t of [soon, first, next, up, thaw])
                t.stop();
            root.settled = false;
            root.frozen = false;
            root.queue = [];
            // Turned off, not merely not read yet: nothing about the person's apps stays.
            if (root.ready && !Mode.dev)
                Quickshell.execDetached(["rm", "-f", "--", root.file]);
            return;
        }
        reader.path = root.file;
        root.queue = Logic.toReopen(reader.text(), root.session);
        if (root.queue.length > 0) {
            root.write([]);
            first.restart();
        } else {
            up.restart();
        }
    }

    FileView {
        id: reader
        printErrors: false
        blockLoading: true
    }

    Process {
        id: writer
    }

    // Omarchy's own log out closes the windows one after the other and ends the session within a second or two: later than that.
    Timer {
        id: soon
        interval: 5000
        onTriggered: root.save()
    }

    // The login items come first: one of them may be an app of last time.
    Timer {
        id: first
        interval: 4000
        onTriggered: next.triggered()
    }

    Timer {
        id: next
        interval: 800
        onTriggered: {
            const id = root.queue[0];
            root.queue = root.queue.slice(1);
            const entry = id !== undefined ? Apps.lookup(id) : null;
            if (entry && entry.id === id && Apps.windowsOf(entry).length === 0)
                Apps.launch(entry);
            if (root.queue.length > 0)
                next.restart();
            else
                up.restart();
        }
    }

    // The apps are up and the session holds: the list is the person's again.
    Timer {
        id: up
        interval: 30000
        onTriggered: {
            root.settled = true;
            root.save();
        }
    }

    // grassfield-session-end asks for five minutes at most.
    Timer {
        id: thaw
        interval: 330000
        onTriggered: {
            root.frozen = false;
            root.save();
        }
    }
}
