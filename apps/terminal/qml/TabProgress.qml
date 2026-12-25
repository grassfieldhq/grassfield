import QtQuick
import Grassfield.Ui

// The progress of a tab's command (OSC 9;4) as the horizon line (Q-53), never alone: the host writes its number or its state beside it
// (TerminalTab.progressText, R-8.4). A command that gives no number moves; one that failed stands still in the colour of danger.
HorizonProgress {
    id: root

    required property var tab
    readonly property var session: root.tab?.working ?? null

    objectName: "progress"
    visible: root.session !== null
    value: root.session === null ? 0 : root.session.progress < 0 ? 1 : root.session.progress / 100
    indeterminate: root.session !== null && root.session.progress < 0 && root.session.progressState !== 2
    color: root.session?.progressState === 2 ? Appearance.colors.danger : Appearance.colors.accentLine
}
