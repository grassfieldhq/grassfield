pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// One message of a thread. A run by the same person starts with who and when, as a line of a journal; the plates under it carry the
// words: the others' on the quiet fill at the start of the thread, the person's own on the selection's neutral at its end. No tail, no
// colour that tells one from the other: the side and the line say it. What is on its way shows the horizon line under its plate, with
// its word (docs/design-system.md section 12.22).
Item {
    id: root

    // {mine, from, to, text, time, day, first, state, pending, parts} (messagelogic.h messageRows).
    required property var row
    // Whose thread this is, for a message that names nobody.
    property string title: ""
    // The part of a message on its way from the phone.
    property string fetching: ""

    signal openPart(string part, string file)
    signal again
    signal discard
    signal menuRequested(string text, real x, real y)
    signal edited(var editor)

    readonly property bool mine: root.row.mine === true
    //: Above a new message that is still in New Message: %1 is whom it is for.
    readonly property string who: !root.mine ? (root.row.from || root.title) : root.row.to ? qsTr("You, to %1").arg(root.row.to) : qsTr("You")
    readonly property real most: Math.round(root.width * Tokens.messagesPlateShare)
    readonly property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property string stateText: root.row.state === "sending" ? qsTr("Sending…")
        : root.row.state === "unconfirmed" ? qsTr("Not confirmed by the phone")
        : root.row.state === "failed" ? qsTr("Not sent") : ""

    implicitHeight: column.implicitHeight + (root.row.first ? Tokens.spacingMd : Tokens.spacingXs)
    Accessible.role: Accessible.ListItem
    Accessible.name: [root.who, root.row.time, root.stateText].filter(t => t !== "").join(", ")
    Accessible.description: root.row.text

    Column {
        id: column
        width: parent.width
        y: root.row.first ? Tokens.spacingMd : Tokens.spacingXs
        spacing: Tokens.spacingXs

        Text {
            objectName: "day"
            visible: root.row.day !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            bottomPadding: Tokens.spacingSm
            text: root.row.day
            textFormat: Text.PlainText
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            font.weight: Tokens.typographyTitleWeight
            Accessible.role: Accessible.Heading
        }

        Text {
            objectName: "writer"
            visible: root.row.first === true
            width: Math.min(implicitWidth, parent.width)
            x: root.mine ? parent.width - width : 0
            //: Above a run of messages: who wrote them (or You), and when.
            text: qsTr("%1 · %2").arg(root.who).arg(root.row.time)
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            font.weight: Tokens.typographySmallWeight
            Accessible.ignored: true
        }

        Repeater {
            model: root.row.parts

            MessagePart {
                required property var modelData
                x: root.mine ? column.width - width : 0
                part: modelData
                most: Math.min(Tokens.messagesPictureSide, root.most)
                fetching: root.fetching === modelData.part
                onOpened: root.openPart(modelData.part, modelData.file)
            }
        }

        Rectangle {
            id: plate
            objectName: "plate"
            visible: root.row.text !== ""
            x: root.mine ? column.width - width : 0
            width: PixelGrid.snapUp(Math.min(root.most, natural.implicitWidth + 2 * Tokens.spacingMd), root.pixelRatio)
            height: PixelGrid.snapUp(words.implicitHeight + 2 * Tokens.spacingSm, root.pixelRatio)
            radius: Tokens.radiusGroup
            color: root.mine ? Appearance.unemphasizedSelection : Appearance.colors.groupFill
            border.width: Appearance.increaseContrast ? PixelGrid.stroke(Tokens.controlBorderWidth, root.pixelRatio) : 0
            border.color: Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity)

            // The words' own width, whatever the plate's.
            Text {
                id: natural
                visible: false
                text: root.row.text
                textFormat: Text.PlainText
                font: words.font
            }

            TextEdit {
                id: words
                objectName: "words"
                x: Tokens.spacingMd
                y: Tokens.spacingSm
                width: plate.width - 2 * Tokens.spacingMd
                text: root.row.text
                textFormat: TextEdit.PlainText
                readOnly: true
                selectByMouse: true
                persistentSelection: true
                activeFocusOnPress: true
                wrapMode: TextEdit.Wrap
                color: Appearance.colors.text
                selectionColor: Appearance.highlight
                selectedTextColor: Appearance.highlightText
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.weight: Tokens.typographyMenuWeight
                Accessible.ignored: true
                onActiveFocusChanged: {
                    if (activeFocus)
                        root.edited(words);
                    else
                        deselect();
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                cursorShape: Qt.IBeamCursor
                onPressed: mouse => {
                    const at = plate.mapToItem(null, mouse.x, mouse.y);
                    root.menuRequested(words.selectedText !== "" ? words.selectedText : root.row.text, at.x, at.y);
                }
            }
        }

        // The horizon line under what is on its way (Q-53), then the word.
        HorizonProgress {
            objectName: "sending"
            visible: root.row.state === "sending"
            x: column.width - width
            width: plate.width
            indeterminate: true
            Accessible.ignored: true
        }

        Row {
            objectName: "stateRow"
            visible: root.stateText !== ""
            x: column.width - width
            spacing: Tokens.spacingSm

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.stateText
                textFormat: Text.PlainText
                color: root.row.state === "failed" ? Appearance.colors.danger : Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
                font.weight: Tokens.typographySmallWeight
                Accessible.ignored: true
            }
            Button {
                objectName: "again"
                visible: root.row.pending > 0 && root.row.state !== "sending"
                push: true
                text: qsTr("Send Again")
                onClicked: root.again()
            }
            Button {
                objectName: "discard"
                visible: root.row.pending > 0 && root.row.state !== "sending"
                push: true
                text: qsTr("Remove")
                onClicked: root.discard()
            }
        }
    }
}
