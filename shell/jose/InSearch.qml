pragma ComponentBehavior: Bound
import qs.search
import qs.services
import QtQuick
import Quickshell
import Grassfield.Ui

// José's answer where it was asked from Search (ADR-0127 D-2; docs/specs/command-palette.md section 3.8): in the view beside the results, in the one form of an answer, and a button to go on in her
// panel. The conversation is the one of her panel (Jose.qml), which asks and keeps it: this fills the view of Search with its last exchange, and hands over what is pressed there.
Scope {
    id: root

    required property Search place
    readonly property string level: root.place.josesLevel
    readonly property bool shown: root.place.open && root.place.detail?.id === root.level
    readonly property string onward: qsTr("Continue with José", "a button under her answer in Search: it goes on in her panel")

    // What the view draws.
    readonly property Component answer: Component {
        Answer {
            exchange: Jose.last
            onPressed: id => root.act(id)
        }
    }

    // False when it is for her panel: something waits there already, or the question would not go where its row said.
    function ask(text: string, to: string, by: string): bool {
        Jose.inSearch = true;
        if (!Jose.answerHere(text, to, by) || !root.place.openDetail(root.told())) {
            Jose.inSearch = root.shown;
            return false;
        }
        return true;
    }

    // For the row that asks: a rule answers it from the internet, whoever is chosen in Settings.
    function goesOut(text: string): bool {
        return Jose.goesOut(text);
    }

    function told(): var {
        const e = Jose.last;
        const own = (e.actions ?? []).filter(a => !["quiet", "replace", "copyCommand", "pasteCommand"].includes(a.id));
        const on = {id: "continue", text: root.onward};
        return {id: root.level, title: Jose.name, subtitle: e.away ? Models.placeOf("claude") : e.at === "known" ? "" : Models.placeOf(e.to),
            state: e.state === "waiting" || e.state === "failed" ? e.state : "done", text: [e.lead, e.text].filter(t => t !== "").join("\n"), message: e.state === "done" && e.message === Jose.words.wrong ? "" : e.message,
            actions: e.state === "waiting" ? own : e.state === "done" ? [on].concat(own) : own.concat([on])};
    }

    function act(id: string): void {
        if (id === "continue") {
            // Opened before Search closes: the window that had the keyboard stays the one to give it back to.
            Jose.show();
            root.place.hide();
            return;
        }
        Jose.run(id);
        if (/^(?:web|settings|shortcuts|power|give:)/.test(id))
            root.place.hide();
    }

    onShownChanged: Jose.inSearch = root.shown

    Connections {
        target: Jose
        enabled: root.shown

        function onLastChanged(): void {
            if (Jose.last !== null)
                root.place.updateDetail(root.level, root.told());
        }
        // What was asked shows itself: Search makes room as her panel does.
        function onFolded(): void {
            root.place.hide();
        }
    }
}
