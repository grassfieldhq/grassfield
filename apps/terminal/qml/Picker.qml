pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Commands.js" as Commands

// A list one types into (docs/specs/terminal.md TM18): the command palette, and the fonts and themes of the settings. A panel over its
// window with the shared search field and the rows its words leave; the arrows choose, Return takes, Escape or a click outside
// closes.
Item {
    id: root

    // [{id, name, note?}]: the note is a second text at the row's end (the keys of a command).
    property var rows: []
    property string accessibleName: ""
    property string placeholder: ""
    property string noneText: ""
    // Who takes the keyboard back.
    property Item focusBack: null
    // From the top of this item to where the panel may start: what stays in sight above it.
    property real inset: 0
    // The row to start from.
    property string value: ""
    property int chosen: 0
    readonly property bool shown: root.visible
    readonly property var found: Commands.matching(root.rows, words.text)
    readonly property alias field: words
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)

    signal picked(string id)

    width: parent.width
    height: parent.height
    visible: false
    z: 900

    function open(): void {
        words.text = "";
        root.visible = true;
        root.chosen = Math.max(0, root.rows.findIndex(r => r.id === root.value));
        words.forceActiveFocus();
    }

    function close(): void {
        if (!root.visible)
            return;
        root.visible = false;
        root.focusBack?.forceActiveFocus();
    }

    function accept(index: int): void {
        const row = root.found[index];
        if (!row)
            return;
        root.close();
        root.picked(row.id);
    }

    function step(by: int): void {
        root.chosen = Math.max(0, Math.min(root.found.length - 1, root.chosen + by));
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: root.close()
        onWheel: wheel => wheel.accepted = true
    }

    // Under the panel: even at its opaque level the Mist lets a little of the text behind be seen, and there is text on it.
    Rectangle {
        anchors.fill: panel
        radius: panel.radius
        color: Appearance.colors.windowBackground
    }

    Material {
        id: panel

        readonly property int shownRows: Math.max(1, Math.min(root.found.length, Tokens.terminalPaletteRows,
                                                             Math.floor((root.height - y - Tokens.terminalPaletteTop - list.y - Tokens.spacingSm) / Tokens.terminalPaletteRowHeight)))

        x: PixelGrid.snap((root.width - width) / 2, root.pixelRatio)
        y: root.inset + Tokens.terminalPaletteTop
        width: PixelGrid.snap(Math.min(Tokens.terminalPaletteWidth, root.width - 2 * Tokens.spacingLg), root.pixelRatio)
        height: PixelGrid.snapUp(list.y + panel.shownRows * Tokens.terminalPaletteRowHeight + Tokens.spacingSm, root.pixelRatio)
        mistClass: "panel"
        elevation: "menu"
        transparency: 0
        radius: Tokens.radiusPopover
        Accessible.role: Accessible.Dialog
        Accessible.name: root.accessibleName

        MouseArea {
            anchors.fill: parent
        }

        SearchField {
            id: words
            x: Tokens.spacingMd
            y: Tokens.spacingMd
            width: parent.width - 2 * x
            placeholderText: root.placeholder
            Accessible.name: root.accessibleName
            onTextChanged: root.chosen = 0
            Keys.onEscapePressed: event => {
                root.close();
                event.accepted = true;
            }
            Keys.onPressed: event => {
                switch (event.key) {
                case Qt.Key_Down:
                    root.step(1);
                    break;
                case Qt.Key_Up:
                    root.step(-1);
                    break;
                case Qt.Key_PageDown:
                    root.step(Tokens.terminalPaletteRows);
                    break;
                case Qt.Key_PageUp:
                    root.step(-Tokens.terminalPaletteRows);
                    break;
                case Qt.Key_Return:
                case Qt.Key_Enter:
                    root.accept(root.chosen);
                    break;
                case Qt.Key_Tab:
                case Qt.Key_Backtab:
                    break; // the field is the panel's one stop
                default:
                    return;
                }
                event.accepted = true;
            }
        }

        Text {
            objectName: "none"
            visible: root.found.length === 0
            x: words.x + Tokens.spacingSm
            y: list.y + (Tokens.terminalPaletteRowHeight - height) / 2
            textFormat: Text.PlainText
            text: root.noneText
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
        }

        ListView {
            id: list
            objectName: "rows"
            x: Tokens.spacingSm
            y: words.y + words.height + Tokens.spacingSm
            width: parent.width - 2 * x
            height: panel.shownRows * Tokens.terminalPaletteRowHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.found
            currentIndex: root.chosen
            highlightMoveDuration: 0
            onCurrentIndexChanged: list.positionViewAtIndex(list.currentIndex, ListView.Contain)
            ScrollBar.vertical: ScrollBar {}
            Accessible.role: Accessible.List
            Accessible.name: root.accessibleName

            delegate: Rectangle {
                id: row

                required property var modelData
                required property int index
                readonly property bool current: row.index === root.chosen

                width: list.width
                height: Tokens.terminalPaletteRowHeight
                radius: Tokens.radiusHighlight
                color: row.current ? Appearance.colors.selection : "transparent"
                Accessible.role: Accessible.ListItem
                Accessible.name: row.modelData.note ? qsTr("%1, %2").arg(row.modelData.name).arg(row.modelData.note) : row.modelData.name
                Accessible.selected: row.current
                Accessible.onPressAction: root.accept(row.index)

                ElidedText {
                    x: Tokens.spacingSm
                    width: note.x - x - Tokens.spacingSm
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: row.modelData.name
                    color: row.current ? Appearance.colors.selectionText : Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                }
                Text {
                    id: note
                    x: parent.width - width - Tokens.spacingSm
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: row.modelData.note ?? ""
                    color: row.current ? Appearance.colors.selectionText : Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    // A list that moves under a still pointer chooses nothing.
                    onPositionChanged: root.chosen = row.index
                    onClicked: root.accept(row.index)
                }
            }
        }
    }
}
