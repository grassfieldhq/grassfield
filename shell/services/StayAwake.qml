pragma Singleton
import QtQuick
import Quickshell
import Grassfield.Ui
import "StayAwakeLogic.js" as Logic

// Stay Awake (cahier des charges R-6.14.8, ADR-0079 section 3.4; docs/specs/controlcenter.md "Stay Awake", R12): the displays stay
// on and the session does not lock by itself, for 30 minutes, 1 hour, 2 hours, or until it is turned off. Quick Settings, the menu
// bar's item and Search drive it.
// It holds nothing itself: while `on`, shell.qml has LockClient renew the lease that applications' inhibitors use (`idle inhibit`,
// 150 s at most each) and keeps the screen saver from starting. The security process does not know Stay Awake: a lock the person
// asks for, the lid and the lock before sleep never read the lease, and a shell that dies lets it run out.
// It ends when it is turned off, when its time is over, as soon as the session reads locked (SessionState.locked, fail closed: a
// security process that says nothing ends it too), and on battery at the low battery warning. Nothing is stored, so it ends with
// the session, and with the shell.
Singleton {
    id: root

    // "" while off, else one of StayAwakeLogic.CHOICES.
    property string choice: ""
    readonly property bool on: root.choice !== ""
    // The wall time it ends at (ms since the epoch), 0 for no end of its own; and that time as the surfaces write it ("14:30").
    property double until: 0
    readonly property string untilText: root.until > 0 ? Qt.locale().toString(new Date(root.until), Qt.locale().timeFormat(Locale.ShortFormat)) : ""
    // The state in a few words, as Quick Settings and the menu bar's menu say it.
    readonly property string stateText: !root.on ? qsTranslate("StayAwake", "Off") : root.until > 0 ? qsTr("Until %1").arg(root.untilText) : qsTr("Until turned off")

    readonly property var durations: ({halfHour: Tokens.stayAwakeHalfHourMs, hour: Tokens.stayAwakeHourMs, twoHours: Tokens.stayAwakeTwoHoursMs})
    readonly property int batteryStep: Logic.batteryStep(Battery.present, Battery.source, Battery.level)
    // The battery's step when it was turned on, or the last better one: a warning under it ends Stay Awake. Turned on when the
    // battery is already low, it lasts until the next warning.
    property int batteryFrom: 0

    function start(choice: string): void {
        if (Logic.CHOICES.indexOf(choice) < 0 || SessionState.refuses("Stay Awake"))
            return;
        const ms = Logic.durationMs(choice, root.durations);
        root.batteryFrom = root.batteryStep;
        root.until = ms > 0 ? Date.now() + ms : 0;
        sinceOn.restart();
        root.choice = choice;
        console.info("grassfield: Stay Awake is on (" + choice + ")");
        root.check();
    }

    function stop(why: string): void {
        if (!root.on)
            return;
        endCheck.stop();
        root.choice = "";
        root.until = 0;
        console.info("grassfield: Stay Awake is off (" + why + ")");
    }

    // On until it is turned off, or off (the tile's disk, the detail's switch, Search).
    function setOn(on: bool): void {
        if (on)
            root.start("always");
        else
            root.stop("turned off");
    }

    // Ends it if its time is over, else looks again later.
    function check(): void {
        const ms = Logic.durationMs(root.choice, root.durations);
        if (!root.on || ms === 0) {
            endCheck.stop();
            return;
        }
        if (Logic.timeOver(ms, sinceOn.elapsedMs(), root.until, Date.now())) {
            root.stop("its time is over");
            return;
        }
        endCheck.interval = Logic.nextCheckMs(ms, sinceOn.elapsedMs(), Tokens.stayAwakeCheckMs);
        endCheck.restart();
    }

    onBatteryStepChanged: {
        if (root.on && root.batteryStep > root.batteryFrom)
            root.stop("low battery");
        else
            root.batteryFrom = root.batteryStep;
    }

    Connections {
        target: SessionState

        function onLockedChanged(): void {
            if (SessionState.locked)
                root.stop("the session is locked");
        }
    }

    ElapsedTimer {
        id: sinceOn
    }

    Timer {
        id: endCheck
        onTriggered: root.check()
    }
}
