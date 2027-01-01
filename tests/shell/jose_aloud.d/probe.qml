pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import Quickshell
import Quickshell.Io
import qs.jose
import qs.search
import qs.services

// José's answers read aloud, on the REAL Jose, her panel and curl, against stand-ins for Ollama and the voice (tests/shell/jose_aloud.sh). Prints "jose-aloud: PASS" or the
// failures.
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
        console.log(failures.length === 0 ? "jose-aloud: PASS" : "jose-aloud: FAIL " + failures.join("; "));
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

    readonly property string config: Quickshell.env("GRASSFIELD_CONFIG_HOME") + "/grassfield.json"

    Process {
        id: sh
    }

    function set(json: string, ready: var, then: var): void {
        sh.command = ["sh", "-c", "printf '%s' \"$2\" >\"$1\"", "sh", root.config, json];
        sh.running = true;
        when("the settings " + json, ready, then);
    }

    function ask(text: string): void {
        named("joseField").text = text;
        Jose.placeSince = 0;
        Jose.submit();
    }

    function buttons(): string {
        return Jose.last.actions.map(a => a.id).join(" ");
    }

    // The whole answers, for which she nods (Q-192).
    property int whole: 0

    Connections {
        target: Jose
        function onAnswered() {
            root.whole++;
        }
    }

    Component.onCompleted: when("the settings", () => Settings.loaded, () => {
        Jose.toggle();
        when("the model", () => Jose.able && root.panel !== null, () => {
            ask("aloud, off");
            when("the answer", () => Jose.last !== null && Jose.last.state === "done", () => {
                check("nothing is read as shipped", !Jose.speaking && buttons() === "copy");
                check("a whole answer: she nods", root.whole === 1 && named("josePortrait").gesture === "nodding");
                ask("aloud, off");
                check("she looks while it is awaited", named("josePortrait").doing === "waiting");
                Jose.stop();
                when("the stop", () => !Jose.waiting, () => {
                    check("one that was stopped is not a whole answer", root.whole === 1 && named("josePortrait").doing === "");
                    set('{"version": 1, "jose": {"readAloud": true}}', () => Settings.joseReadAloud, on);
                });
            });
        });
    })

    function on(): void {
        check("an answer that is there already is not read", !Jose.speaking);
        ask("aloud, whole");
        check("nor one that is not there yet", !Jose.speaking);
        when("the voice", () => Jose.speaking, () => {
            check("the answer is whole", Jose.last.state === "done" && Jose.last.text.indexOf("winter") > 0);
            check("its first button stops it: " + buttons(), buttons() === "quiet copy" && Jose.last.actions[0].text === "Stop Reading");
            when("its end", () => !Jose.speaking, () => {
                check("the button went with it", buttons() === "copy" && Jose.note === "");
                panel.enter();
                check("a Return that was for it does not press the one that takes its place", Jose.copiedBy === "" && !Jose.copied);
                ask("aloud, stopped");
                when("the voice again", () => Jose.speaking, () => after(150, stopped));
            });
        });
    }

    function stopped(): void {
        panel.Keys.escapePressed({accepted: false});
        check("Escape stops the voice, at once, and leaves the panel", !Jose.speaking && Jose.open && buttons() === "copy");
        after(900, () => {
            check("for good", !Jose.speaking);
            ask("What is a lake");
            when("a French answer", () => Jose.speaking, () => after(150, () => {
                ask("aloud, after");
                check("another question stops it", !Jose.speaking);
                when("the next answer", () => Jose.speaking, () => after(150, () => {
                    Popups.close();
                    check("folded, it goes on", Jose.speaking && !Jose.open);
                    SessionState.locked = true;
                    check("the lock stops it", !Jose.speaking);
                    SessionState.locked = false;
                    after(500, reopened);
                }));
            }));
        });
    }

    function reopened(): void {
        Jose.toggle();
        when("the panel", () => root.panel !== null && Jose.able, () => {
            ask("aloud, cleared");
            when("the voice", () => Jose.speaking, () => after(150, () => {
                Jose.clear();
                check("a new conversation stops it", !Jose.speaking && Jose.last === null);
                after(500, silent);
            }));
        });
    }

    function silent(): void {
        set('{"version": 1, "jose": {"readAloud": true}, "accessibility": {"screenReader": true}}', () => Settings.screenReader, () => {
            ask("aloud, beside the screen reader");
            when("the answer", () => Jose.last !== null && Jose.last.state === "done", () => {
                check("the screen reader says it, not José", !Jose.speaking);
                sh.command = ["sh", "-c", "touch \"$SPOKEN.broken\""];
                sh.running = true;
                when("no voice", () => !sh.running, () => set('{"version": 1, "jose": {"readAloud": true}}', () => !Settings.screenReader, broken));
            });
        });
    }

    function broken(): void {
        ask("aloud, no voice");
        when("the failure", () => Jose.note !== "", () => {
            check("it is said, and the answer stays: " + Jose.note, Jose.note.indexOf("could not be read aloud") > 0 && Jose.last.state === "done" && buttons() === "copy");
            finish();
        });
    }
}
