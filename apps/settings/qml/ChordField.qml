import QtQuick
import Grassfield.Ui

// The keys of one shortcut: a button that says them, and, once pressed, the field that takes the new ones (cahier des charges
// R-6.14.11, R-6.14.12; ADR-0079 section 6). It reads keys only while it has the keyboard and is recording, like any text field, and
// nothing else in Grassfield reads a chord. A first complete chord, Esc, Tab, a click elsewhere, another window or ten seconds end it.
// Meanwhile the session's own shortcuts wait (backend.holdShortcuts, a request the compositor honours for the window with the
// keyboard alone), so that keys already taken arrive here and can be refused by name.
Item {
    id: root

    required property var backend
    // The session's first layout ({layout, variant}), where Hyprland looks for a letter; null: what the event says.
    property var source: null
    property string text: ""
    property string accessibleName: ""
    readonly property alias recording: field.visible
    // Between the chord and the release of its key, the field keeps the keyboard: a repeat of it would press the button again.
    property bool settling: false

    signal recorded(string chord, int code)
    signal unusable

    implicitWidth: root.recording ? Tokens.settingsGroupLabelWidth : idle.implicitWidth
    implicitHeight: Math.max(idle.implicitHeight, field.implicitHeight)

    function label(code: int): string {
        return root.source && code > 0 ? root.backend.keyLabel(root.source.layout, root.source.variant, code) : "";
    }

    function start(): void {
        root.settling = false;
        field.text = "";
        field.visible = true;
        field.forceActiveFocus(Qt.OtherFocusReason);
        root.backend.holdShortcuts(true);
        limit.restart();
    }

    function letGo(): void {
        limit.stop();
        root.backend.holdShortcuts(false);
    }

    function stop(): void {
        if (!root.recording)
            return;
        root.letGo();
        const back = field.activeFocus;
        const last = field.focus;
        field.visible = false;
        if (back)
            idle.forceActiveFocus(Qt.OtherFocusReason);
        else if (last)
            // The keyboard is elsewhere (another window, another part of this one): the button is where it comes back to.
            idle.focus = true;
    }

    // The chord was decided at the press; the field goes when its key is let go.
    function settle(): void {
        root.letGo();
        root.settling = true;
        limit.restart();
    }

    Button {
        id: idle
        objectName: "chordButton"
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        visible: !root.recording
        push: true
        text: root.text
        Accessible.name: root.accessibleName
        Accessible.description: qsTr("Press, then press the new keys.")
        onClicked: root.start()
    }

    TextField {
        id: field
        objectName: "chordField"
        anchors.fill: parent
        visible: false
        readOnly: true
        placeholderText: qsTr("Press the new keys")
        accessibleName: root.accessibleName
        // The keys are the field's before any shortcut of the window.
        Keys.onShortcutOverride: event => event.accepted = field.visible
        Keys.onPressed: event => {
            if (!field.visible)
                return;
            event.accepted = true;
            if (root.settling || event.isAutoRepeat)
                return;
            const plain = (event.modifiers & (Qt.MetaModifier | Qt.ControlModifier | Qt.AltModifier)) === 0;
            if (plain && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
                root.stop();
                idle.nextItemInFocusChain(event.key === Qt.Key_Tab).forceActiveFocus(event.key === Qt.Key_Tab ? Qt.TabFocusReason : Qt.BacktabFocusReason);
                return;
            }
            if (plain && event.key === Qt.Key_Escape) {
                root.settle();
                return;
            }
            const pressed = Chords.fromKey(event.key, event.modifiers, event.nativeScanCode, root.label(event.nativeScanCode));
            field.text = pressed.held.map(k => qsTranslate("Bindings", Chords.keyName(k)) + "+").join("");
            if (pressed.unusable) {
                root.settle();
                root.unusable();
            } else if (pressed.chord !== "") {
                root.settle();
                root.recorded(pressed.chord, event.nativeScanCode);
            }
        }
        Keys.onReleased: event => {
            if (!field.visible || event.isAutoRepeat)
                return;
            event.accepted = true;
            // A modifier's release still counts it among the modifiers held.
            const gone = {[Qt.Key_Meta]: Qt.MetaModifier, [Qt.Key_Super_L]: Qt.MetaModifier, [Qt.Key_Super_R]: Qt.MetaModifier, [Qt.Key_Control]: Qt.ControlModifier, [Qt.Key_Alt]: Qt.AltModifier, [Qt.Key_Shift]: Qt.ShiftModifier}[event.key] || 0;
            if (root.settling) {
                if (gone === 0)
                    root.stop();
                return;
            }
            field.text = Chords.fromKey(0, event.modifiers & ~gone, 0).held.map(k => qsTranslate("Bindings", Chords.keyName(k)) + "+").join("");
        }
        // Lets go at once; goes a turn later, when whoever took the keyboard has it.
        onActiveFocusChanged: {
            if (field.activeFocus || !field.visible)
                return;
            root.letGo();
            Qt.callLater(root.stop);
        }
    }

    Timer {
        id: limit
        interval: Tokens.settingsChordRecordMs
        onTriggered: root.stop()
    }

    // A row the list takes away while it records (a scroll) lets go too.
    Component.onDestruction: if (root.recording)
        root.letGo()
}
