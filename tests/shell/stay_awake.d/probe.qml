import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import "lib/LockState.js" as LockState

// The probe of tests/shell/stay_awake.sh: the REAL StayAwake, SessionState and LockClient, with the bindings of shell.qml. It plays
// the security process (a lock state every beat, written as LockPublisher does) and reads the calls LockClient makes to it from the
// log of the script's stub `qs`. The script's copy of the services has short times and a battery step the probe sets. Prints
// "stay-awake: PASS" or the failures.
ShellRoot {
    id: root

    settings.watchFiles: false

    property string published: "unlocked"
    property bool beating: true
    property int seq: 0
    property var failures: []
    property int stepAt: 0

    function check(name: string, ok: bool): void {
        if (!ok)
            root.failures.push(name);
    }

    function publish(): void {
        root.seq++;
        out.setText(LockState.format(root.published, root.seq, 4242, false, {}, false, false) + "\n");
    }

    // The leases asked for so far, in seconds.
    function leases(): var {
        calls.reload();
        calls.waitForJob();
        return String(calls.text()).split("\n").filter(l => / call idle inhibit \d+$/.test(l)).map(l => Number(l.split(" ").pop()));
    }

    function lastLease(): int {
        const l = root.leases();
        return l.length > 0 ? l[l.length - 1] : -1;
    }

    Binding {
        target: SessionState
        property: "locked"
        value: LockClient.locked
    }
    Binding {
        target: LockClient
        property: "busInhibited"
        value: StayAwake.on
    }

    FileView {
        id: out
        path: LockClient.path
        atomicWrites: true
        printErrors: false
    }

    FileView {
        id: calls
        path: Quickshell.env("STAY_AWAKE_CALLS")
        blockLoading: true
        printErrors: false
    }

    Timer {
        interval: LockState.HEARTBEAT_MS
        repeat: true
        triggeredOnStart: true
        running: root.beating
        onTriggered: root.publish()
    }

    // [what to do and check, how long to wait before the next one (ms)]
    readonly property var steps: [
        // The first state read is no beat: unlocked from the second one.
        [() => {}, LockState.HEARTBEAT_MS + 1000],
        [() => {
                root.check("the session reads unlocked", !SessionState.locked);
                root.check("off at the start, no lease", !StayAwake.on && root.leases().length === 0);
                StayAwake.start("nonsense");
                root.check("an unknown choice does nothing", !StayAwake.on);
                StayAwake.start("halfHour");
                root.check("on, with its end", StayAwake.on && StayAwake.choice === "halfHour" && StayAwake.until > Date.now());
                root.check("the end is written", StayAwake.untilText !== "" && StayAwake.stateText.indexOf(StayAwake.untilText) >= 0);
            }, 700],
        [() => root.check("a lease of 150 s is asked for (" + root.lastLease() + ")", root.lastLease() === 150), 2500],
        [() => {
                root.check("its time over, it is off", !StayAwake.on && StayAwake.until === 0);
                root.check("and the lease is ended (" + root.lastLease() + ")", root.lastLease() === 0);
                StayAwake.setOn(true);
                root.check("on until it is turned off", StayAwake.choice === "always" && StayAwake.until === 0);
            }, 2500],
        [() => {
                const l = root.leases();
                const renewed = l.length - 1 - l.lastIndexOf(0);
                root.check("the lease is renewed while it is on (" + renewed + " times)", renewed >= 3 && l[l.length - 1] === 150);
                StayAwake.setOn(false);
                root.check("turned off", !StayAwake.on);
            }, 700],
        [() => {
                root.check("turned off, the lease is ended", root.lastLease() === 0);
                StayAwake.start("hour");
                StayAwake.batteryStep = 1;
                root.check("the low battery warning ends it", !StayAwake.on);
                StayAwake.start("hour");
                root.check("the person can turn it on again on a low battery", StayAwake.on);
                StayAwake.batteryStep = 2;
                root.check("until the next warning", !StayAwake.on);
                StayAwake.start("hour");
                StayAwake.batteryStep = 0;
                root.check("the charger plugged in ends nothing", StayAwake.on);
                StayAwake.batteryStep = 1;
                root.check("and the warning counts again after it", !StayAwake.on);
                StayAwake.batteryStep = 0;
                // The person locks the session: the security process says so.
                StayAwake.start("always");
                root.published = "locking";
                root.publish();
            }, 1000],
        [() => {
                root.check("a lock ends it", SessionState.locked && !StayAwake.on);
                root.check("and its lease (" + root.lastLease() + ")", root.lastLease() === 0);
                StayAwake.start("always");
                root.check("it cannot be turned on while the session is locked", !StayAwake.on);
                root.published = "unlocked";
                root.publish();
            }, 1000],
        [() => {
                root.check("the unlock does not bring it back", !SessionState.locked && !StayAwake.on && root.lastLease() === 0);
                StayAwake.start("always");
                root.check("on again", StayAwake.on);
                root.beating = false;
            }, LockState.STALE_MS + 2500],
        [() => root.check("a security process that says nothing ends it (fail closed)", SessionState.locked && !StayAwake.on), 0]
    ]

    Timer {
        id: next
        running: true
        interval: 1
        onTriggered: {
            const s = root.steps[root.stepAt++];
            if (!s) {
                console.log(root.failures.length === 0 ? "stay-awake: PASS" : "stay-awake: FAIL " + root.failures.join("; "));
                Qt.exit(root.failures.length === 0 ? 0 : 1);
                return;
            }
            s[0]();
            next.interval = Math.max(1, s[1]);
            next.restart();
        }
    }
}
