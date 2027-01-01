pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import Quickshell
import Quickshell.Io
import qs.jose
import qs.search
import qs.services

// José's key on the REAL Jose, her panel, copied-text.sh and curl, against stand-ins for Ollama, wl-paste and the dictation tool (tests/shell/jose_key.sh). Prints
// "jose-key: PASS" or the failures.
ShellRoot {
    id: root

    property var failures: []
    property var until: null
    property string waited: ""
    property int ticks: 0
    readonly property JosePanel panel: loader.item as JosePanel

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
        console.log(failures.length === 0 ? "jose-key: PASS" : "jose-key: FAIL " + failures.join("; "));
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
                u.then();
            }
        }
    }

    FloatingWindow {
        implicitWidth: 1366
        implicitHeight: 768

        Loader {
            id: loader
            active: Jose.open
            focus: true
            sourceComponent: JosePanel {}
        }
    }

    function shown(name: string): bool {
        const item = named(name);
        return item !== null && item.visible;
    }

    function named(name: string): var {
        const items = [root.panel];
        while (items.length > 0) {
            const item = items.pop();
            if (item.objectName === name)
                return item;
            for (const c of item.children)
                items.push(c);
        }
        return null;
    }

    readonly property string clip: Quickshell.env("GF_CLIP")

    Process {
        id: sh
    }

    function shell(command: string, then: var): void {
        sh.command = ["sh", "-c", command, "sh", root.clip];
        sh.running = true;
        when(command, () => !sh.running, then);
    }

    function select(text: string, types: string, then: var): void {
        sh.command = ["sh", "-c", "printf '%s' \"$2\" >\"$1/text\"; printf '%s' \"$3\" >\"$1/types\"", "sh", root.clip, text, types];
        sh.running = true;
        when("the selection", () => !sh.running, then);
    }

    readonly property string plain: "text/plain;charset=utf-8\ntext/plain"
    readonly property string poem: "A lake is still water.\nIt has land around it."

    function tap(): void {
        Jose.press();
        Jose.release();
    }

    Component.onCompleted: when("the settings", () => Settings.loaded, () => select(root.poem, root.plain, tapped))

    function tapped(): void {
        Jose.press();
        check("the panel is there as the key goes down", Jose.open);
        Jose.release();
        check("a tap leaves it open", Jose.open);
        when("the selected text", () => Jose.given !== null, () => {
            // No window here, so no app: it may be a memo or a message, and goes to this computer alone until its app is known.
            check("of an app that is not known, it stays here: " + Jose.given.kind, Jose.given.kind === "own");
            Jose.frontAppId = "org.mozilla.firefox";
            check("it stands beside the question: " + JSON.stringify(Jose.given), Jose.given.text === root.poem && Jose.given.words === 10 && Jose.given.kind === "given" && Jose.offered === null);
            check("with its words in the panel", named("joseGiven").visible);
            named("joseField").erasedEmpty();
            check("one key takes it away", Jose.given === null);
            tap();
            check("a second tap folds the panel", !Jose.open);
            tap();
            when("the same selection", () => Jose.offered !== null, again);
        });
    }

    function again(): void {
        check("what was selected the last time is offered, not taken", Jose.given === null && shown("joseOffered") && named("joseOffered").text === "Use the Selected Text (10 words)");
        named("joseOffered").clicked();
        check("until the person takes it", Jose.given !== null && Jose.given.text === root.poem && !shown("joseOffered"));
        when("the model", () => Jose.able, () => {
            named("joseField").text = "make it shorter";
            check("beside a text the answer comes first, the actions second", !Jose.actsFirst && !shown("joseAsk"));
            Jose.placeSince = 0;
            Jose.submit();
            when("the answer", () => Jose.last !== null && Jose.last.state !== "waiting", () => {
                check("asked with its text: " + JSON.stringify(Jose.last), Jose.last.state === "done" && Jose.last.given.words === 10 && Jose.given === null);
                Popups.close();
                select("hunter2", root.plain + "\nx-kde-passwordManagerHint", secret);
            });
        });
    }

    function secret(): void {
        tap();
        when("what is said of a password", () => Jose.note !== "", () => {
            check("a password is not read: " + Jose.note, Jose.given === null && Jose.offered === null && Jose.note.indexOf("marked as a password") > 0);
            Popups.close();
            select("", "", held);
        });
    }

    // Dictation is off as shipped.
    function held(): void {
        Jose.press();
        after(Tokens.joseHoldMs + 60, () => {
            check("without Dictation a long press opens no microphone, and says why: " + named("joseVoice").text, Jose.voice.phase === "" && named("joseVoice").text.indexOf("turn on Dictation") > 0);
            Jose.release();
            check("and is no tap", Jose.open);
            Popups.close();
            shell("printf '{\"version\": 1, \"jose\": {\"atText\": false}, \"keyboard\": {\"dictation\": true}}' >\"$GRASSFIELD_CONFIG_HOME/grassfield.json\"; ls \"$1/dictation\" 2>/dev/null && touch \"$1/early\"; :", () =>
                when("the setting", () => Settings.keyboardDictation, speaking));
        });
    }

    // In her panel, open already; from elsewhere she rises by the Dock (tests/shell/jose_rise.sh).
    function holds(): void {
        Jose.show();
        Jose.press();
    }

    function speaking(): void {
        holds();
        check("the microphone waits for a long press", Jose.voice.phase === "");
        when("the microphone", () => Jose.voice.phase !== "", () => {
            check("listening, in words, with the hills: " + named("joseField").placeholderText, Jose.voice.phase === "listening" && named("joseHills").up && named("joseField").placeholderText === "Listening…");
            check("she listens", named("josePortrait").doing === "listening");
            // Before the tool has started.
            Jose.release();
            check("let go, it writes", Jose.voice.phase === "writing" && named("joseField").placeholderText === "Writing what was said…" && Jose.open);
            check("and listens no more", named("josePortrait").doing === "");
            after(500, () => {
                const field = named("joseField");
                field.editor.insert(0, "What is a lake");
                check("the words are in the field, and it is over", Jose.draft === "What is a lake" && Jose.voice.phase === "" && !shown("joseLine"));
                const asked = Jose.last;
                Jose.placeSince = 0;
                panel.enter();
                check("the Return the tool ends with sends nothing", Jose.last === asked && Jose.draft === "What is a lake");
                after(Tokens.searchDictationRestMs + 50, () => {
                    panel.enter();
                    check("the person's own does", Jose.last !== asked && Jose.last.asked === "What is a lake");
                    when("its answer", () => Jose.last.state !== "waiting", givenUp);
                });
            });
        });
    }

    // Escape while the tool writes: the words are given up, and the panel stays until the tool has ended, or they would go to the window behind.
    function givenUp(): void {
        escaping(false, () => shell("mkdir -p \"$XDG_RUNTIME_DIR/voxtype\" && echo transcribing >\"$XDG_RUNTIME_DIR/voxtype/state\"", () => escaping(true, locked)));
    }

    // `busy`: it says that it gives up, and its own file says that it is still at it.
    function escaping(busy: bool, then: var): void {
        holds();
        when("the microphone", () => Jose.voice.phase === "listening", () => {
            Jose.release();
            check("it writes", Jose.voice.phase === "writing");
            panel.escaped();
            check("Escape does not fold the panel then", Jose.open && Jose.voice.phase === "writing");
            if (!busy) {
                escaped(then);
                return;
            }
            after(900, () => {
                panel.escaped();
                check("nor before the tool has ended: " + Jose.voice.phase, Jose.open && Jose.voice.phase === "writing");
                shell("echo idle >\"$XDG_RUNTIME_DIR/voxtype/state\"", () => escaped(then));
            });
        });
    }

    function escaped(then: var): void {
        when("the end of the tool", () => Jose.voice.phase === "", () => {
            panel.escaped();
            check("the next one does", !Jose.open);
            then();
        });
    }

    // A tool whose start never returns has opened the microphone maybe: it is told to close it.
    function stuck(): void {
        Jose.voice.writeMs = 300;
        shell("rm \"$1/broken\"; touch \"$1/stuck\"", () => {
            holds();
            when("the microphone", () => Jose.voice.phase === "listening", () => {
                Jose.release();
                // Then it returns after all: told once more.
                when("the wait to end", () => Jose.voice.phase === "", () => after(1500, passwords));
            });
        });
    }

    // What is selected in a password manager with the mouse carries no mark: the app is known by its name.
    function passwords(): void {
        Popups.close();
        select("tr0ub4dor", root.plain, () => {
            Jose.readSelected("org.keepassxc.KeePassXC", false);
            after(400, () => {
                check("nothing is read there, and it is said: " + Jose.note, Jose.open && Jose.given === null && Jose.offered === null && Jose.note === "This app holds passwords: the text selected in it is not read.");
                // A text that came before its app was known: let go when that app holds passwords; and folded meanwhile, it is not that of the next app.
                const early = {kind: "own", from: "", text: "tr0ub4dor", name: "Selected text", words: 1, start: "tr0ub4dor"};
                Popups.close();
                Jose.show();
                Jose.given = early;
                Jose.frontAppId = "org.keepassxc.KeePassXC";
                check("what came too early is let go: " + Jose.note, Jose.given === null && Jose.note.startsWith("This app holds passwords"));
                Popups.close();
                Jose.show();
                Jose.given = early;
                Popups.close();
                Jose.show();
                Jose.frontAppId = "org.mozilla.firefox";
                check("nor does it become a text of the next app: " + JSON.stringify(Jose.given), Jose.given !== null && Jose.given.kind === "own");
                Jose.given = null;
                // Over a menu no window is active: the app is known a moment later, and the text is left there.
                Popups.close();
                Jose.note = "";
                Jose.readSelected("", false);
                Jose.frontAppId = "org.keepassxc.KeePassXC";
                when("what was read to come", () => Jose.note !== "", () => {
                    check("nor when it is known late: " + Jose.note, Jose.given === null && Jose.offered === null && Jose.note.startsWith("This app holds passwords"));
                    // The same text, José opened over another app then.
                    Popups.close();
                    Jose.note = "";
                    Jose.readSelected("org.mozilla.firefox", false);
                    when("the same text", () => Jose.note !== "" || Jose.offered !== null, () => {
                        check("nor over another app once it was seen there: " + Jose.note, Jose.given === null && Jose.offered === null && Jose.note.indexOf("marked as a password") > 0);
                        Popups.close();
                        Jose.passed("org.keepassxc.KeePassXC");
                        select("correct horse", root.plain, near);
                    });
                });
            });
        });
    }

    // Selected in a password manager, where José was not opened: nothing says so of the text, but that window was in front since the last reading.
    function near(): void {
        Jose.readSelected("org.mozilla.firefox", false);
        when("a text after a password manager", () => Jose.given !== null || Jose.offered !== null, () => {
            check("it does not go along by itself: " + JSON.stringify(Jose.offered), Jose.given === null && Jose.offered !== null && Jose.offered.kind === "own");
            named("joseOffered").clicked();
            check("taken, it stays on this computer, and the panel says why: " + named("joseGivenNote").text, Jose.given.kind === "own" && Jose.to === ""
                && named("joseGivenNote").text.startsWith("A password manager was in front just before"));
            Jose.given = null;
            Popups.close();
            Jose.readSelected("org.mozilla.firefox", false);
            when("the same text again", () => Jose.offered !== null, () => {
                check("and so it does the next time", Jose.offered.kind === "own");
                Popups.close();
                select("a poem of the web", root.plain, () => {
                    Jose.readSelected("org.mozilla.firefox", false);
                    when("another text", () => Jose.given !== null || Jose.offered !== null, () => {
                        check("the text selected after that one is like any other: " + JSON.stringify(Jose.given), Jose.given !== null && Jose.given.kind === "given");
                        finish();
                    });
                });
            });
        });
    }

    function locked(): void {
        holds();
        when("the microphone", () => Jose.voice.phase === "listening", () => {
            Popups.close();
            check("folding the panel closes the microphone", Jose.voice.phase !== "listening");
            Jose.release();
            after(700, () => {
                check("and nothing is to be written", Jose.voice.phase === "");
                written();
            });
        });
    }

    // Nor what the tool is still writing when the field goes.
    function written(): void {
        holds();
        when("the microphone", () => Jose.voice.phase === "listening", () => after(500, () => {
            Jose.release();
            check("let go, it writes", Jose.voice.phase === "writing");
            after(200, () => {
                Popups.close();
                after(200, () => {
                    check("folded, it does not write any more", Jose.voice.phase === "");
                    sheet();
                });
            });
        }));
    }

    // A password sheet takes the keyboard: what was said does not go there.
    function sheet(): void {
        holds();
        when("the microphone", () => Jose.voice.phase === "listening", () => {
            SessionState.sheetOpen = true;
            check("a password sheet closes the microphone", Jose.voice.phase !== "listening");
            Jose.release();
            SessionState.sheetOpen = false;
            Popups.close();
            after(700, () => {
                check("and nothing is to be written there", Jose.voice.phase === "");
                shell("touch \"$1/broken\"", () => {
                    holds();
                    when("a tool that does not start", () => Jose.voice.why !== "", () => {
                        check("a failure is said: " + named("joseVoice").text, Jose.voice.phase === "" && named("joseVoice").text.startsWith("The dictation tool did not start."));
                        Jose.release();
                        after(200, stuck);
                    });
                });
            });
        });
    }
}
