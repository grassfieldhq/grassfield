pragma Singleton
pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import "CountdownsLogic.js" as Logic
import "../platform/Ongoing.js" as Ongoing

// The person's timers and reminders (docs/specs/notifications.md, "Timers and reminders"). Search and the
// Feed set them, the menu bar shows them as activities in progress (MenuBridge.setOwnOngoing) and ends them from the same popover.
//  - The state is $stateDir/countdowns.json (0600, written through standard input): a restart of the shell loses nothing, and what was
//    due meanwhile rings at once and says its hour.
//  - One wake-up, for the next thing to do (Logic.nextWait). A timer does not count the time asleep: the menu bar's own minute
//    (WallTicker), held while something waits, finds after a sleep what is due, ten seconds later at most.
//  - At the hour: a notice that shows under Calm and stays, and a sound of ours, again for half a minute until the notice goes.
Singleton {
    id: root

    property var state: Logic.empty()
    property bool loaded: false
    readonly property var items: root.state.items
    readonly property int maxItems: Logic.MAX_ITEMS
    readonly property bool pending: root.items.length > 0

    readonly property string path: Mode.stateDir + "/countdowns.json"

    // The session says its hours twice a day (3 PM): "at 3" is then read in the daytime.
    readonly property bool hours12: !/15/.test(Appearance.timeText(new Date(2001, 0, 1, 15, 0)))

    // The Feed opens on its field (the command of Search): FeedCountdowns takes the request.
    property bool fieldWanted: false
    function openField(screen: string): void {
        if (SessionState.refuses("countdowns"))
            return;
        root.fieldWanted = true;
        if (!Notifications.centerOpen)
            Notifications.toggleCenter(screen);
    }

    // ---- what is typed ----

    // What the text asks (Logic.parse), or null. `field`: the word may be left out.
    function read(text: string, field: bool): var {
        return Logic.parse(text, Date.now(), {hours12: root.hours12, morning: Tokens.notificationCalmTomorrowHour, field: field});
    }

    // The words of what was read or of an item: {title, detail}.
    function titleOf(kind: string, label: string): string {
        return label !== "" ? label : kind === "timer" ? qsTr("Timer") : qsTr("Reminder");
    }
    function lengthText(ms: double): string {
        const s = Math.round(ms / 1000);
        const parts = [];
        if (s >= 3600)
            parts.push(qsTr("%1 h", "hours").arg(Math.floor(s / 3600)));
        if (Math.floor(s / 60) % 60 > 0)
            parts.push(qsTr("%1 min", "minutes").arg(Math.floor(s / 60) % 60));
        if (s % 60 > 0)
            parts.push(qsTr("%1 s", "seconds").arg(s % 60));
        return parts.join(" ");
    }
    // What is left of a timer, as the menu bar says it: whole minutes ("12 min", "1 h 05"), the seconds in the last one.
    function minutesText(minutes: int): string {
        return minutes < 60 ? qsTr("%1 min", "minutes").arg(minutes) : qsTr("%1 h %2", "hours and minutes, 1 h 05").arg(Math.floor(minutes / 60)).arg(String(minutes % 60).padStart(2, "0"));
    }
    function leftText(item: var, now: double): string {
        const left = Logic.isPaused(item) ? item.left : item.ends - now;
        return left <= 60000 ? Ongoing.duration(Math.ceil(left / 1000)) : root.minutesText(Math.ceil(left / 60000));
    }
    // "15:00", "tomorrow 09:00", or the date and the time.
    function hourText(ms: double): string {
        const d = new Date(ms);
        const today = new Date();
        const tomorrow = new Date(today.getFullYear(), today.getMonth(), today.getDate() + 1);
        return d.toDateString() === today.toDateString() ? Appearance.timeText(d)
            : d.toDateString() === tomorrow.toDateString() ? qsTr("tomorrow %1", "a time").arg(Appearance.timeText(d)) : Appearance.dateTimeText(d);
    }
    // "Timer: 10 min, until 15:42", "Reminder: tomorrow 09:00".
    function askedText(asked: var): string {
        return asked.kind === "timer" ? qsTr("Timer: %1, until %2").arg(root.lengthText(asked.ms)).arg(root.hourText(Date.now() + asked.ms)) : qsTr("Reminder: %1").arg(root.hourText(asked.at));
    }

    // ---- changes ----

    function apply(next: var): void {
        root.state = next;
        root.save();
        root.check();
    }

    // Adds what `read` answered; false when the list is full.
    function add(asked: var): bool {
        const next = Logic.added(root.state, asked, Date.now());
        if (next === root.state)
            return false;
        root.apply(next);
        return true;
    }
    function more(id: int, ms: int): void {
        root.apply(Logic.longer(root.state, id, ms));
    }
    function remove(id: int): void {
        root.apply(Logic.removed(root.state, id));
    }
    // One that was removed comes back as it was.
    function putBack(item: var): void {
        root.apply(Logic.putBack(root.state, item));
    }
    // A timer waits where it is, or goes on.
    function hold(id: int, wait: bool): void {
        const next = wait ? Logic.paused(root.state, id, Date.now()) : Logic.resumed(root.state, id, Date.now());
        if (next !== root.state)
            root.apply(next);
    }

    // ---- the hour ----

    function check(): void {
        if (!root.loaded)
            return;
        const now = Date.now();
        const due = Logic.due(root.state, now);
        if (due.length > 0) {
            let next = root.state;
            for (const i of due)
                next = Logic.removed(next, i.id);
            root.state = next;
            for (const i of due)
                root.ring(i, now);
            root.save();
        }
        root.show(now);
        const wait = Logic.nextWait(root.state, now, Tokens.notificationCountdownWaitMs);
        if (wait > 0) {
            clock.interval = wait;
            clock.restart();
        } else {
            clock.stop();
        }
    }

    Timer {
        id: clock
        onTriggered: root.check()
    }

    // The menu bar's minute: right after a sleep, and when the clock is set.
    readonly property string held: root.pending ? "minute" : ""
    property string holding: ""
    onHeldChanged: {
        WallTicker.hold(root.held);
        WallTicker.release(root.holding);
        root.holding = root.held;
    }
    Connections {
        target: WallTicker
        enabled: root.pending

        function onMinuteChanged(): void {
            root.check();
        }
    }

    // The activities in progress of the menu bar. A reminder comes there in its last hour; before, the Feed has it.
    function show(now: double): void {
        const signs = root.items.filter(i => Logic.inBar(i, now)).map(i => Ongoing.ownItem({
            n: i.id,
            kind: i.kind,
            title: root.titleOf(i.kind, i.label),
            subtitle: Logic.isPaused(i) ? qsTr("Paused") : i.kind === "timer" ? qsTr("Until %1").arg(root.hourText(i.ends)) : qsTr("For %1", "an hour").arg(root.hourText(i.ends)),
            started: i.started,
            ends: i.ends,
            left: Logic.isPaused(i) ? i.left : null,
            actions: i.kind === "timer" ? [Logic.isPaused(i) ? {id: "resume", label: qsTr("Resume")} : {id: "pause", label: qsTr("Pause")}, {id: "stop", label: qsTr("Stop")}] : [{id: "stop", label: qsTr("Delete")}]
        }));
        // The same signs again are not told (each check runs once a minute).
        const key = JSON.stringify(signs);
        if (key !== root.shown) {
            root.shown = key;
            MenuBridge.setOwnOngoing(signs);
        }
    }
    property string shown: "[]"

    Connections {
        target: MenuBridge

        function onOwnAction(id: string, action: string): void {
            const item = root.items.find(i => Ongoing.ownId(i.id) === id);
            if (!item)
                return;
            if (action === "stop")
                root.remove(item.id);
            else if (action === "pause" || action === "resume")
                root.hold(item.id, action === "pause");
        }
    }

    // ---- the notice and its sound ----

    // The notices that ring still, and the sounds left to play.
    property var ringing: []
    property int ringsLeft: 0

    function ring(item: var, now: double): void {
        const late = Logic.late(item, now);
        const body = item.kind === "timer" ? (late ? qsTr("Time is up: %1. It ended at %2.").arg(root.lengthText(item.ends - item.started)).arg(root.hourText(item.ends))
                                                     : qsTr("Time is up: %1.").arg(root.lengthText(item.ends - item.started)))
            : late ? qsTr("Late: this reminder was for %1.").arg(root.hourText(item.ends)) : qsTr("It is %1.").arg(root.hourText(item.ends));
        root.ringing = root.ringing.concat([Notifications.postAlarm(root.titleOf(item.kind, item.label), body, qsTr("Stop"))]);
        root.ringsLeft = Tokens.notificationRingCount;
        root.sound();
    }

    function sound(): void {
        if (root.ringing.length === 0 || root.ringsLeft <= 0) {
            again.stop();
            return;
        }
        root.ringsLeft--;
        Sounds.play("timer");
        VisualAlert.alert();
        again.restart();
    }

    Timer {
        id: again
        interval: Tokens.notificationRingEveryMs
        onTriggered: root.sound()
    }

    Connections {
        target: Notifications

        // Its button, a click, its x, a drag, Clear All: one step, whichever it is.
        function onBannerGone(key: string): void {
            if (root.ringing.indexOf(key) < 0)
                return;
            root.ringing = root.ringing.filter(k => k !== key);
            if (root.ringing.length === 0)
                again.stop();
        }
    }

    // ---- the file ----

    FileView {
        path: root.path
        printErrors: false
        onLoaded: root.restored(text())
        onLoadFailed: root.restored("")
    }

    function restored(text: string): void {
        if (root.loaded)
            return;
        root.state = Logic.restore(text, Date.now());
        root.loaded = true;
        root.check();
    }

    property string toWrite: ""
    property bool writeAgain: false
    // Writes that failed in a row: the file is written again later, or what has rung would ring at the next session.
    property int misses: 0
    function save(): void {
        rewrite.stop();
        root.toWrite = Logic.serialize(root.state);
        if (writer.running) {
            root.writeAgain = true;
            return;
        }
        // The text goes through standard input: what a reminder says is on no command line.
        writer.command = ["sh", Quickshell.shellPath("services/write-private.sh"), Mode.stateDir, root.path, "--stdin", String(encodeURIComponent(root.toWrite).replace(/%[0-9A-F]{2}/g, "x").length)];
        writer.running = true;
    }

    Process {
        id: writer
        stdinEnabled: true
        onStarted: writer.write(root.toWrite)
        // qmllint disable signal-handler-parameters
        onExited: code => {
            // qmllint enable signal-handler-parameters
            if (code !== 0) {
                console.warn("grassfield: countdowns.json could not be written (" + code + ")");
                root.writeAgain = false;
                rewrite.interval = Math.min(Tokens.notificationCountdownWaitMs, Tokens.notificationCountdownRetryMs * Math.pow(2, root.misses));
                root.misses++;
                rewrite.restart();
                return;
            }
            root.misses = 0;
            if (root.writeAgain) {
                root.writeAgain = false;
                Qt.callLater(root.save);
            }
        }
    }

    Timer {
        id: rewrite
        onTriggered: root.save()
    }
}
