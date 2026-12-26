import QtQuick
import Quickshell
import Quickshell.Io
import qs.lib
import qs.services
import "LocalModel.js" as Ollama
import "Say.js" as Say

// The person's own Ollama, for Search (ADR-0067 D-4, ADR-0094 D-3; docs/specs/command-palette.md A1 and A2): what LocalModel.js
// needs of the system, and the model Search offers. Nothing runs at rest: Search asks for a look when it opens, and a question runs
// for the time of its answer.
Scope {
    id: root

    // Settings > Search > Local Model.
    property bool enabled: Settings.searchLocalModelEnabled
    property string wanted: Settings.searchLocalModelModel
    // The last look (LocalModel.js).
    property var found: Ollama.ABSENT
    // The model a question goes to, "" when none is offered.
    readonly property string model: root.enabled && root.found.state === "present" ? Ollama.chooseModel(root.found.models, root.wanted) : ""

    // The one a picture goes to: the same if it reads pictures, else the first that does.
    readonly property string reader: root.model !== "" ? Ollama.chooseModel(root.found.readers, root.model) : ""

    // A dev session looks only when it is asked to (GRASSFIELD_LOCAL_MODEL=1): a test's results must not depend on what runs on the
    // machine, and a question typed in a test must not reach the owner's model.
    readonly property bool allowed: !Mode.dev || Mode.devValue("LOCAL_MODEL") === "1"

    property bool looking: false

    // Looks for Ollama; an answer less than a minute old is used again.
    function look(): void {
        if (!root.enabled || !root.allowed)
            return;
        root.looking = true;
        detector.detect(result => {
            root.looking = false;
            root.found = result;
        }, false);
    }

    // What Settings > Search shows, after a look: {state: "off" | "looking" | "absent" | "present", models: [{name, size, say (whether Say is
    // offered with it)}], sayWith (a model that it is offered with)}.
    function summary(): var {
        root.look();
        const present = root.enabled && root.found.state === "present";
        return {
            state: !root.enabled ? "off" : root.looking ? "looking" : root.found.state,
            models: present ? root.found.models.map(name => ({name: name, size: root.found.sizes[name], say: Say.passed(name)})) : [],
            sayWith: Say.PASSED[0]
        };
    }

    // LocalModel.js's `ask`. `request`: {text, quick (no reasoning first), picture (it goes to `reader`)}.
    function ask(request: var, on: var): var {
        return detector.ask(Object.assign({}, request, {
            model: request.picture ? root.reader : root.model
        }), on);
    }

    readonly property var detector: Ollama.create({
        newRequest: () => new XMLHttpRequest(),
        now: () => Date.now(),
        log: message => console.info("grassfield-shell:", message),
        startTimer: (ms, fired) => {
            const t = timer.createObject(root, {
                interval: ms
            }) as Timer;
            t.triggered.connect(fired);
            t.start();
            return () => t.destroy();
        },
        readIdentity: done => {
            root.identityWaiting = root.identityWaiting.concat([done]);
            identity.running = true;
        },
        startStream: (argv, input, line, exited) => {
            const p = stream.createObject(root, {
                command: argv,
                input: input
            }) as Process;
            p.line.connect(line);
            p.ended.connect(exited);
            p.running = true;
            // Its connection closes with it, and Ollama stops working on the answer.
            return () => p.running = false;
        }
    })

    Component {
        id: timer

        Timer {}
    }

    property var identityWaiting: []

    // Who listens on the port, read again for each look and each question.
    Process {
        id: identity
        command: ["sh", "-c", "id -u; echo \"$1\"; cat /proc/net/tcp; echo \"$1\"; cat /proc/net/tcp6 2>/dev/null; echo \"$1\"; cat /etc/passwd", "sh", Ollama.IDENTITY_MARK]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = root.identityWaiting;
                root.identityWaiting = [];
                const id = Ollama.parseIdentity(text);
                for (const done of list)
                    done(id);
            }
        }
    }

    Component {
        id: stream

        Process {
            id: proc

            property string input: ""
            property bool told: false
            signal line(string text)
            signal ended(int code)

            stdinEnabled: true
            stdout: SplitParser {
                onRead: data => proc.line(data)
            }
            onStarted: {
                write(input);
                input = "";
                stdinEnabled = false; // the end of the text
            }
            onExited: code => {
                told = true;
                proc.ended(code);
            }
            onRunningChanged: {
                if (running)
                    return;
                Qt.callLater(() => {
                    // A program that could not start has no exit.
                    if (!proc.told)
                        proc.ended(-1);
                    proc.destroy();
                });
            }
        }
    }
}
