import QtQuick
import Grassfield.Ui

// Find in the toolbar (docs/specs/terminal.md TM17): the shared search field, folded to one button of the toolbar until it is asked for,
// as Files' (apps/files/qml/SearchCapsule.qml). It searches the pane that has the keyboard, the most recent match first: Return goes
// to an older one, Shift+Return to a newer one, Escape ends the search and gives the keyboard back.
SearchField {
    id: root

    // TerminalWindow.qml.
    required property var win
    readonly property bool expanded: root.activeFocus || root.text !== ""

    toolbar: true
    width: root.expanded ? Math.max(Tokens.terminalSearchMinWidth, Math.min(Tokens.terminalSearchWidth, root.win.width / 3)) : Tokens.toolbarGroupButtonWidth
    glyphInset: root.expanded ? Tokens.spacingSm : (Tokens.toolbarGroupButtonWidth - Tokens.menuIconSize) / 2
    placeholderText: root.expanded ? qsTr("Find") : ""
    Accessible.name: qsTr("Find")

    // Under Reduce Motion the field is there at once (R-7.3: nothing moves).
    Behavior on width {
        enabled: !Appearance.reduceMotion
        NumberAnimation {
            duration: Appearance.duration(Tokens.motionNormal)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curve
        }
    }

    Keys.onEscapePressed: event => {
        root.win.endFind();
        event.accepted = true;
    }
    Keys.onPressed: event => {
        if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter)
            return;
        root.win.session?.findNext(!(event.modifiers & Qt.ShiftModifier));
        event.accepted = true;
    }
}
