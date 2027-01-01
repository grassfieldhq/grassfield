import qs.lib
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import "../search/Details.js" as Details
import "../search/TextCommands.js" as Texts

// What the person gives José from her panel (ADR-0127 D-9; docs/specs/jose.md section 4): a file they choose in the Open panel, or a part of the screen they draw, whose text is read on this computer (grassfield-capture text --print). The panel
// leaves the screen first, and comes back with it. Nothing goes to a model here.
Scope {
    id: root

    signal file(string path)
    signal text(string text)
    // Why there is nothing: "none" (no text there), "long", "tool" (text recognition is not installed), "failed". "" when the person gave up.
    signal nothing(string why)

    readonly property string chooser: Mode.dev ? Mode.devValue("CHOOSE_FILE") : "/usr/lib/grassfield/grassfield-portal"
    readonly property bool screenReady: CaptureState.tool !== ""
    property string want: ""

    function file_(title: string): void {
        if (root.chooser === "" || helper.running)
            return;
        root.want = "file";
        helper.command = Mode.dev ? [root.chooser] : Apps.helperScoped([root.chooser, "--choose-file", title], "Grassfield Jose choose a file");
        helper.running = true;
    }

    // Once the panel has left the screen: it is not in the picture.
    function screen(): void {
        if (!root.screenReady || helper.running || SessionState.refuses("jose screen"))
            return;
        root.want = "screen";
        leaving.restart();
    }

    function stop(): void {
        leaving.stop();
        root.want = "";
        helper.running = false;
    }

    Timer {
        id: leaving
        interval: Tokens.motionSlow
        onTriggered: {
            helper.command = Apps.helperScoped([CaptureState.tool, "text", "--print"], "Grassfield Jose part of the screen");
            helper.running = true;
        }
    }

    Process {
        id: helper
        stdout: StdioCollector {
            id: out
        }
        // qmllint disable signal-handler-parameters
        onExited: exitCode => {
            // qmllint enable signal-handler-parameters
            root.came(exitCode, out.text);
        }
    }

    function came(code: int, printed: string): void {
        const want = root.want;
        root.want = "";
        if (want === "" || SessionState.refuses("jose give"))
            return;
        if (want === "file") {
            const path = printed.replace(/\n$/, "");
            if (code === 0 && path.startsWith("/"))
                root.file(path);
            else
                root.nothing(code === 3 || code === 0 ? "" : "failed");
            return;
        }
        const text = Details.cleanText(printed).trim();
        if (code === 0 && text !== "" && printed.length <= Texts.MAX_TEXT)
            root.text(text);
        else
            root.nothing(code === 3 ? "" : code !== 0 ? ({4: "none", 5: "tool"}[code] ?? "failed") : text === "" ? "none" : "long");
    }
}
