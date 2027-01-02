pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import Quickshell
import qs.jose
import qs.notifications
import qs.platform
import qs.search
import qs.services

// José by the Dock on the REAL Jose, Rise.qml and banners, against the stand-ins of tests/shell/jose_rise.sh. Prints "jose-rise: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var until: null
    property string waited: ""
    property int ticks: 0
    readonly property Rise rise: loader.item as Rise
    readonly property string shots: Quickshell.env("JOSE_SHOTS")
    property int at: 0
    // Built the first time she rises, and kept (shell.qml).
    property bool used: false

    function check(name: string, ok: bool): void {
        if (!ok)
            failures.push(name);
    }

    function when(name: string, cond: var, then: var): void {
        waited = name;
        until = {cond: cond, then: then};
        ticks = 0;
    }

    function after(ms: int, then: var): void {
        const from = Date.now();
        when(ms + " ms", () => Date.now() - from >= ms, then);
    }

    function finish(): void {
        console.log(failures.length === 0 ? "jose-rise: PASS" : "jose-rise: FAIL " + failures.join("; "));
        Qt.exit(failures.length === 0 ? 0 : 1);
    }

    Timer {
        interval: 10
        repeat: true
        running: true
        onTriggered: {
            const u = root.until ?? {cond: () => false};
            if (++root.ticks > 800) {
                root.until = null;
                root.check("waited in vain for " + root.waited, false);
                root.finish();
            } else if (u.cond()) {
                root.until = null;
                try {
                    u.then();
                } catch (e) {
                    root.check(root.waited + ": " + e, false);
                    root.finish();
                }
            }
        }
    }

    Connections {
        target: Jose

        function onRisesChanged(): void {
            root.used = true;
        }
    }

    Binding {
        target: Appearance
        property: "dark"
        value: Settings.dark
    }
    Binding {
        target: Appearance
        property: "reduceTransparency"
        value: Settings.reduceTransparency
    }
    Binding {
        target: Appearance
        property: "reduceMotion"
        value: Settings.reduceMotion
    }
    Binding {
        target: Appearance
        property: "increaseContrast"
        value: Settings.increaseContrast
    }
    Binding {
        target: Appearance
        property: "textScale"
        value: Settings.textSize
    }

    FloatingWindow {
        implicitWidth: 1366
        implicitHeight: 768
        color: Appearance.colors.windowBackground

        Rectangle {
            id: stage
            anchors.fill: parent
            color: Appearance.dark ? Tokens.colorBrand.slate : Tokens.colorBrand.sage

            // Where the Dock is.
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height - loader.base
                width: 620
                height: loader.base - Tokens.spacingSm
                radius: Tokens.radiusDock
                color: Appearance.colors.windowBackground
            }

            Loader {
                id: loader
                readonly property real base: 76
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height - height
                active: root.used
                focus: true
                sourceComponent: Rise {
                    base: loader.base
                }
            }

            BannerStack {
                anchors.right: parent.right
                width: Tokens.notificationBannerWidth + 2 * Tokens.spacingXl
                height: parent.height
                screenWidth: stage.width
            }
        }

        Loader {
            active: Jose.open
            sourceComponent: JosePanel {}
        }

        TestCase {
            id: typist
            when: false
        }
    }

    function named(name: string): var {
        const items = root.rise !== null ? [root.rise] : [];
        while (items.length > 0) {
            const item = items.pop();
            if (item.objectName === name)
                return item;
            for (const c of item.children)
                items.push(c);
        }
        return null;
    }

    function shown(name: string): bool {
        const item = named(name);
        return item !== null && item.visible;
    }

    // A picture, then what comes after.
    function shoot(name: string, then: var): void {
        if (shots === "") {
            then();
            return;
        }
        let done = false;
        after(Tokens.motionSlow, () => {
            stage.grabToImage(result => {
                result.saveToFile(shots + "/" + at++ + "-" + name + ".png");
                done = true;
            }, Qt.size(stage.width * 2, stage.height * 2));
            when("the picture", () => done, then);
        });
    }

    Component.onCompleted: when("the settings", () => Settings.loaded, () => {
        Models.look();
        when("the model", () => Models.takes("typed", ""), byTap);
    })

    function byTap(): void {
        Jose.press();
        check("where a key can be held, nothing shows before it is let go", !Jose.open && !Jose.rises);
        Jose.release();
        when("her panel, which is what a tap does", () => Jose.open, () => {
            check("without her by the Dock", !Jose.rises);
            Popups.close();
            hold(listens);
        });
    }

    // Her key held until she listens.
    function hold(then: var): void {
        Jose.press();
        // (she comes one turn after she is built: on a busy computer the microphone can be open before)
        when("the microphone", () => Jose.voice.phase === "listening" && (root.rise?.up ?? false), then);
    }

    // What the dictation tool writes, in one go.
    function say(words: string, then: var): void {
        Jose.release();
        // (the tool takes a moment to start: what it writes comes after its stop)
        after(500, () => {
            named("riseField").editor.insert(0, words);
            Qt.callLater(then);
        });
    }

    function listens(): void {
        check("held, she rises by the Dock, without her panel", Jose.rises && !Jose.open && Popups.kind === "");
        check("she listens, in words, with the hills", named("riseField").placeholderText !== "" && named("riseHills").up && named("riseField").activeFocus);
        shoot("listens", () => say("Set a timer for 6 minutes.", timer));
    }

    function timer(): void {
        when("what a rule read", () => Jose.riseDone, () => {
            check("it is done as soon as the words are there: " + JSON.stringify(Jose.last.card), Jose.riseAnswered && Jose.last.known && Jose.last.card.type === "timer" && Countdowns.items.length === 1);
            check("and answered there, with its Undo", shown("riseAnswer") && shown("rise_undo") && !Jose.open && !shown("riseField"));
            check("nothing waits in the menu bar: " + Jose.phase, Jose.phase === "" && Jose.draft === "");
            shoot("timer", () => after(Tokens.panelAlertArmMs, () => {
                named("rise_undo").clicked();
                check("a press takes it back", Countdowns.items.length === 0 && !shown("rise_undo"));
                root.rise.stayMs = 200;
                when("her to go", () => !Jose.rises && !root.rise.present, () => hold(unread));
            }));
        });
    }

    // Not for a rule: it waits for Return.
    function unread(): void {
        say("What is a lake", () => {
            when("the words to be read", () => Jose.riseHeard, () => {
                check("nothing is asked before Return", !Jose.riseDone && Jose.last.asked !== "What is a lake" && shown("riseAsks"));
                named("riseField").accepted();
                check("the Return the tool ends with sends nothing", Jose.rises && !Jose.open);
                shoot("asks", () => after(Tokens.panelAlertArmMs + 50, () => {
                    named("riseField").accepted();
                    check("the person's own goes on in her panel", Jose.open && !Jose.rises && Jose.last.asked === "What is a lake" && Jose.last.state === "waiting");
                    when("its answer", () => !Jose.waiting, () => {
                        check("the answer is there: " + Jose.last.text, Jose.last.state === "done" && Jose.noteKey === "");
                        Popups.close();
                        hold(escapes);
                    });
                }));
            });
        });
    }

    function escapes(): void {
        Jose.release();
        named("riseField").editor.insert(0, "S");
        typist.keyClick(Qt.Key_Escape);
        check("Escape takes her and the words away", !Jose.rises && Jose.draft === "" && Jose.voice.phase !== "listening");
        // What the tool still writes, and its Return, reach neither the window behind nor her panel.
        check("the keyboard is kept until the tool has ended", Jose.riseHolds && Jose.riseGuards && FocusReturn.anyOpen() && root.rise.present);
        for (const key of ["r", "m", Qt.Key_Return])
            typist.keyClick(key);
        check("and its words are nobody's: " + Jose.draft, Jose.draft === "" && named("riseField").text === "");
        when("the microphone to be closed", () => Jose.voice.phase === "", () => when("the keyboard to go back", () => !Jose.riseHolds, () => {
            check("to the window", !FocusReturn.anyOpen());
            hold(elsewhere);
        }));
    }

    // A press anywhere else; once more, and the keyboard is the window's whatever the tool does.
    function elsewhere(): void {
        const ground = loader;
        typist.mouseClick(ground, 4, 4);
        check("a press elsewhere sends her away", !Jose.rises && Jose.riseHolds);
        Jose.release();
        typist.mouseClick(ground, 4, 4);
        check("once more, and the keyboard goes back at once", !Jose.riseHolds && !FocusReturn.anyOpen());
        when("the microphone to be closed", () => Jose.voice.phase === "", () => hold(() => {
            // On another display: her surface gets it, far outside of it.
            typist.mouseClick(ground, -900, 4);
            check("a press on another display sends her away", !Jose.rises);
            Jose.release();
            when("the keyboard to go back", () => Jose.voice.phase === "" && !Jose.riseHolds, () => {
                toolSays("transcribing");
                after(300, () => hold(stuck));
            });
        }));
    }

    function toolSays(state: string): void {
        Quickshell.execDetached(["sh", "-c", "mkdir -p \"$XDG_RUNTIME_DIR/voxtype\" && printf %s \"$1\" >\"$XDG_RUNTIME_DIR/voxtype/state\"", "-", state]);
    }

    // The tool stopped as it wrote, and its file says for ever that it writes: the keyboard goes back all the same.
    function stuck(): void {
        Jose.release();
        Jose.riseGuardMost = 1500;
        typist.keyClick(Qt.Key_Escape);
        check("the keyboard is kept for what the tool writes", !Jose.rises && Jose.riseGuards);
        const from = Date.now();
        after(700, () => {
            check("and it is no shorter than the tool has to write", Jose.riseGuards);
            when("the keyboard to go back from a tool that never ends", () => !Jose.riseHolds && !FocusReturn.anyOpen(), () => {
                check("in time: " + (Date.now() - from), Date.now() - from < 4000);
                Jose.riseGuardMost = Tokens.joseVoiceWriteMs;
                toolSays("idle");
                when("the microphone to be closed", () => Jose.voice.phase === "", () => after(500, () => hold(idle)));
            });
        });
    }

    // Nobody presses Return: she does not stay with the keyboard.
    function idle(): void {
        say("What is a pond", () => when("the words to be read", () => Jose.riseHeard, () => {
            typist.mouseClick(named("riseBubble"), 4, 4);
            check("a press on her words is not one elsewhere", Jose.rises);
            Jose.riseIdleMs = 300;
            when("her to go", () => !Jose.rises && !Jose.riseHolds, () => {
                check("and the words wait in her panel: " + Jose.draft, Jose.draft === "What is a pond");
                Jose.draft = "";
                Jose.riseIdleMs = Tokens.joseRiseIdleMs;
                hold(silent);
            });
        }));
    }

    function silent(): void {
        Jose.voice.writeMs = 600;
        Jose.release();
        when("nothing to be heard", () => Jose.riseDone, () => {
            check("it is said: " + named("riseNothing").text, !Jose.riseAnswered && shown("riseNothing") && !shown("riseMore"));
            // Held again while she is there.
            hold(() => {
                check("she listens again where she stands", !Jose.riseDone && shown("riseField") && named("riseField").text === "");
                SessionState.sheetOpen = true;
                check("a password sheet sends her away", !Jose.rises && Jose.voice.phase !== "listening");
                SessionState.sheetOpen = false;
                Jose.release();
                when("the microphone to be closed", () => Jose.voice.phase === "", () => hold(tapped));
            });
        });
    }

    // A tap while her answer stands there: her panel, with it.
    function tapped(): void {
        say("What is 12 times 12?", () => when("the sum", () => Jose.riseDone, () => {
            check("the sum: " + Jose.last.lead + Jose.last.text, (Jose.last.lead + Jose.last.text).includes("144"));
            Jose.press();
            Jose.release();
            check("a tap opens her panel with it", Jose.open && !Jose.rises && Jose.last.known);
            folds();
        }));
    }

    function banner(): var {
        return Notifications.entryFor(Jose.noteKey);
    }

    // What was asked shows itself: the panel folds, and a note has the Undo.
    function folds(): void {
        Jose.draft = "set a timer for 20 minutes and remind me tomorrow at 9 to call Awa";
        Jose.submit();
        check("two things were done", Jose.last.known && Countdowns.items.length === 2);
        Settings.setCalmOn(true);
        when("Calm", () => Notifications.calm, () => {
            Jose.fold();
            const note = banner();
            check("a note says it, even under Calm: " + JSON.stringify(note), !Jose.open && note !== null && note.appName === "José" && note.actions.length === 1 && Notifications.isJoses(note.key) && Notifications.bannerCount === 1);
            shoot("note", () => {
                Notifications.invokeAction(Jose.noteKey, "go");
                check("its button takes them back: " + JSON.stringify(banner()), Countdowns.items.length === 0 && banner() !== null && banner().actions.length === 0 && !Jose.open);
                const key = Jose.noteKey;
                Notifications.expireBanner(key);
                after(50, () => {
                    check("and she leaves nothing in the Feed", Notifications.entryFor(key) === null && Jose.noteKey === "");
                    const other = Notifications.addInternal("Hello", "", 1, [], "José");
                    check("a note is hers because she wrote it, not by its name", Notifications.entryFor(other).appName === "José" && !Notifications.isJoses(other));
                    Notifications.clear(other);
                    behind(true);
                });
            });
        });
    }

    // An answer that came after a while in a folded panel.
    function behind(calm: bool): void {
        Jose.show();
        Jose.placeSince = 0;
        Jose.draft = calm ? "What is a lake" : "What is a river";
        if (calm) {
            // Already asked once: only the note is looked at here.
            Jose.last = Object.assign({}, Jose.last, {state: "waiting", began: Date.now() - Tokens.joseAnnounceMs});
            Popups.close();
            Jose.patch({state: "done"});
            check("under Calm the menu bar alone says it", Jose.noteKey === "" && Jose.phase === "ready");
            Jose.draft = "";
            Settings.setCalmOn(false);
            when("no Calm", () => !Notifications.calm, () => behind(false));
            return;
        }
        Jose.submit();
        check("it is asked", Jose.waiting);
        Jose.last = Object.assign({}, Jose.last, {began: Date.now() - Tokens.joseAnnounceMs});
        Popups.close();
        when("the answer", () => !Jose.waiting, () => {
            check("a note says it is ready: " + JSON.stringify(banner()), banner() !== null && banner().body === "What is a river" && Jose.phase === "ready");
            shoot("ready", () => {
                Notifications.activateDefault(Jose.noteKey);
                check("a click on it opens her panel", Jose.open && Jose.phase === "");
                finish();
            });
        });
    }
}
