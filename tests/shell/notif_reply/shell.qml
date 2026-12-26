pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Quickshell
import Quickshell.Services.Notifications
import Grassfield.Ui
import qs.notifications

// Answering in the notification (docs/specs/notifications.md, Answering in the notification; R-6.14.7) on the REAL singleton, the
// REAL banner stack and the REAL list of the Feed, side by side in a plain window (scripts/dev/test.sh: `qs -p
// tests/shell/notif_reply`, offscreen, a dev session without the D-Bus server). The sender is a stand-in with the properties and
// signals of Quickshell's Notification. The keyboard itself (the compositor's focus grab, Banners.qml) needs Hyprland: not here.
// Prints "notif-reply: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property int at: 0
    property string key: ""

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    component FakeNotification: QtObject {
        id: fake

        property int id: 7
        property bool tracked: false
        property string appName: "WhatsApp"
        property string appIcon: ""
        property string summary: "Arthur"
        property string body: "Tu viens ?"
        property var actions: []
        property int urgency: NotificationUrgency.Normal
        property real expireTimeout: -1
        property string image: ""
        property bool resident: true
        property string desktopEntry: ""
        property bool hasInlineReply: true
        property string inlineReplyPlaceholder: "Reply"
        property var hints: ({"x-kde-origin-name": "Pixel 9", "x-kde-reply-placeholder-text": "Reply to Arthur", "suppress-sound": true})
        property var answers: []
        property int dismissed: 0
        property int expired: 0

        signal closed(int reason)

        function sendInlineReply(text: string): void {
            fake.answers = fake.answers.concat([text]);
            if (!fake.resident)
                fake.closed(NotificationCloseReason.Dismissed);
        }
        function dismiss(): void {
            fake.dismissed++;
            fake.closed(NotificationCloseReason.Dismissed);
        }
        function expire(): void {
            fake.expired++;
            fake.closed(NotificationCloseReason.Expired);
        }
    }

    Component {
        id: maker

        FakeNotification {}
    }
    property var phone: null
    property var second: null

    QtObject {
        id: hostStub

        property string hoverApp: ""

        function addSurface(item: var, clip: bool, radius: real, fader: var): void {
        }

        function hoverCard(app: string, over: bool): void {
        }
    }

    Window {
        id: win

        visible: true
        width: 1000
        height: 800

        BannerStack {
            id: stack
            width: 500
            height: parent.height
            screenWidth: 1920
        }

        FocusScope {
            id: panel

            readonly property int gutter: 12
            property int escapes: 0

            x: 540
            width: 400
            height: parent.height
            focus: true
            Keys.onEscapePressed: panel.escapes++

            NotificationList {
                id: list

                width: parent.width
                height: parent.height
                host: hostStub
                panel: panel
                editTarget: panel
                closeTarget: panel
            }
        }
    }

    // Real key and mouse events.
    TestCase {
        id: input

        name: "input"
        when: false
    }

    function named(item: var, name: string): var {
        for (const c of item.children) {
            if (c.objectName === name)
                return c;
            const r = named(c, name);
            if (r)
                return r;
        }
        return null;
    }
    function slot(): var {
        for (const s of stack.column.children) {
            if (s.key === root.key && !s.gone)
                return s;
        }
        return null;
    }
    function field(): var {
        const s = slot();
        return s ? named(s, "replyField") : null;
    }
    function card(): var {
        for (let i = 0; i < list.count; i++) {
            const it = list.itemAtIndex(i);
            if (it && it.key === root.key && !it.removing)
                return it;
        }
        return null;
    }
    function shown(name: string): bool {
        const s = slot();
        const it = s ? named(s, name) : null;
        return it !== null && it.visible;
    }
    function banner(): bool {
        for (let i = 0; i < Notifications.bannerModel.count; i++) {
            if (Notifications.bannerModel.get(i).key === root.key)
                return true;
        }
        return false;
    }
    function post(properties: var): var {
        const n = maker.createObject(root, properties || {});
        Notifications.accept(n);
        root.key = Notifications.history[0].key;
        return n;
    }

    readonly property var steps: [
        () => {
            root.phone = root.post({});
        },
        () => {
            const f = root.field();
            root.check("a message that takes an answer has a field", f !== null && f.visible && f.placeholderText === "Reply to Arthur");
            root.check("it says which device it comes from", root.shown("origin") && root.named(root.slot(), "origin").text === "WhatsApp on Pixel 9");
            root.check("no banner has the keyboard by itself", Notifications.replyKey === "" && f !== null && !f.activeFocus);
            // A press on the field, and no default action of the card.
            input.mouseClick(f);
        },
        () => {
            const f = root.field();
            root.check("a press on the field gives it the keyboard", Notifications.replyKey === root.key && f !== null && f.activeFocus);
            root.check("the card stays: its click did not clear it", root.banner() && root.phone.dismissed === 0);
            input.keyClick("O");
            input.keyClick("u");
            input.keyClick(Qt.Key_Escape);
        },
        () => {
            const f = root.field();
            root.check("Escape gives the keyboard back", Notifications.replyKey === "" && f !== null && !f.activeFocus);
            root.check("and keeps the text", f !== null && f.text === "Ou" && Notifications.drafts[root.key] === "Ou");
            // The same draft in the Feed's card, made after it was typed.
            const c = root.card();
            const other = c ? root.named(c, "replyField") : null;
            root.check("the Feed's card has the field too", other !== null);
            // A new message meanwhile: in place.
            root.phone.body = "Tu viens ?\nAlors ?";
        },
        () => {
            const f = root.field();
            root.check("a new message under an open banner changes it in place", f !== null && f.text === "Ou" && Notifications.count === 1);
            // A click on the card goes to the field: it has nothing to open.
            const s = root.slot();
            input.mouseClick(s, s.width / 2, 24);
        },
        () => {
            root.check("a click on the card goes to its field", Notifications.replyKey === root.key && root.field().activeFocus && root.phone.dismissed === 0);
            root.check("after the text typed before", root.field().cursorPosition === 2);
            input.keyClick("i");
            input.keyClick(Qt.Key_Return);
        },
        () => {
            root.check("Return sends the text (" + JSON.stringify(root.phone.answers) + ")", root.phone.answers.length === 1 && root.phone.answers[0] === "Oui");
            root.check("the keyboard goes back at once", Notifications.replyKey === "");
            root.check("Sending… stands in the field's place", root.field() === null && root.shown("sending"));
            Notifications.reply(root.key, "Encore");
            root.check("one answer at a time", root.phone.answers.length === 1);
            // Taken: the sender closes its notification.
            root.phone.closed(NotificationCloseReason.CloseRequested);
        },
        () => {
            root.check("the sender's close takes the card away", !root.banner() && Notifications.count === 0);
            root.check("nothing is kept of it", Notifications.drafts[root.key] === undefined && Notifications.sending[root.key] === undefined);
            root.phone = root.post({body: "Un"});
        },
        () => {
            // The answer that nobody takes: the field comes back with its text.
            Notifications.reply(root.key, "Perdu");
            root.check("sent", root.shown("sending"));
        },
        Tokens.notificationReplyWait + 200,
        () => {
            const f = root.field();
            root.check("nothing heard: the field is back with its text", f !== null && f.text === "Perdu" && !root.shown("sending"));
            Notifications.expireBanner(root.key);
        },
        () => {
            root.check("the banner left, the message stays", !root.banner() && Notifications.count === 1);
            root.second = root.post({appName: "Mail", hasInlineReply: false, resident: false, summary: "News", hints: {}});
        },
        () => {
            root.check("no field without an inline-reply action", root.field() === null && !root.shown("origin"));
            root.check("a click on it is what it was", !Notifications.clickAnswers(root.key));
            // The conversation goes on after its banner has gone.
            root.phone.body = "Un\nDeux";
        },
        () => {
            root.key = Notifications.history[0].key;
            root.check("a new message in a conversation is news", Notifications.history[0].appName === "WhatsApp" && root.banner() && Notifications.count === 2);
            root.check("with the text typed before", root.field() !== null && root.field().text === "Perdu");
            // In the Feed: Tab stops, Escape back to the card, Backspace on an empty field.
            const c = root.card();
            c.rowItem.forceActiveFocus();
            const roles = c.controls().map(x => x.role);
            root.check("the field and its button are Tab stops of the card (" + roles + ")", roles.indexOf("reply") > roles.indexOf("close") && roles.indexOf("send") === roles.indexOf("reply") + 1);
            input.keyClick(Qt.Key_Return);
        },
        () => {
            const c = root.card();
            const f = root.named(c, "replyField");
            root.check("Return on the card goes to its field", f !== null && f.activeFocus && f.text === "Perdu");
            f.clear();
            input.keyClick(Qt.Key_Backspace);
            input.keyClick(Qt.Key_Delete);
            root.check("Backspace in an empty field clears no card", root.card() !== null && Notifications.count === 2);
            input.keyClick(Qt.Key_Return);
            root.check("nothing is sent empty", root.phone.answers.length === 1);
            input.keyClick(Qt.Key_Escape);
        },
        () => {
            const c = root.card();
            root.check("Escape goes back to the card, not out of the Feed", c !== null && c.rowItem.activeFocus && panel.escapes === 0);
            // A sender that does not keep its notification: it goes with the answer.
            root.phone.resident = false;
            Notifications.reply(root.key, "Fini");
            root.check("a sender that lets it go: the card goes with the answer", root.phone.answers.length === 2 && Notifications.count === 1 && !root.banner());
            // What leaves the history by itself is not dismissed; what the person clears is.
            root.phone = root.post({});
            Notifications.setHistory([]);
            Notifications.pruneLive();
            root.check("out of the history: expired, not dismissed", root.phone.expired === 1 && root.phone.dismissed === 0 && root.second.expired === 1);
            root.phone = root.post({});
            Notifications.clear(root.key);
            root.check("cleared by the person: dismissed", root.phone.dismissed === 1 && root.phone.expired === 0);
            root.phone = root.post({});
            Notifications.beginReply(root.key);
            Notifications.dismissBanner(root.key);
            root.check("a banner that goes gives the keyboard back", Notifications.replyKey === "");
        }
    ]

    Timer {
        id: ticker

        interval: 120
        running: true
        repeat: true
        onTriggered: {
            if (!Notifications.historyReady)
                return;
            // The banner of the step before has come in (its slot opens over motion.normal).
            const step = root.steps[root.at++];
            interval = typeof step === "number" ? step : 400;
            if (typeof step === "function")
                step();
            if (root.at < root.steps.length)
                return;
            ticker.stop();
            console.log(root.failures.length === 0 ? "notif-reply: PASS" : "notif-reply: FAIL " + root.failures.join("; "));
            Qt.quit();
        }
    }
}
