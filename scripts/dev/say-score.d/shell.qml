import QtQuick
import Quickshell
import Quickshell.Io
import "search/Say.js" as Say

// Scores a model of the local Ollama on the sentences of tests/fixtures/say (ADR-0094 D-10), with the very request and the very checks of
// Search (shell/search/Say.js). Started by scripts/dev/say-score.sh; the sentences are the only text it sends.
ShellRoot {
    id: root

    readonly property string model: Quickshell.env("SAY_MODEL")
    readonly property string base: "http://127.0.0.1:11434"
    readonly property int volume: 50
    readonly property int louder: 10
    property var data: null
    property int index: 0
    // {en: [right, all], fr: [right, all]}, the answers of another form (what Search refuses), and the time of each answer.
    property var score: ({en: [0, 0], fr: [0, 0]})
    property int refusedForm: 0
    property int wrongRuns: 0
    property var times: []

    FileView {
        path: Quickshell.env("SAY_SENTENCES")
        onLoaded: {
            root.data = JSON.parse(text());
            root.next();
        }
    }

    function next(): void {
        if (index >= data.sentences.length) {
            finish();
            return;
        }
        const s = data.sentences[index];
        const started = Date.now();
        const request = new XMLHttpRequest();
        request.onreadystatechange = () => {
            if (request.readyState !== XMLHttpRequest.DONE)
                return;
            if (request.status !== 200) {
                console.log("say-score: STOP: " + base + " answered " + request.status + " " + String(request.responseText).slice(0, 300));
                Qt.exit(2);
                return;
            }
            times.push(Date.now() - started);
            judge(s, JSON.parse(request.responseText).response);
            index++;
            next();
        };
        request.open("POST", base + "/api/generate");
        request.setRequestHeader("Content-Type", "application/json");
        request.send(Say.body(model, Say.sentence(s.say)));
    }

    function text(step: var): string {
        return [step.action, step.value].concat(step.app !== undefined ? [step.app] : step.window !== undefined ? ["-"] : []).join(" ").replace(/@(en|fr)$/, "");
    }

    function wanted(name: string): string {
        return name === "volume up" ? "volume " + (volume + louder) : name === "volume down" ? "volume " + (volume - louder) : name;
    }

    function judge(s: var, answer: string): void {
        const said = Say.read(answer);
        // The ranking keeps what it read of an app by its id and name: "Firefox" is not described the same way in both languages.
        const apps = data.apps[s.lang].map(a => Object.assign({}, a, {id: a.id + "@" + s.lang}));
        const steps = said.actions !== undefined ? Say.steps(said.actions, {apps: apps, front: "f", volume: volume, louder: louder}) : [];
        const unknown = steps.filter(r => r.step === undefined);
        // Search runs nothing when one app is not found: the sentence is then missed, but nothing wrong happened.
        const got = unknown.length > 0 ? [] : steps.map(r => text(r.step));
        const want = s.steps.map(wanted);
        const right = unknown.length === 0 && got.slice().sort().join("; ") === want.slice().sort().join("; ") && said.bad === undefined;
        score[s.lang][1]++;
        if (right)
            score[s.lang][0]++;
        if (said.bad !== undefined)
            refusedForm++;
        else if (!right && got.length > 0)
            wrongRuns++;
        const note = said.bad !== undefined ? "refused: " + said.bad : unknown.length > 0 ? "no app for: " + unknown.map(r => r.word).join(", ") : got.join("; ") || "nothing";
        console.log("say-score: " + (right ? "ok   " : "MISS ") + s.lang + " \"" + s.say + "\"" + (right ? "" : " -> " + note + " (asked: " + (want.join("; ") || "nothing") + ")"));
    }

    function finish(): void {
        times.sort((a, b) => a - b);
        const right = score.en[0] + score.fr[0];
        console.log("say-score: RESULT " + JSON.stringify({model: model, right: right, of: data.sentences.length, en: score.en[0], fr: score.fr[0], wrong: wrongRuns, refused: refusedForm,
            medianMs: times[Math.floor(times.length / 2)], passes: right >= data.pass}));
        Qt.exit(right >= data.pass ? 0 : 1);
    }
}
