pragma Singleton
import qs.services
import QtQuick
import Quickshell
import Grassfield.Ui
import "AskService.js" as Services
import "Models.js" as Logic

// The models José answers with, and the only place that knows them (ADR-0123 D-2): the one of this computer and the service the person chose in Settings > José (Q-193).
// Search, José and the apps ask here who gets a text, and in which words to say it; Asking.qml puts the text. A service that is not chosen is gone everywhere, and nothing
// else depends on it (Q-178). At rest nothing runs: `look` is asked when a surface opens.
// José answers, whoever stands behind her: no word said here names a model, a company or its program. Settings does. What is said is whether a text leaves this computer.
Singleton {
    id: root

    // The person's own Ollama.
    readonly property LocalModel local: LocalModel {}
    // Who answers, chosen in Settings: a service's id, "" for this computer.
    property string chosen: Settings.joseAnswersWith === "computer" ? "" : Settings.joseAnswersWith
    // The services a question can be sent to (AskService.js), each off until the person chooses it.
    readonly property AskService claude: AskService {
        service: Services.SERVICES[0]
        enabled: root.chosen === "claude"
    }
    readonly property AskService codex: AskService {
        service: Services.SERVICES[1]
        enabled: root.chosen === "codex"
    }
    readonly property var services: [claude, codex]
    readonly property var ready: services.filter(s => s.ready)
    readonly property bool any: local.model !== "" || ready.length > 0
    // José can answer what is typed.
    readonly property bool answers: takes("typed", goes("typed"))
    // Not known yet: the first look is still going on.
    readonly property bool looking: local.looking || services.some(s => s.enabled && s.looking)
    // Everything that a row or a button follows of the models; it changes when one of them does.
    readonly property string signature: [chosen, local.model, local.by, local.reader].concat(ready.map(s => s.service.id)).join("\n")

    function look(): void {
        local.look();
        // Off, nothing of it is asked but by Settings.
        for (const s of services)
            if (s.enabled)
                s.look();
    }

    // The service `id`, null for the model of this computer ("") and for a name that is none.
    function serviceOf(id: string): var {
        return services.find(s => s.service.id === id) ?? null;
    }

    // Whether a text of `kind` (Models.js) can go to `id` now.
    function takes(kind: string, id: string): bool {
        return Logic.allows(kind, id, local.by) && (id === "" ? local.model !== "" : serviceOf(id)?.ready === true);
    }

    // Who answers a text of `kind`: a service's id, "" for this computer.
    function goes(kind: string): string {
        return Logic.goes(kind, root.chosen);
    }

    // Where a text goes, in words, on everything that sends one.
    // A program of the person's that passes the question on, over the network perhaps: never said to be this computer.
    readonly property string localPlace: local.by === "" ? qsTr("On this computer", "where a question goes") : local.by === "?" ? qsTr("Through a program that can’t be named", "where a question goes")
        : qsTr("Through %1", "where a question goes; %1 is the name of a program that passes it on, perhaps to another computer").arg(local.by)
    readonly property string servicePlace: qsTr("Over the internet", "where a question goes: to the service chosen in Settings")
    // The same where a conversation says it: nothing for this computer, which needs no word.
    readonly property string away: local.by === "" ? "" : localPlace

    function placeOf(id: string): string {
        return id !== "" ? root.servicePlace : root.localPlace;
    }

    // Under a text that is shown whole before it leaves for `id`.
    function unsent(id: string): string {
        return id !== "" ? qsTr("This text leaves your computer when you choose Send, and not before.", "under a text, shown whole")
            : qsTr("%1. Nothing is sent before you choose Send.", "%1: where a question goes, for example Through ssh").arg(root.localPlace);
    }

    // How an answer ended, in words, "" when there is nothing to say. `place`: where the question would go now. What the person can put right is said in Settings
    // (Models.js `settled`).
    function endText(why: string, empty: bool, place: string): string {
        const told = {
            done: empty ? qsTr("José gave no answer") : "",
            stopped: qsTranslate("Models", "Stopped"),
            long: empty ? qsTr("José gave no answer") : qsTr("The answer is too long: this is its start"),
            absent: qsTr("José can’t answer for now. Settings says what she needs."),
            moved: qsTr("Nothing was sent, because it would go another way than it was said: %1", "%1: for example Through ssh").arg(place),
            model: qsTr("José can’t answer for now. Settings says what she needs."),
            room: qsTr("This is too long for José"),
            memory: qsTr("There isn’t enough free memory for José to answer"),
            silent: qsTr("José stopped answering"),
            cut: qsTr("The answer was interrupted")
        };
        return told[why] ?? qsTr("José could not answer");
    }

    // The same for a question sent to a service. Settings names it, and says how the account there is; no other destination is ever offered.
    function serviceEndText(why: string, empty: bool): string {
        if (why === "account")
            return qsTr("Your account was refused. Settings says which one José uses.");
        if (Logic.settled(why))
            return ["shim", "old", "elsewhere"].indexOf(why) >= 0 ? qsTr("Nothing was sent: José can’t answer for now. Settings says what she needs.") : qsTr("José can’t answer for now. Settings says what she needs.");
        const told = {
            done: empty ? qsTr("José gave no answer") : "",
            stopped: qsTranslate("Models", "Stopped"),
            long: empty ? qsTr("José gave no answer") : qsTr("The answer is too long: this is its start"),
            limit: qsTr("Your account has reached its limit for now"),
            network: qsTr("José could not be reached over the internet"),
            timeout: qsTr("The answer took too long")
        };
        return told[why] ?? qsTr("José could not answer");
    }
}
