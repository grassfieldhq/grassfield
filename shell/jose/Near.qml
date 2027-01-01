import qs.platform
import qs.lib
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import "Jose.js" as Logic
import "../services/EmojiLogic.js" as Places

// Where José comes beside a selected text (ADR-0127 D-7; docs/specs/jose.md section 13), and when: an application's capsule says where it stands in its window, her key has the pointer. Jose.qml reads the
// selection; once it is there, the place is known and the key is let go, `ready` says so, once. Asked by her key it waits for jose.besideWaitMs at most: then `gone`, and her panel opens as without a
// text. Nothing runs at rest.
Scope {
    id: root

    // What is waited for: {what ("" for her key), writes (true, false, or null when that is not known), from (the place of the capsule in its window, null for the pointer), given, at, held}; null at rest.
    property var want: null
    readonly property bool waits: root.want !== null

    // `at`: {screen, x, y, top, over}: the corner of the capsule on that screen, the top of the text, and whether it stands over it.
    signal ready(want: var)
    signal gone

    function byKey(): void {
        root.start({what: "", writes: null, from: null, given: null, at: null, held: true}, ["hyprctl", "cursorpos", "-j"]);
        late.restart();
    }

    function byApp(what: string, x: real, y: real, top: real, writes: bool): void {
        root.start({what: what, writes: writes, from: {x: x, y: y, top: top}, given: null, at: null, held: false}, ["hyprctl", "activewindow", "-j"]);
    }

    function start(want: var, query: var): void {
        late.stop();
        place.running = false;
        root.want = want;
        place.command = query;
        place.running = true;
    }

    // The text is there; her key was let go.
    function takes(given: var): void {
        root.know({given: given});
    }
    function release(): void {
        if (root.waits)
            root.know({held: false});
    }

    function know(more: var): void {
        const want = Object.assign({}, root.want, more);
        root.want = want;
        // The text and the place are there: how long the key is held is the person's.
        if (want.given !== null && want.at !== null)
            late.stop();
        if (want.given === null || want.at === null || want.held)
            return;
        root.want = null;
        root.ready(want);
    }

    // The place cannot be known: as without a text.
    function forget(): var {
        const want = root.want;
        late.stop();
        place.running = false;
        root.want = null;
        return want;
    }

    Timer {
        id: late
        interval: Tokens.joseBesideWaitMs
        onTriggered: root.gone()
    }

    Process {
        id: place
        stdout: StdioCollector {
            id: answer
        }
        onExited: () => {
            if (!root.waits)
                return;
            const at = Logic.besideAt(answer.text, root.want.from, Screens.list.map(s => ({name: s.name, x: s.x, y: s.y, width: s.width, height: s.height})), Tokens, Places.pointerOn);
            if (at === null)
                root.gone();
            else
                root.know({at: at});
        }
    }
}
