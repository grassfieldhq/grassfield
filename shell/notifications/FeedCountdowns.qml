pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Grassfield.Ui
import qs.platform
import qs.services

// The clock's card in the Feed (docs/specs/notifications.md, "Timers and reminders"): one field that sets a timer or a
// reminder in the same words as Search ("10 min pasta", "3 pm call Awa"), with what it understood under it as one types, then a row for
// each one that waits: its glyph, its name, when, and an x that ends it. One Mist plate of the notification class
// under the Feed's head; the host registers `plate` for the blur. Keyboard: the field, then the rows' x (Feed.qml, tabs).
Item {
    id: root

    property alias backdropRect: card.backdropRect
    readonly property alias plate: card
    readonly property alias field: field
    // Where Shift+Tab comes in from the cards.
    readonly property Item lastStop: {
        const at = root.rows.length - 1;
        const row = at >= 0 && rowsView.count > at ? rowsView.itemAt(at) as WaitRow : null;
        return row ? row.stop : field;
    }

    // {id, glyph, title, when}
    readonly property var rows: {
        const now = MenuBridge.ongoingNow;
        return Countdowns.items.map(i => ({id: i.id, glyph: i.kind === "timer" ? "clock" : "bell", title: Countdowns.titleOf(i.kind, i.label),
            when: i.kind === "timer" ? Countdowns.leftText(i, now) : Countdowns.hourText(i.ends)}));
    }

    // What Return would set, read again as one types.
    readonly property var asked: Countdowns.read(field.text, true)
    property bool refused: false

    function set(): void {
        if (root.asked === null)
            return;
        if (Countdowns.add(root.asked))
            field.text = "";
        else
            root.refused = true;
    }

    function takeRequest(): void {
        if (!Countdowns.fieldWanted)
            return;
        Countdowns.fieldWanted = false;
        field.forceActiveFocus(Qt.TabFocusReason);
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

        required property var modelData
        readonly property Item stop: end

        width: content.width
        height: Tokens.menuItemHeight
        Accessible.role: Accessible.ListItem
        Accessible.name: qsTr("%1, %2").arg(row.modelData.title).arg(row.modelData.when)

        Icon {
            id: glyph
            anchors.verticalCenter: parent.verticalCenter
            size: Tokens.menuIconSize
            name: row.modelData.glyph
        }

        ElidedText {
            anchors.left: glyph.right
            anchors.leftMargin: Tokens.spacingSm
            anchors.right: when.left
            anchors.rightMargin: Tokens.spacingSm
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: row.modelData.title
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.weight: Tokens.typographyMenuWeight
            Accessible.ignored: true
        }

        Text {
            id: when
            anchors.right: end.left
            anchors.rightMargin: Tokens.spacingXs
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: row.modelData.when
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.features: {"tnum": 1}
            Accessible.ignored: true
        }

        ToolButton {
            id: end
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            compact: true
            dimsWithWindow: false
            iconName: "close-glyph"
            accessibleName: qsTr("Delete %1", "a timer or a reminder").arg(row.modelData.title)
            onClicked: {
                // The row goes with what it shows: the keyboard moves to the field.
                if (end.activeFocus)
                    field.forceActiveFocus(Qt.TabFocusReason);
                Countdowns.remove(row.modelData.id);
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
            id: field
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
            visible: field.activeFocus || field.text !== ""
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
            model: root.rows

            delegate: WaitRow {}
        }
    }
}
