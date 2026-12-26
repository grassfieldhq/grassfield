pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import qs.lib
import qs.notifications
import qs.platform
import qs.services

// Timers and reminders on the REAL singletons (scripts/dev/test.sh: `qs -p tests/shell/countdowns`, a dev session: see the
// dev-session marker file). A state file from « before a restart » is written, then the shell's service is made:
//  - what was due meanwhile rings (its notice shows under Calm and stays, its sound is asked for), and says its hour;
//  - what is still to come is back, in the menu bar's activities, without a bridge;
//  - a timer set now rings at its second; Stop ends the ringing and the notice in one step; the file follows and is private;
//  - the file cannot be written at first (a folder in the way): it is written again by itself, or what rang would ring once more.
// Prints "countdowns: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property int step: 0
    readonly property double t0: Date.now()

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }
    function ongoing(): var {
        return Object.values(MenuBridge.ongoing.items);
    }
    function banners(): var {
        const out = [];
        for (let i = 0; i < Notifications.bannerModel.count; i++)
            out.push(Notifications.bannerModel.get(i));
        return out;
    }
    function finish(): void {
        console.info(root.failures.length === 0 ? "countdowns: PASS" : "countdowns: FAIL: " + root.failures.join("; "));
        Qt.quit();
    }

    readonly property string before: JSON.stringify({version: 1, items: [
            {id: 4, kind: "reminder", label: "Appeler Awa", started: root.t0 - 7200000, ends: root.t0 - 600000},
            {id: 7, kind: "timer", label: "", started: root.t0 - 1000, ends: root.t0 + 3600000},
            {id: 9, kind: "reminder", label: "Train", started: root.t0 - 1000, ends: root.t0 + 9000000}
        ]})

    Process {
        id: writer
        running: true
        command: ["sh", Quickshell.shellPath("services/write-private.sh"), Mode.stateDir, Mode.stateDir + "/countdowns.json", root.before]
        onExited: {
            blocker.running = true;
        }
    }

    Process {
        id: blocker
        command: ["mkdir", "-p", "--", Mode.stateDir + "/countdowns.json.tmp"]
        onExited: {
            Settings.setCalmOn(true);
            next.start();
        }
    }

    Process {
        id: unblocker
        command: ["rmdir", "--", Mode.stateDir + "/countdowns.json.tmp"]
    }

    Process {
        id: reader
        command: ["sh", "-c", "stat -c %a \"$1\"; cat \"$1\"", "sh", Mode.stateDir + "/countdowns.json"]
        stdout: StdioCollector {
            onStreamFinished: {
                const mode = text.split("\n")[0];
                const saved = JSON.parse(text.slice(mode.length));
                // The next try comes by itself.
                if (saved.items.length !== 2 && root.step < 45)
                    return;
                root.check("the file is private (" + mode + ")", mode === "600");
                root.check("the file holds what waits: " + text, saved.items.length === 2 && saved.items.map(i => i.id).join() === "7,9");
                root.finish();
            }
        }
    }

    Timer {
        id: next
        interval: 400
        repeat: true
        onTriggered: {
            const b = root.banners();
            switch (root.step++) {
            case 0:
                // The first look makes the service, which reads the file.
                root.check("nothing before the file is read", Countdowns.maxItems > 0);
                break;
            case 1:
                root.check("the late reminder rings under Calm", b.length === 1 && b[0].summary === "Appeler Awa" && b[0].timeout === 0 && b[0].urgency === 2);
                root.check("it says its hour", b.length === 1 && b[0].bodyHtml.indexOf(Countdowns.hourText(root.t0 - 600000)) >= 0);
                root.check("its button shows", b.length === 1 && Notifications.isAlarm(b[0].key) && b[0].actionsJson.indexOf("stop") > 0);
                root.check("its sound is asked for", Sounds.lastArgv !== null && Sounds.lastArgv[0] === "pw-play" && /grassfield-alert-/.test(Sounds.lastArgv[Sounds.lastArgv.length - 1]));
                root.check("the timer is in the bar, the far reminder is not", root.ongoing().map(i => i.kind).join() === "timer");
                root.check("what waits is back", Countdowns.items.map(i => i.id).join() === "7,9");
                if (b.length === 1)
                    Notifications.invokeAction(b[0].key, "stop");
                root.check("one step ends it", root.banners().length === 0 && Countdowns.ringing.length === 0);
                root.check("the notice is gone from the Feed", Notifications.history.every(e => e.summary !== "Appeler Awa"));
                root.check("a timer is set", Countdowns.add(Countdowns.read("minuteur 1 s thé", false)));
                break;
            case 5:
                root.check("the timer rang", b.length === 1 && b[0].summary === "Thé" && Countdowns.ringing.length === 1);
                if (b.length === 1)
                    Notifications.dismissBanner(b[0].key);
                root.check("its x ends the ringing", Countdowns.ringing.length === 0);
                root.check("no write went through yet", Countdowns.misses > 0);
                unblocker.running = true;
                break;
            default:
                if (root.step > 7)
                    reader.running = true;
                break;
            }
        }
    }

    Timer {
        interval: 25000
        running: true
        onTriggered: {
            root.failures.push("timeout at step " + root.step);
            root.finish();
        }
    }
}
