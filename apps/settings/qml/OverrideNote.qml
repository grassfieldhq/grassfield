import QtQuick
import Grassfield.Ui
import "InputOverride.js" as InputOverride

// Keyboard, Mouse, Trackpad: the row that says the person's own Omarchy file decides instead of the page, and gives the page the last word
// (InputOverride.js; audit of 2026-12-25, A11-60). Not there when both agree. Once the page has the last word the row stays, to give it back.
SettingsGroup {
    id: root

    required property var backend
    // {option: value}: what the page shows.
    required property var shown
    // Settings' file says that its values come last (`wins`).
    required property bool wins
    // The answer's tag, one per page.
    required property string tag

    property var live: ({})
    readonly property bool differs: InputOverride.differing(root.shown, root.live).length > 0

    signal picked(bool wins)

    function ask(): void {
        root.backend.query(InputOverride.QUERY, root.tag, 5000, true);
    }

    visible: root.wins || root.differs
    Component.onCompleted: root.ask()
    // The shell has Hyprland read its configuration again after a change here: asked once it has settled.
    onShownChanged: settle.restart()
    onWinsChanged: settle.restart()

    Timer {
        id: settle
        interval: Tokens.settingsSystemRefreshMs
        onTriggered: root.ask()
    }

    Connections {
        target: root.backend

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === root.tag)
                root.live = ok ? InputOverride.parse(output) : {};
        }
    }

    SettingsRow {
        title: root.wins ? qsTr("The choices of this page come first") : qsTr("Your Omarchy file decides")
        subtitle: root.wins ? qsTr("Those of your file ~/.config/hypr/input.lua are not used here.") : qsTr("Your file ~/.config/hypr/input.lua sets other values, so some choices of this page do nothing.")

        Button {
            push: true
            text: root.wins ? qsTr("Use My File") : qsTr("Use This Page")
            onClicked: root.picked(!root.wins)
        }
    }
}
