pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import Quickshell
import qs.jose
import qs.notifications
import qs.services

// A message José prepares, in her REAL panel, against a stand-in for the service of the phones (tests/shell/jose_letter.sh). Prints "jose-letter: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var until: null
    property string waited: ""
    property int ticks: 0
    readonly property string shots: Quickshell.env("JOSE_SHOTS")
    property int at: 0
    readonly property var card: Jose.last?.card ?? null
    readonly property var entry: Letter.all[root.card?.id ?? 0] ?? null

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
        console.log(failures.length === 0 ? "jose-letter: PASS" : "jose-letter: FAIL " + failures.join("; "));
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
        implicitWidth: 800
        implicitHeight: 768

        Rectangle {
            id: stage
            width: Tokens.josePanelWidth + 2 * Tokens.spacingLg
            height: (panel.item as Item)?.height + 2 * Tokens.spacingLg
            color: Appearance.dark ? Tokens.colorBrand.slate : Tokens.colorBrand.sage

            Loader {
                id: panel
                x: Tokens.spacingLg
                y: Tokens.spacingLg
                active: Jose.open
                sourceComponent: JosePanel {}
            }
        }

        TestCase {
            id: typist
            when: false
        }
    }

    function named(name: string): var {
        const items = panel.item !== null ? [panel.item] : [];
        while (items.length > 0) {
            const item = items.pop();
            if (item.objectName === name && item.visible)
                return item;
            for (const c of item.children)
                items.push(c);
        }
        return null;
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

    function say(sentence: string): void {
        Jose.draft = sentence;
        Jose.submit();
    }

    function press(name: string): void {
        named(name).clicked();
    }

    Component.onCompleted: when("the service", () => Settings.loaded && Connect.connected, one)

    // One person goes with the name: the message is there to read, and nothing is sent by itself.
    function one(): void {
        Jose.show();
        say("text Amina that I'm running late");
        when("the message", () => root.card !== null, () => {
            check("to whom, with the number, and the words: " + JSON.stringify([root.card, root.entry]), root.card.type === "message" && root.card.name === "Amina Njoya" && root.card.number === "699 12 34 56" && root.entry.text === "I'm running late" && root.entry.phase === "draft"
                && Jose.last.lead === "A message to Amina Njoya");
            check("no button of hers sends it: " + JSON.stringify(Jose.last.actions), Jose.last.actions.length === 0);
            press("joseLetterSend");
            check("a press that was on its way is not for it", root.entry.phase === "draft");
            after(Tokens.panelAlertArmMs + 50, () => shoot("draft", change));
        });
    }

    // Return in her field, Return in the message and Return on the button send nothing.
    function change(): void {
        Jose.submit();
        Jose.run("send");
        const field = named("joseLetterText"), send = named("joseLetterSend");
        field.focusField(Qt.OtherFocusReason);
        field.editor.cursorPosition = field.text.length;
        typist.keyClick(Qt.Key_Return);
        typist.keyClick(Qt.Key_Return, Qt.ControlModifier);
        typist.keyClick("a");
        check("Return adds a line: " + JSON.stringify(root.entry.text), /^I'm running late\n+a$/.test(root.entry.text));
        send.forceActiveFocus(Qt.TabFocusReason);
        typist.keyClick(Qt.Key_Return);
        typist.keyClick(Qt.Key_Enter);
        check("and sends nothing, on the button either", root.entry.phase === "draft");
        field.editor.text = "Ten minutes late";
        check("what is typed is the message", root.entry.text === "Ten minutes late");
        field.editor.text = "  ";
        check("without a word there is nothing to send", !send.enabled);
        field.editor.text = "Ten minutes late";
        // Words that a dictation types, a Space among them, where the button has the keyboard.
        send.forceActiveFocus(Qt.TabFocusReason);
        for (const key of ["o", "n", Qt.Key_Space, "m", "y", Qt.Key_Space])
            typist.keyClick(key);
        check("the spaces of a sentence press nothing", root.entry.phase === "draft");
        spoken(field, send);
    }

    // The microphone: the keyboard is in her field, and the button does not answer.
    function spoken(field: var, send: var): void {
        Jose.voice.phase = "listening";
        check("no button has the keyboard while she listens", named("joseField").fieldFocused && !send.activate());
        Jose.voice.phase = "writing";
        send.forceActiveFocus(Qt.TabFocusReason);
        typist.keyClick(Qt.Key_Space);
        check("nor is it pressed while the words are written", root.entry.phase === "draft" && !send.activate());
        Jose.voice.phase = "";
        field.focusField(Qt.OtherFocusReason);
        Jose.voice.phase = "listening";
        check("the text of the message keeps the keyboard it had", field.fieldFocused);
        Jose.voice.phase = "";
        moved(field, send);
    }

    // What is under the pointer has just changed: a press was for something else.
    function moved(field: var, send: var): void {
        Letter.moved();
        send.clicked();
        check("a press as the conversation moves is not for it", root.entry.phase === "draft");
        after(Tokens.panelAlertArmMs + 50, () => {
            SessionState.sheetOpen = true;
            send.clicked();
            SessionState.sheetOpen = false;
            check("nor one under the sheet of a password", root.entry.phase === "draft");
            send.forceActiveFocus(Qt.TabFocusReason);
            typist.keyClick(Qt.Key_Space);
            check("Space presses the button that has the keyboard, as any other", root.entry.phase !== "draft");
            when("the phone", () => root.entry.phase === "given", () => {
                check("it is said, without more than is known: " + named("joseLetterTold")?.text, named("joseLetterTold").text === "On its way to “Pixel”. Messages shows it once the phone has sent it." && named("joseLetterSend") === null
                    && named("joseLetterText") === null);
                shoot("sent", many);
            });
        });
    }

    // Several go with the name: the person says who.
    function many(): void {
        say("write to Kofi that the meeting is at noon");
        when("who", () => root.card?.type === "rows", () => {
            check("two ways to write to one name: " + JSON.stringify(root.card.rows.map(r => r.detail)), root.card.rows.length === 2 && root.card.rows[1].detail === "kofi@example.org, by “iPhone”" && Jose.last.lead === "Who is it for?");
            after(Tokens.panelAlertArmMs + 50, () => shoot("who", () => {
                Jose.run("write:1");
                check("the second", root.card.type === "message" && root.entry.to.device === "AA:BB:CC:DD:EE:10");
                root.named("joseLetterText").editor.text = "silent";
                after(Tokens.panelAlertArmMs + 50, unsure);
            }));
        });
    }

    function unsure(): void {
        press("joseLetterSend");
        when("no word of the phone", () => root.entry.phase === "failed", () => after(Tokens.motionSlow, () => {
            check("it is said that it is not known, and where to look: " + named("joseLetterTold")?.text, /Look in Messages/.test(named("joseLetterTold").text) && named("joseLetterSend") !== null);
            after(Tokens.panelAlertArmMs + 50, () => shoot("failed", () => {
                named("joseLetterText").editor.text = "gone";
                press("joseLetterSend");
                when("the phone is gone", () => root.entry.phase === "unknown", () => {
                    check("and that one was not sent", /Nothing was sent/.test(named("joseLetterTold").text));
                    press("joseLetterDrop");
                    check("let go: nothing of it stays", root.entry.phase === "dropped" && root.entry.text === "");
                    none();
                });
            }));
        }));
    }

    // Nobody, no phone; to somebody without a word; the one before it goes on.
    function none(): void {
        say("text Zoe that it rains");
        when("nobody", () => Jose.last.state === "done" && Jose.last.lead === "Nobody has this name", () => {
            say("text Nobody that it rains");
            when("no phone", () => Jose.last.state === "done" && Jose.last.lead === "No phone sends messages from here", () => {
                check("with where to connect one", Jose.last.actions[0].id === "settings:connect");
                say("write to Amina");
                when("an empty message", () => root.card?.type === "message", () => after(Tokens.motionSlow, () => {
                    const talk = named("joseTalk");
                    check("the last card is whole in view (" + [talk.contentY, talk.contentHeight - talk.height] + ")", talk.contentHeight > talk.height && talk.atYEnd);
                    check("the keyboard is in it", root.entry.text === "" && named("joseLetterText").fieldFocused && !named("joseLetterSend").enabled);
                    shoot("empty", () => {
                        Jose.clear();
                        check("a new conversation forgets them", Object.keys(Letter.all).length === 0);
                        names();
                    });
                }));
            });
        });
    }

    // A name that holds a mark of the sentences' own, and more people than are shown.
    function names(): void {
        say("text Nia that it rains");
        when("the two", () => root.card?.type === "rows", () => {
            check("each with its number and its phone: " + JSON.stringify(root.card.rows.map(r => [r.title, r.detail])), root.card.rows[0].title === "Nia %2" && root.card.rows[0].detail === "699000009, by “Pixel”" && Jose.last.text === "");
            after(Tokens.panelAlertArmMs + 50, () => {
                Jose.run("write:0");
                check("the button says to whom: " + named("joseLetterSend").Accessible.description, named("joseLetterSend").Accessible.description === "To Nia %2, by “Pixel”");
                say("text Oumar that it rains");
                when("the first five", () => Jose.last.lead === "Who is it for?" && root.card.rows.length === 5, () => {
                    check("and that there are more: " + Jose.last.text, /More people have this name/.test(Jose.last.text));
                    unseen();
                });
            });
        });
    }

    // One that did not leave is said, whatever became of her panel and of the conversation.
    function unseen(): void {
        say("text Kofi that it is slow");
        when("who", () => Jose.last.asked.endsWith("slow") && root.card?.type === "rows", () => after(Tokens.panelAlertArmMs + 50, () => {
            Jose.run("write:1");
            after(Tokens.panelAlertArmMs + 50, () => {
                press("joseLetterSend");
                Jose.clear();
                check("what is on its way is not forgotten", Object.values(Letter.all).map(l => l.phase).join() === "sending");
                when("its end", () => Object.keys(Letter.all).length === 0, () => {
                    const note = Notifications.history.find(n => n.summary === "Your message to Kofi");
                    check("it is said in a note: " + JSON.stringify(note ?? null), /did not say that it took it/.test(note?.body ?? ""));
                    elsewhere();
                });
            });
        }));
    }

    // From Search and from her key: in her panel, where it can be read.
    function elsewhere(): void {
        Popups.close();
        check("not answered in Search", !Jose.answerHere("text Amina that I am here", "", "") && Jose.last === null);
        Jose.receive("text Amina that I am here", "", false, "", true);
        when("the message from Search", () => root.card?.type === "message", () => {
            check("her panel opened with it", Jose.open && root.entry.text === "I am here" && root.entry.phase === "draft");
            finish();
        });
    }
}
