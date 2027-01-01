pragma ComponentBehavior: Bound
import qs.platform
import qs.overlay.controlcenter
import qs.services
import QtQuick
import Grassfield.Ui
import "../../platform/Ongoing.js" as Ongoing

// What a call whose sound is on this computer adds to its popover (CN-12, docs/specs/connect.md): Mute, Keypad and Sound. The keypad
// and the sound devices open under them, one at a time. A digit typed on the keyboard does what its key does.
Column {
    id: root

    required property string activityId
    required property string phone
    // "" | "keypad" | "sound"
    property string open: ""
    // The digits pressed, while the keypad is open.
    property string typed: ""
    readonly property bool muted: Audio.callMuted(root.phone)

    spacing: Tokens.spacingSm

    function press(tone: string): bool {
        const action = Ongoing.toneOf(tone);
        if (!root.visible || action === "" || !MenuBridge.ongoingAction(root.activityId, action))
            return false;
        root.open = "keypad";
        root.typed += tone;
        return true;
    }
    function show(what: string): void {
        root.open = root.open === what ? "" : what;
        root.typed = "";
    }
    onVisibleChanged: {
        if (!root.visible)
            root.open = root.typed = "";
    }

    // A round button and its name under it.
    component Control: Column {
        id: control

        property alias iconName: button.iconName
        property alias checked: button.checked
        property string text: ""
        property bool opens: false
        signal activated

        width: root.width / 3
        spacing: Tokens.spacingXs

        ToolButton {
            id: button
            anchors.horizontalCenter: parent.horizontalCenter
            checkable: !control.opens
            menuButton: control.opens
            capsule: true
            dimsWithWindow: false
            accessibleName: control.text
            tooltip: ""
            onClicked: control.activated()
        }

        Caption {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, parent.width)
            text: control.text
        }
    }

    Row {
        width: parent.width

        Control {
            objectName: "callMute"
            iconName: "microphone"
            text: root.muted ? qsTranslate("CallControls", "Muted") : qsTranslate("CallControls", "Mute")
            checked: root.muted
            onActivated: Audio.muteCall(root.phone, !root.muted)
        }

        Control {
            objectName: "callKeypad"
            iconName: "grid"
            text: qsTr("Keypad")
            opens: true
            checked: root.open === "keypad"
            onActivated: root.show("keypad")
        }

        Control {
            objectName: "callSound"
            iconName: "speaker"
            text: qsTr("Sound")
            opens: true
            checked: root.open === "sound"
            onActivated: root.show("sound")
        }
    }

    Label {
        width: parent.width
        visible: root.open === "keypad"
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideLeft
        // A place for the digits from the start: the keys do not move under the pointer.
        text: root.typed === "" ? " " : root.typed
        font.features: {
            "tnum": 1
        }
    }

    Grid {
        id: keypad
        objectName: "callKeys"
        width: parent.width
        visible: root.open === "keypad"
        columns: 3
        spacing: Tokens.spacingSm

        Repeater {
            model: ["1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "0", "#"]

            delegate: Button {
                required property string modelData

                objectName: "callKey" + modelData
                width: (keypad.width - 2 * keypad.spacing) / 3
                capsule: true
                text: modelData
                Accessible.name: modelData === "*" ? qsTr("Star") : modelData === "#" ? qsTr("Hash") : modelData
                onClicked: root.press(modelData)
            }
        }
    }

    Loader {
        width: parent.width
        active: root.open === "sound"
        visible: active
        sourceComponent: SoundList {}
    }
}
