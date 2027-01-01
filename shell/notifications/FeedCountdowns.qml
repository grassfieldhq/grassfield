pragma ComponentBehavior: Bound
import qs.platform
import QtQuick
import QtQuick.Window
import Quickshell
import Grassfield.Ui
import "CountdownsLogic.js" as CountdownsLogic

// The clock's card in the Feed (docs/specs/notifications.md, "Timers and reminders"): one field that sets a timer or a
// reminder in the same words as Search ("10 min pasta", "3 pm call Awa"), with what it understood under it as one types, then a row for
// each one that waits: its glyph, its name, when, and an x that ends it. One Mist plate of the notification class
// under the Feed's head; the host registers `plate` for the blur. Keyboard: the field, then the rows' x (Feed.qml, tabs).
Item {
    id: root

    property alias backdropRect: card.backdropRect
    readonly property alias plate: card
    readonly property alias field: input
    // Where Shift+Tab comes in from the cards.
    readonly property Item lastStop: {
        const row = rowsView.count > 0 ? rowsView.itemAt(rowsView.count - 1) as WaitRow : null;
        return row ? row.stop : input;
    }

    // When an item rings, as its row says it.
    function whenText(item: var): string {
        return item.kind === "timer" ? Countdowns.leftText(item, MenuBridge.ongoingNow) : Countdowns.hourText(item.ends);
    }

    // What Return would set, read again as one types.
    readonly property var asked: Countdowns.read(input.text, true)
    property bool refused: false

    function set(): void {
        if (root.asked === null)
            return;
        if (Countdowns.add(root.asked))
            input.text = "";
        else
            root.refused = true;
    }

    function takeRequest(): void {
        if (!Countdowns.fieldWanted)
            return;
        Countdowns.fieldWanted = false;
        input.forceActiveFocus(Qt.TabFocusReason);
    }
    Component.onCompleted: Qt.callLater(root.takeRequest)
    Connections {
        target: Countdowns

        function onFieldWantedChanged(): void {
            Qt.callLater(root.takeRequest);
        }
    }

    implicitHeight: content.implicitHeight + 2 * Tokens.spacingSm
    height: implicitHeight
    Accessible.role: Accessible.Grouping
    Accessible.name: qsTr("Timers and Reminders")

    Material {
        id: card
        objectName: "countdownsPlate"
        mistClass: "notification"
        anchors.fill: parent
        radius: Tokens.radiusBanner
        shadowEnabled: false
    }

    component WaitRow: Item {
        id: row

        // The item's number: a row is not made again when what it says changes, so the keyboard stays on it.
        required property int modelData
        readonly property var item: Countdowns.items.find(i => i.id === row.modelData) ?? null
        readonly property string title: row.item !== null ? Countdowns.titleOf(row.item.kind, row.item.label) : ""
        readonly property string when: row.item !== null ? root.whenText(row.item) : ""
        readonly property Item stop: end

        width: content.width
        height: Tokens.menuItemHeight
        Accessible.role: Accessible.ListItem
        Accessible.name: qsTr("%1, %2").arg(row.title).arg(row.when)

        Icon {
            id: glyph
            anchors.verticalCenter: parent.verticalCenter
            size: Tokens.menuIconSize
            name: "clock"
        }

        ElidedText {
            anchors.left: glyph.right
            anchors.leftMargin: Tokens.spacingSm
            anchors.right: hour.left
            anchors.rightMargin: Tokens.spacingSm
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: row.title
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.weight: Tokens.typographyMenuWeight
            Accessible.ignored: true
        }

        Text {
            id: hour
            anchors.right: held.visible ? held.left : end.left
            anchors.rightMargin: Tokens.spacingXs
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: row.when
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.features: {"tnum": 1}
            Accessible.ignored: true
        }

        // A timer waits as long as one likes; a reminder has its hour.
        ToolButton {
            id: held
            readonly property bool paused: row.item !== null && CountdownsLogic.isPaused(row.item)
            anchors.right: end.left
            anchors.verticalCenter: parent.verticalCenter
            visible: row.item !== null && row.item.kind === "timer"
            compact: true
            dimsWithWindow: false
            iconName: held.paused ? "media-play" : "media-pause"
            accessibleName: (held.paused ? qsTr("Resume %1", "a timer") : qsTr("Pause %1", "a timer")).arg(row.title)
            onClicked: Countdowns.hold(row.modelData, !held.paused)
        }

        ToolButton {
            id: end
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            compact: true
            dimsWithWindow: false
            iconName: "close-glyph"
            accessibleName: qsTr("Delete %1", "a timer or a reminder").arg(row.title)
            onClicked: {
                // The row goes with what it shows: the keyboard moves to the field.
                if (end.activeFocus)
                    input.forceActiveFocus(Qt.TabFocusReason);
                Countdowns.remove(row.modelData);
            }
        }
    }

    Column {
        id: content
        x: Tokens.spacingMd
        y: Tokens.spacingSm
        width: root.width - 2 * Tokens.spacingMd
        spacing: Tokens.spacingXs

        SearchField {
            id: input
            objectName: "countdownField"
            width: parent.width
            glyph: "clock"
            placeholderText: qsTr("New timer or reminder")
            maximumLength: Tokens.notificationCountdownFieldMax
            Accessible.name: qsTr("New timer or reminder")
            Accessible.description: hint.text
            onTextChanged: root.refused = false
            onAccepted: root.set()
        }

        Text {
            id: hint
            objectName: "countdownHint"
            width: parent.width
            visible: input.activeFocus || input.text !== ""
            leftPadding: Tokens.spacingSm
            rightPadding: Tokens.spacingSm
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: root.refused ? qsTr("The list is full: delete one first.")
                : root.asked !== null ? qsTr("%1. Return sets it.").arg(Countdowns.askedText(root.asked)) : qsTr("For example: 10 min pasta, or 3 pm call Awa")
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
        }

        Repeater {
            id: rowsView
            model: ScriptModel {
                values: Countdowns.items.map(i => i.id)
            }

            delegate: WaitRow {}
        }
    }
}
