import QtQuick
import Grassfield.Ui

// The search results (spec SR6): local, while typing, best first. With none, the page says which it is: the list of apps is
// still coming, it is not on this computer (offline, or a download that failed), or nothing matches. While the AUR is
// on (SR7), Return also asks the AUR: its results come in their own section, "From the AUR (not reviewed)", with their votes
// and the out-of-date flag; until then a line says Return searches it.
ScrollPage {
    id: root

    property string query: ""
    property var results: []
    // Its query asked of the backend's worker, not answered yet (Main.qml requestSearch): "No Results" waits for the answer.
    property bool searching: false
    // Whether there is a list to search (Main.qml): "" (there is), loading, offline, unavailable; and what went wrong.
    property string listState: ""
    property string problem: ""
    property bool aurOn: false
    // "" (not asked for this query), asking, done, or why there is none: offline, short, tooMany, unavailable.
    property string aurState: ""
    property var aurResults: []

    signal opened(string id)
    signal retry

    readonly property bool anyResult: root.results.length > 0 || root.aurResults.length > 0
    title: root.anyResult ? qsTr("Results for “%1”").arg(root.query) : ""
    Accessible.role: Accessible.Pane
    Accessible.name: root.anyResult || root.searching ? root.title : empty.text

    function focusFirst(): void {
        if (root.results.length > 0)
            grid.focusItem(0);
        else if (root.aurResults.length > 0)
            aurGrid.focusItem(0);
    }

    function aurLine(): string {
        switch (root.aurState) {
        case "":
            return qsTr("Press Return to search the AUR too.");
        case "asking":
            return qsTr("Searching the AUR…");
        case "offline":
            return qsTr("The AUR cannot be searched while this computer is offline.");
        case "short":
            return qsTr("Type at least two characters to search the AUR.");
        case "tooMany":
            return qsTr("The AUR has too many results for “%1”: type more of the name.").arg(root.query);
        case "unavailable":
            return qsTr("The AUR could not be searched. Try again later.");
        case "done":
            return root.aurResults.length === 0 ? qsTr("The AUR has nothing for “%1”.").arg(root.query) : "";
        }
        return "";
    }

    AppGrid {
        id: grid
        width: root.contentWidth
        apps: root.results
        onOpened: id => root.opened(id)
    }

    // No result: the shared StateMessage with the Store's scene, a cairn on empty hills (owner decision Q-55; UI audit of
    // 2026-12-12, K8). Announced, as it was, so a search typed blind hears that nothing matched, or why nothing could.
    StateMessage {
        id: empty
        objectName: "searchEmpty"
        visible: !root.anyResult && !root.searching
        width: root.contentWidth
        height: implicitHeight
        padding: Tokens.storeEmptyTop
        scene: root.listState === "loading" ? "" : "search"
        busy: root.listState === "loading"
        alert: root.listState !== "loading"
        text: root.listState === "loading" ? qsTr("Loading apps…")
            : root.listState === "offline" ? qsTr("This computer is offline")
            : root.listState === "unavailable" ? qsTr("The list of apps could not be downloaded")
            : qsTr("No Results for “%1”").arg(root.query)
        detail: root.listState === "loading" ? qsTr("The results for “%1” show here once the list of apps is on this computer.").arg(root.query)
              : root.listState === "offline" ? qsTr("The list of apps isn’t on this computer yet. Connect to the internet, then try again.")
              : root.listState === "unavailable" ? root.problem
              : qsTr("Check the spelling, or try a word that says what the app does.")
        actionText: root.listState === "offline" || root.listState === "unavailable" ? qsTr("Try Again") : ""
        onActionTriggered: root.retry()
    }

    // The AUR's section (SR7): only while its source is on.
    Column {
        visible: root.aurOn
        width: root.contentWidth
        spacing: Tokens.storeProductLineGap

        SectionHeading {
            visible: root.aurResults.length > 0
            text: qsTr("From the AUR (not reviewed)")
        }

        AppGrid {
            id: aurGrid
            width: parent.width
            apps: root.aurResults
            onOpened: id => root.opened(id)
        }

        Text {
            width: parent.width
            visible: text !== ""
            horizontalAlignment: root.anyResult ? Text.AlignLeft : Text.AlignHCenter
            textFormat: Text.PlainText
            text: root.aurLine()
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCalloutLineHeight
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.storeBadgeSize
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }
    }
}
