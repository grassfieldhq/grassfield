pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import qs.notifications
import qs.services

// Audit of 2026-12-24, U5, on the REAL Notifications singleton (scripts/dev/test.sh: `qs -p tests/shell/notif_sender`, a dev session
// without the D-Bus server; see the dev-session marker file): a card leads back to its app, what came and went unseen is counted,
// a clear can be undone, and an alert repeated while it stands is one banner.
// Prints "notif-sender: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    component FakeNotification: QtObject {
        property int id: 1
        property bool tracked: false
        property string appName: "Backup"
        property string appIcon: ""
        property string summary: "Disk is full"
        property string body: "Free some space."
        property var actions: []
        property int urgency: NotificationUrgency.Normal
        property real expireTimeout: -1
        property string image: ""
        property bool resident: false
        property var hints: ({})
        property string desktopEntry: ""
        property int dismissed: 0

        signal closed(int reason)

        function dismiss(): void {
            dismissed++;
        }
    }

    Component {
        id: fake

        FakeNotification {}
    }

    function send(props: var): string {
        const n = fake.createObject(root, props);
        Notifications.accept(n);
        return Notifications.history[0].key;
    }

    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            // The history file is read first, and the applications of the machine.
            if (!Notifications.historyReady)
                return;
            running = false;
            root.run();
        }
    }

    function run(): void {
        Notifications.setCalm(false);
        Notifications.clearAll();
        Notifications.undoClear();
        Notifications.clearAll();

        // ---- the sender ----
        const apps = DesktopEntries.applications.values.filter(e => e.id !== "" && Apps.lookup(e.id) === e);
        const script = send({id: 1, appName: "notify-send"});
        check("a script's notify-send is no application's name", Notifications.senderName(script, "notify-send") === "");
        check("nothing to open for it", Notifications.senderWindows(script).length === 0);
        // S1-16: a click on its card in the Feed leads nowhere: the card stays; a default action still runs, once, and the card goes.
        check("a click in the Feed keeps a card that leads nowhere", !Notifications.activateDefault(script, "grassfield-notification-center") && Notifications.entryFor(script) !== null);
        let ran = 0;
        const acting = send({id: 21, appName: "notify-send", actions: [{identifier: "later", text: "Later", invoke: () => ran += 10}, {identifier: "default", text: "Open", invoke: () => ran++}]});
        Notifications.toggleCenter("");
        check("its default action runs from the Feed", Notifications.activateDefault(acting, "grassfield-notification-center") && ran === 1 && Notifications.entryFor(acting) === null);
        check("and the Feed closes", !Notifications.centerOpen);
        const plain = send({id: 22, appName: "notify-send"});
        check("a banner that leads nowhere goes", Notifications.activateDefault(plain) && Notifications.entryFor(plain) === null);
        const unknown = send({id: 2, appName: "Backup of Nobody"});
        check("an unknown sender keeps the name it gave", Notifications.senderName(unknown, "Backup of Nobody") === "Backup of Nobody" && Notifications.senderEntry(unknown) === null);
        if (apps.length > 0) {
            const known = send({id: 3, appName: "x", desktopEntry: apps[0].id});
            check("a desktop entry names its application", Notifications.senderEntry(known) === apps[0] && Notifications.senderName(known, "x") === Apps.displayName(apps[0]));
        } else {
            console.log("notif-sender: no application installed here; the lookup by desktop entry was not run");
        }
        const path = send({id: 4, appName: "notify-send", desktopEntry: "../../evil"});
        check("a path is never a desktop entry", Notifications.entryFor(path).desktop === "");

        // ---- said to a screen reader (A8-03) ----
        const said = send({id: 23, appName: "notify-send", summary: "Meeting at 3", body: "Room <b>Akwa</b> &amp; tea"});
        check("a new banner is said once", Notifications.takeSpeech(said) && !Notifications.takeSpeech(said));
        check("in plain words", Notifications.spokenOf(["Calendar", "Meeting at 3", "Room <b>Akwa</b> &amp; tea."]) === "Calendar. Meeting at 3. Room Akwa & tea.");
        check("the app named once", Notifications.spokenOf(["Calendar", "Calendar", ""]) === "Calendar.");
        Notifications.bannersHeld = true;
        const held = send({id: 24, appName: "notify-send", summary: "While away"});
        check("never over the screen saver", !Notifications.takeSpeech(held));
        Notifications.bannersHeld = false;
        check("but once it ends", Notifications.takeSpeech(held));
        Notifications.clear(said);
        Notifications.clear(held);

        // ---- what was not seen ----
        Notifications.toggleCenter("");
        Notifications.closeCenter();
        check("opening the Feed clears the count", Notifications.missedCount === 0);
        const seen = send({id: 5, summary: "One"});
        check("a banner on screen is not missed", Notifications.missedCount === 0);
        Notifications.dismissBanner(seen);
        check("a dismissed one either", Notifications.missedCount === 0);
        const left = send({id: 6, summary: "Two"});
        Notifications.miss(left);
        Notifications.expireBanner(left);
        check("one that left by itself is", Notifications.missedCount === 1);
        Notifications.clear(left);
        check("cleared, it is not any more", Notifications.missedCount === 0);
        Notifications.setCalm(true);
        send({id: 7, summary: "Three"});
        check("one that Calm held back is missed", Notifications.missedCount === 1);
        Notifications.setCalm(false);
        Notifications.toggleCenter("");
        check("seen in the Feed", Notifications.missedCount === 0);

        // ---- undo ----
        const before = Notifications.history.map(e => e.key);
        Notifications.clearAll();
        check("Clear All empties the Feed", Notifications.history.length === 0 && Notifications.canUndoClear);
        const newer = send({id: 8, summary: "Four"});
        Notifications.undoClear();
        const after = Notifications.history.map(e => e.key);
        check("Undo brings every card back, under what arrived since", !Notifications.canUndoClear && after[0] === newer && after.slice(1).join() === before.join());
        check("as cards of the past", Notifications.history.slice(1).every(e => e.nid === -1));
        check("shown again", Notifications.centerModel.count > 0);
        const mine = Notifications.keysOf("Backup");
        const others = Notifications.history.length - mine.length;
        Notifications.clearKeys(mine);
        Notifications.undoClear();
        check("a group comes back too", Notifications.keysOf("Backup").length === mine.length && Notifications.history.length === mine.length + others);
        Notifications.clearAll();
        Notifications.closeCenter();
        check("the Feed closes: what was cleared is gone", !Notifications.canUndoClear);
        Notifications.undoClear();
        check("nothing comes back then", Notifications.history.length === 0);

        // ---- a repeated alert ----
        const alarm = {summary: "Battery is low", urgency: NotificationUrgency.Critical};
        const first = send(Object.assign({id: 9}, alarm));
        const second = send(Object.assign({id: 10}, alarm));
        send(Object.assign({id: 11}, alarm, {body: "Another text"}));
        check("the same alert twice is one banner, the newest", Notifications.bannerCount === 2 && Notifications.bannerKeys.indexOf(second) >= 0 && Notifications.bannerKeys.indexOf(first) < 0);
        check("the Feed has every card", Notifications.history.length === 3);
        check("no timer was left for the one that went", Notifications.bannerTimers[first] === undefined);

        console.log(failures.length === 0 ? "notif-sender: PASS" : "notif-sender: FAIL " + failures.join("; "));
        Qt.quit();
    }
}
