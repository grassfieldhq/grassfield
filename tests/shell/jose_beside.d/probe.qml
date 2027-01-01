pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import Quickshell
import Quickshell.Io
import qs.jose
import qs.lib
import qs.search
import qs.services

// José beside a selected text on the REAL Jose, Beside.qml, copied-text.sh and curl, against stand-ins for Ollama, wl-paste, wl-copy and hyprctl (tests/shell/jose_beside.sh). Prints "jose-beside: PASS"
// or the failures. JOSE_SHOTS=DIR writes pictures of what she shows, in the appearance of the settings.
ShellRoot {
    id: root

    property var failures: []
    property var until: null
    property string waited: ""
    property int ticks: 0
    property int at: 0
    readonly property string shots: Quickshell.env("JOSE_SHOTS") ?? ""
    readonly property string clip: Quickshell.env("GF_CLIP")
    readonly property Beside capsule: loader.item as Beside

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
        console.log(failures.length === 0 ? "jose-beside: PASS" : "jose-beside: FAIL " + failures.join("; "));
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
        implicitWidth: 1366
        implicitHeight: 768
        color: Appearance.colors.windowBackground

        Rectangle {
            id: stage
            width: 560
            height: 360
            color: Appearance.dark ? Tokens.colorBrand.slate : Tokens.colorBrand.sage

            Loader {
                id: loader
                x: Tokens.spacingLg
                y: Tokens.spacingLg
                active: Jose.beside
                focus: true
                sourceComponent: Beside {}
            }
        }

        Loader {
            active: Jose.open
            x: 700
            sourceComponent: JosePanel {}
        }
    }

    function named(name: string): var {
        const items = root.capsule !== null ? [root.capsule] : [];
        while (items.length > 0) {
            const item = items.pop();
            if (item.objectName === name)
                return item;
            for (const c of item.children)
                items.push(c);
        }
        return null;
    }

    function said(name: string): string {
        const item = named(name);
        return item !== null && item.visible ? item.text : "";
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

    Process {
        id: sh
    }

    function shell(command: string, args: var, then: var): void {
        sh.command = ["sh", "-c", command, "sh", root.clip].concat(args);
        sh.running = true;
        when(command, () => !sh.running, then);
    }

    readonly property string plain: "text/plain;charset=utf-8\ntext/plain"

    function select(text: string, then: var): void {
        shell("printf '%s' \"$2\" >\"$1/text\"; printf '%s' \"$3\" >\"$1/types\"", [text, plain], then);
    }

    function tap(): void {
        Jose.press();
        Jose.release();
    }

    readonly property string poem: "Un lac est une eau calme.\nLa terre est tout autour."
    readonly property string typed: "slt jarive en retar "

    Component.onCompleted: when("the settings", () => Settings.loaded, () => {
        check("the apps are not told of her before it is known that she can answer", KeyWindow.jose === "");
        Models.look();
        when("the model", () => Models.takes("given", ""), () => {
            check("then they are, with the colour of her headscarf: " + KeyWindow.jose, KeyWindow.jose === "pink");
            select(poem, byKey);
        });
    })

    // Her key over a text that was just selected: the capsule, at the pointer, once the key is let go.
    function byKey(): void {
        Jose.press();
        after(150, () => {
            check("nothing shows while the key is down", Jose.shownAs === "");
            Jose.release();
            when("she comes", () => Jose.shownAs !== "", beside);
        });
    }

    function beside(): void {
        check("let go, she is beside the text: " + Jose.shownAs, Jose.beside && !Jose.open && Popups.align === "below");
        check("under the pointer: " + [Popups.anchorX, Popups.anchorY], Popups.anchorX === 300 - Tokens.spacingLg && Popups.anchorY > 200 && Popups.anchorY < 240 && Popups.data.over === false);
        check("where it is not known whether it can be written in, both: " + Jose.near.actions.map(a => a.text), Jose.near.actions.map(a => a.id).join() === "explain,translate,correct,soften");
        check("nothing is asked", Jose.last === null && Jose.near.asked === "");
        check("the keys are on her first button", named("capsule_explain").activeFocus);
        capsule.step(-1);
        check("and go on by the arrows", named("capsule_soften").activeFocus);
        capsule.step(1);
        check("round the ends", named("capsule_explain").activeFocus);
        check("of an app that is not known, it stays on this computer: " + Jose.near.given.kind, Jose.near.given.kind === "own");
        Jose.frontAppId = "org.mozilla.firefox";
        named("capsule_explain").clicked();
        check("a press as it appears is not one", Jose.near.asked === "");
        shoot("key", explained);
    }

    function explained(): void {
        after(Tokens.panelAlertArmMs, () => {
            named("capsule_explain").clicked();
            check("she thinks, and the line says it", Jose.near.asked === "explain" && Jose.waiting && named("besideLine").waiting && named("besideCapsule").doing === "waiting");
            when("the answer", () => !Jose.waiting, () => {
                check("which text it is about: " + said("besideAbout"), named("besideAbout").visible && said("besideAbout") === Jose.near.given.start && said("besideAbout").length > 8);
                Jose.near = Object.assign({}, Jose.near, {writes: null});
                check("what explains a text does not take its place", !Jose.last.replaces);
                check("the answer stands under the button that asked: " + Jose.last.text, Jose.last.state === "done" && named("capsule_explain").chosen && named("besideAnswer").visible && named("besideCopy").visible);
                check("nothing to put in the place of the text without a window to write in: " + Jose.last.actions.map(a => a.id), Jose.last.actions.map(a => a.id).join() === "copy");
                shoot("explain", () => {
                    Jose.since = 0;
                    named("capsule_translate").clicked();
                    check("another of them, of the same text: " + JSON.stringify(Jose.last.given), Jose.near.asked === "translate" && Jose.last.given.text === poem && Jose.past.length === 1);
                    when("its answer", () => !Jose.waiting, () => {
                        named("besideMore").clicked();
                        check("on to her panel, with the same answer", Jose.open && !Jose.beside && Jose.near === null && Jose.last.state === "done" && Jose.given === null);
                        Popups.close();
                        again();
                    });
                });
            });
        });
    }

    // The same selection is not a new one: her panel opens, as without one.
    function again(): void {
        tap();
        when("the panel", () => Jose.shownAs !== "", () => {
            check("a selection that was there before opens her panel: " + Jose.shownAs, Jose.open);
            Popups.close();
            Jose.clear();
            select("another lake entirely", () => {
                tap();
                when("the capsule", () => Jose.beside, () => {
                    tap();
                    check("her key again goes on to the panel, the text beside the field", Jose.open && Jose.given !== null && Jose.given.text === "another lake entirely");
                    Popups.close();
                    Jose.clear();
                    select("a third one", typing);
                });
            });
        });
    }

    function typing(): void {
        tap();
        when("the capsule", () => Jose.beside, () => {
            Jose.toPanel("w");
            check("a letter begins a question about it", Jose.open && Jose.draft === "w" && Jose.given.text === "a third one");
            Popups.close();
            Jose.clear();
            select("held over this", held);
        });
    }

    function held(): void {
        Jose.press();
        when("the panel", () => Jose.open, () => {
            check("the key held is for the voice: her panel, with the text: " + JSON.stringify(Jose.given), Jose.given !== null && Jose.given.text === "held over this");
            Jose.release();
            Popups.close();
            Jose.clear();
            select(typed, corrected);
        });
    }

    // The button of an app's capsule: the answer in the same place, each change by itself.
    function corrected(): void {
        Jose.askBeside("paint", 1, 2, 3, true);
        check("an app asks what she knows, and nothing else", Jose.shownAs === "");
        // Something waits in her panel.
        Jose.draft = "half a question";
        Jose.given = {kind: "given", near: false, from: "x", text: "Another text", name: "Selected text", words: 2, start: "Another text"};
        const waiting = Jose.given;
        Jose.askBeside("correct", 40, 120, 90, true);
        when("the capsule", () => Jose.beside, () => {
            check("and it is the same one, never read again", Jose.given === waiting && !Jose.lent);
            check("what waits in her panel waits there still: " + JSON.stringify([Jose.draft, Jose.given]), Jose.draft === "half a question" && Jose.given?.text === "Another text" && Jose.last.given.text !== "Another text");
            Jose.draft = "";
            Jose.given = null;
            check("where the one of the app was: " + [Popups.anchorX, Popups.anchorY], Popups.anchorX === 140 && Popups.anchorY === 170 - Tokens.spacingXs);
            check("it is asked at once, and the keys are on no button: " + Jose.near.asked, Jose.near.asked === "correct" && Jose.waiting && !named("capsule_correct").activeFocus);
            check("a text that can be written in is corrected, not explained", Jose.near.actions.map(a => a.id).join() === "correct,soften");
            // The window it stands over, known a moment after it opened.
            Qt.callLater(() => Clipboard.pasteTarget = "abc");
            when("the correction", () => !Jose.waiting, changed);
        });
    }

    function changed(): void {
        check("each change is told: " + said("besideMessage"), Jose.last.changes.parts.filter(p => !p.words).length === 3 && said("besideMessage") === "3 changes. Press one to put yours back.");
        check("the space after the last word stays: " + JSON.stringify(Jose.last.text), Jose.last.text === "Salut, j’arrive en retard ");
        check("Replace comes first: " + Jose.last.actions.map(a => a.id), Jose.last.actions.map(a => a.id).join() === "replace,copy" && named("besideButton0").primary);
        shoot("correct", () => {
            named("change0").clicked();
            check("one is put back: " + Jose.last.text, Jose.last.text === "slt j’arrive en retard " && named("change0").text === "slt" && named("change1").text === "j’arrive");
            shoot("back", () => {
                named("change0").clicked();
                check("and corrected again", Jose.last.text === "Salut, j’arrive en retard ");
                named("change2").clicked();
                Jose.since = 0;
                capsule.enter();
                when("the paste", () => Jose.shownAs === "", () => shell("cp \"$1/copied\" \"$1/replaced\"", [], unwritten));
            });
        });
    }

    // Nothing to correct; then an app of the person's own affairs with a company chosen: it never leaves, and her panel says it.
    function unwritten(): void {
        select("All is well here", () => {
            Jose.askBeside("correct", 40, 120, 90, true);
            when("the answer", () => Jose.beside && Jose.near.asked !== "" && !Jose.waiting, () => {
                check("nothing to correct is said, and there is nothing to replace: " + said("besideMessage"), said("besideMessage") === "There is nothing to correct." && named("besideButton0") === null);
                shoot("nothing", () => {
                    Popups.close();
                    Jose.clear();
                    select("A memo, of mine", company);
                });
            });
        });
    }

    function company(): void {
        Models.chosen = "claude";
        Models.look();
        when("the company", () => Models.claude.state === "ready", () => {
            Jose.askBeside("explain", 40, 120, 90, false);
            when("her answer", () => Jose.last !== null && !Jose.waiting, () => {
                check("the person's own stays on this computer, whoever was chosen: " + Jose.last.to, Jose.beside && Jose.last.to === "" && Jose.last.kind === "own");
                Popups.close();
                Jose.clear();
                select("A page of the web", () => {
                    Jose.askBeside("explain", 40, 120, 90, false);
                    Jose.frontAppId = "org.mozilla.firefox";
                    when("her panel again", () => Jose.shownAs !== "", () => {
                        check("a company gets a text once it was shown whole: " + [Jose.shownAs, Jose.last?.state], Jose.open && Jose.last !== null && Jose.last.state === "review" && Jose.last.text === "A page of the web");
                        Popups.close();
                        Jose.clear();
                        Models.chosen = "";
                        off();
                    });
                });
            });
        });
    }

    // Turned off in Settings: her key opens her panel, and the apps are told.
    function off(): void {
        shell("printf '{\"version\": 1, \"jose\": {\"atText\": false}}' >\"$GRASSFIELD_CONFIG_HOME/grassfield.json\"", [], () => when("the setting", () => !Settings.joseAtText, () => {
            check("turned off, the apps are told", KeyWindow.jose === "");
            select("yet another text", () => {
                Jose.press();
                check("and her panel opens as the key goes down", Jose.open);
                Jose.release();
                when("the text", () => Jose.given !== null, () => {
                    Popups.close();
                    passwords();
                });
            });
        }));
    }

    // The app turns out to be a password manager once she is there: she goes, and the text with her.
    function passwords(): void {
        Clipboard.protectedClasses = ["org.keepassxc.KeePassXC"];
        select("moon42", () => {
            Jose.clear();
            Jose.askBeside("explain", 40, 120, 90, false);
            when("the capsule", () => Jose.beside, () => {
                Jose.near = Object.assign({}, Jose.near, {given: Object.assign({}, Jose.near.given, {from: ""})});
                Jose.frontAppId = "org.keepassxc.KeePassXC";
                check("nothing of it stays: " + JSON.stringify([Jose.near, Jose.last, Jose.given]), Jose.near === null && Jose.last === null && Jose.given === null && !Jose.beside && !Jose.waiting);
                finish();
            });
        });
    }
}
