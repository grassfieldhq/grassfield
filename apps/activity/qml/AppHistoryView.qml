pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// App History (spec AM67; ADR-0038 g, AD31): each app's use over a period, from systemd's records of the launches that ended
// and the live app units. A period pop-up (Last 12 Hours, Last 7 Days, Last 30 Days), a line "Resource use since <date> for
// <user>", and a sortable list: name and icon, CPU Time, Memory Peak, Launches, Last Used. Read each time the view shows and
// when the period changes; nothing can be deleted. Without the journal: "Usage history isn't available." and nothing else.
// One of the main window's three views since the UI audit of 2026-12-09 (section 3, T7: its own window covered the
// summary); Main.qml shows it from the toolbar's view group, View > App History and Ctrl+6.
Item {
    id: root
    // A rule or frame: one point (apps.borderWidth, ADR-0039 D5) in whole device pixels, 1 px at 1.25 where 1 pt drew a soft
    // 1.25 px (UI audit 2026-11-05 U37); 1 px at 1x and 2 px at 2x as before.
    // The window's device pixels per logical pixel, and the app border as whole device pixels (PixelGrid, ADR-0073; the screen's
    // ratio is 2 on a 1.25 output, UI audit of 2026-12-12, C2).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real hairline: PixelGrid.stroke(Tokens.appsBorderWidth, pixelRatio)

    required property var app
    readonly property var history: root.app.appHistory
    // The table's accessible name.
    readonly property string title: qsTr("App History")
    // The tests read them.
    readonly property alias periodPicker: periodPicker
    readonly property alias rows: rowsItem
    readonly property alias unavailableText: unavailableText

    // The figures share the room after the name by weight: a date needs more than a count.
    readonly property var columns: [
        {key: "name", title: qsTr("Name"), numeric: false, weight: 0},
        {key: "cpu", title: qsTr("CPU Time"), numeric: true, weight: 1},
        {key: "memory", title: qsTr("Memory Peak"), numeric: true, weight: 1},
        {key: "launches", title: qsTr("Launches"), numeric: true, weight: 0.7},
        {key: "lastUsed", title: qsTr("Last Used"), numeric: true, weight: 1.3}
    ]
    readonly property real figureUnit: Math.max(0, (rowsItem.width - Tokens.activityAppHistoryNameWidth) / 4)

    function widthOf(index: int): real {
        return index === 0 ? Tokens.activityAppHistoryNameWidth : root.figureUnit * root.columns[index].weight;
    }

    // Made each time the view shows (Main.qml's loader): read then, the journal having moved on meanwhile; its list takes the
    // keyboard.
    Component.onCompleted: {
        root.history.reload();
        rowsItem.forceActiveFocus();
    }

    Item {
        id: bar
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: Tokens.spacingMd
        height: periodPicker.implicitHeight

        ComboBox {
            id: periodPicker
            objectName: "periodPicker"
            accessibleName: qsTr("Period")
            visible: !root.history.unavailable
            model: root.history.periods.map(p => ({id: p.key, text: p.title}))
            value: root.history.period
            onPicked: id => root.history.period = id
        }

        ElidedText {
            anchors.left: periodPicker.right
            anchors.leftMargin: Tokens.spacingMd
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.history.unavailable
            textFormat: Text.PlainText
            text: root.history.caption
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
        }
    }

    // AM67: no journal, the message alone.
    Text {
        id: unavailableText
        objectName: "unavailableText"
        anchors.centerIn: parent
        visible: root.history.unavailable
        textFormat: Text.PlainText
        text: qsTr("Usage history isn’t available.")
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
    }

    Row {
        id: headerRow
        objectName: "historyHeaders"
        visible: !root.history.unavailable
        anchors.top: bar.bottom
        anchors.topMargin: Tokens.spacingMd
        x: rowsItem.x
        height: Tokens.activityHeaderHeight

        Repeater {
            model: root.columns

            delegate: Item {
                id: column
                required property var modelData
                required property int index
                readonly property bool active: root.history.sortKey === column.modelData.key
                width: root.widthOf(column.index)
                height: headerRow.height
                Accessible.role: Accessible.ColumnHeader
                Accessible.name: column.modelData.title
                Accessible.description: column.active ? (root.history.sortDescending ? qsTr("Sorted descending") : qsTr("Sorted ascending")) : ""
                Accessible.onPressAction: root.history.sortBy(column.modelData.key)

                HoverInk {
                    radius: 0
                    hovered: headerMouse.containsMouse
                    pressed: headerMouse.pressed
                }

                Rectangle {
                    visible: column.index > 0
                    width: root.hairline
                    height: parent.height - Tokens.spacingSm
                    anchors.verticalCenter: parent.verticalCenter
                    color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
                }

                ElidedText {
                    textFormat: Text.PlainText
                    anchors.left: parent.left
                    anchors.leftMargin: Tokens.spacingSm
                    anchors.right: arrow.visible ? arrow.left : parent.right
                    anchors.rightMargin: arrow.visible ? 0 : Tokens.spacingSm
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: column.modelData.numeric ? Text.AlignRight : Text.AlignLeft
                    text: column.modelData.title
                    color: column.active ? Appearance.colors.text : Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                    font.weight: column.active ? Tokens.typographyTitleWeight : Tokens.typographyMenuWeight
                }

                Icon {
                    id: arrow
                    visible: column.active
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.spacingSm
                    anchors.verticalCenter: parent.verticalCenter
                    name: "chevron-down"
                    size: Tokens.activityChevronSize
                    color: Appearance.windowSecondary
                    rotation: root.history.sortDescending ? 0 : 180
                }

                MouseArea {
                    id: headerMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.history.sortBy(column.modelData.key)
                }
            }
        }
    }

    Rectangle {
        visible: headerRow.visible
        anchors.top: headerRow.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.hairline
        color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
    }

    ListView {
        id: rowsItem
        objectName: "historyRows"
        visible: !root.history.unavailable
        anchors.top: headerRow.bottom
        anchors.topMargin: root.hairline
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.history
        Accessible.role: Accessible.Table
        Accessible.name: root.title

        delegate: Item {
            id: row
            required property int index
            required property string name
            required property string icon
            required property string cpuTime
            required property string memoryPeak
            required property string launches
            required property string lastUsed
            required property string accessibleText
            readonly property var cells: [row.name, row.cpuTime, row.memoryPeak, row.launches, row.lastUsed]
            width: rowsItem.width
            height: Tokens.activityRowHeight
            Accessible.role: Accessible.Row
            Accessible.name: row.accessibleText

            Rectangle {
                anchors.fill: parent
                anchors.leftMargin: Tokens.spacingXs
                anchors.rightMargin: Tokens.spacingXs
                radius: Tokens.radiusControl
                color: row.index % 2 === 1 ? Appearance.withAlpha(Appearance.colors.fill, Tokens.activityRowAlternate) : "transparent"
            }

            Row {
                height: parent.height

                Repeater {
                    model: root.columns

                    delegate: Item {
                        id: cell
                        required property int index
                        readonly property bool isName: cell.index === 0
                        width: root.widthOf(cell.index)
                        height: row.height

                        Image {
                            id: glyph
                            visible: cell.isName
                            x: Tokens.spacingSm + Tokens.spacingXs
                            anchors.verticalCenter: parent.verticalCenter
                            width: Tokens.activityIconSize
                            height: Tokens.activityIconSize
                            sourceSize.width: Tokens.activityIconSize * 2
                            sourceSize.height: Tokens.activityIconSize * 2
                            source: cell.isName ? "image://icon/" + (row.icon !== "" ? row.icon : "application-x-executable") : ""
                            smooth: true
                        }

                        ElidedText {
                            textFormat: Text.PlainText
                            anchors.left: cell.isName ? glyph.right : parent.left
                            anchors.leftMargin: cell.isName ? Tokens.spacingXs : Tokens.spacingSm
                            anchors.right: parent.right
                            anchors.rightMargin: Tokens.spacingSm
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: cell.isName ? Text.AlignLeft : Text.AlignRight
                            elide: cell.isName ? Text.ElideMiddle : Text.ElideRight
                            text: row.cells[cell.index]
                            color: Appearance.colors.text
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyBodySize
                            font.features: cell.isName ? {} : {"tnum": 1}
                        }
                    }
                }
            }
        }
    }

    ScrollBar {
        flickable: rowsItem
        anchors.right: parent.right
        anchors.top: rowsItem.top
        anchors.bottom: parent.bottom
        anchors.margins: Tokens.spacingXs
    }
}
