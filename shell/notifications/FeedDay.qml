pragma ComponentBehavior: Bound
import qs.widgets
import qs.services
import QtQuick
import QtQuick.Window
import Quickshell
import Grassfield.Ui

// The day in short, at the top of the Feed (cahier des charges R-6.19.10; docs/specs/day.md): its sentences, then what one can act on: the next events with
// Join, the first tasks with their box, the documents opened last. Its head folds it until tomorrow. One Mist plate of the notification
// class; the host registers `plate` for the blur. Day.qml has the words; here is their place.
Item {
    id: root

    // The Feed is open (the weather is kept fresh for it, and the clock runs).
    property bool active: false
    property alias backdropRect: card.backdropRect
    readonly property alias plate: card
    readonly property alias firstStop: fold
    readonly property bool open: !Day.folded
    // Where Shift+Tab comes in from the timers.
    readonly property Item lastStop: !root.open ? fold : words.visible ? words : whole

    // The popover of a task or of the whole day (Feed.openWidgetEditor).
    signal editorRequested(kind: string, subject: var, x: real, y: real)

    readonly property bool counted: root.active && root.visible
    onCountedChanged: Day.users += root.counted ? 1 : -1
    Component.onDestruction: {
        if (root.counted)
            Day.users -= 1;
    }

    visible: Day.shown
    implicitHeight: content.implicitHeight + 2 * Tokens.spacingSm
    height: root.visible ? implicitHeight : 0
    Accessible.role: Accessible.Grouping
    Accessible.name: qsTr("Your Day")

    Material {
        id: card
        objectName: "dayPlate"
        mistClass: "notification"
        anchors.fill: parent
        radius: Tokens.radiusBanner
        shadowEnabled: false
    }

    component Words: Text {
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        color: Appearance.colors.text
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyBodyLineHeight
    }

    // A document opened last: a click opens it again.
    component DocumentRow: Item {
        id: file

        required property string modelData
        readonly property string name: Day.fileName(file.modelData)

        width: content.width
        height: Tokens.menuItemHeight
        activeFocusOnTab: true
        Accessible.role: Accessible.Button  // button-ok: a row that opens its document
        Accessible.name: qsTr("Open %1", "a document").arg(file.name)
        Accessible.onPressAction: file.go()
        Keys.onReturnPressed: file.go()
        Keys.onEnterPressed: file.go()
        Keys.onSpacePressed: file.go()

        function go(): void {
            Apps.openDetached(["xdg-open", file.modelData]);
            Notifications.closeCenter();
        }

        Icon {
            id: glyph
            anchors.verticalCenter: parent.verticalCenter
            size: Tokens.menuIconSize
            name: "document"
            color: Appearance.colors.textSecondary
        }

        ElidedText {
            anchors.left: glyph.right
            anchors.leftMargin: Tokens.spacingSm
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            elide: Text.ElideMiddle
            text: file.name
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            Accessible.ignored: true
        }

        KeyFocus {
            id: fileFocus
        }

        FocusRing {
            visible: fileFocus.active
        }

        MouseArea {
            anchors.fill: parent
            onClicked: file.go()
        }
    }

    Column {
        id: content
        x: Tokens.spacingMd
        y: Tokens.spacingSm
        width: root.width - 2 * Tokens.spacingMd
        spacing: Tokens.spacingXs

        Item {
            width: parent.width
            height: Math.max(title.implicitHeight, fold.height)

            Text {
                id: title
                anchors.verticalCenter: parent.verticalCenter
                width: fold.x - Tokens.spacingSm
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: qsTr("Your Day")
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.weight: Tokens.typographyTitleWeight
                Accessible.role: Accessible.Heading
            }

            ToolButton {
                id: fold
                objectName: "dayFold"
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                compact: true
                dimsWithWindow: false
                iconName: root.open ? "chevron-down" : "chevron-right"
                accessibleName: root.open ? qsTr("Fold Your Day until tomorrow") : qsTr("Unfold Your Day")
                onClicked: Day.setFolded(root.open)
            }
        }

        Words {
            objectName: "daySummary"
            width: parent.width
            visible: root.open
            text: Day.summary
            bottomPadding: Tokens.spacingXs
        }

        Item {
            objectName: "dayWeather"
            width: parent.width
            height: sky.implicitHeight
            visible: root.open && Day.weather !== ""

            Icon {
                id: skyGlyph
                size: Tokens.menuIconSize
                name: Day.weatherSymbol
            }

            Words {
                id: sky
                x: skyGlyph.width + Tokens.spacingSm
                width: parent.width - x
                text: Day.weather
                color: Appearance.colors.textSecondary
            }
        }

        Repeater {
            model: ScriptModel {
                values: root.open ? Agenda.rest.slice(0, Tokens.dayEvents) : []
                objectProp: "id"
            }

            delegate: EventRow {
                required property var modelData

                event: modelData
                width: content.width
            }
        }

        Repeater {
            model: ScriptModel {
                values: root.open ? Tasks.pressing.slice(0, Tokens.dayTasks).map(t => t.id) : []
            }

            delegate: TaskRow {
                id: row
                required property int modelData

                task: modelData
                width: content.width
                onOpened: {
                    const at = row.mapToItem(root, 0, row.height);
                    root.editorRequested("task", {task: row.task, day: ""}, at.x, at.y);
                }
            }
        }

        Repeater {
            model: ScriptModel {
                values: root.open ? Day.recent.map(d => d.path) : []
            }

            delegate: DocumentRow {}
        }

        Row {
            visible: root.open
            topPadding: Tokens.spacingXs
            spacing: Tokens.spacingSm

            Button {
                id: whole
                objectName: "dayOpen"
                push: true // a capsule, as the cards' own (VQ-033)
                text: qsTr("Open the Day")
                onClicked: {
                    const at = whole.mapToItem(root, 0, whole.height);
                    root.editorRequested("day", Day.today, at.x, at.y);
                }
            }

            // Search says there where the text goes, before anything leaves (Brief.qml).
            Button {
                id: words
                objectName: "dayWords"
                visible: Day.words
                push: true
                text: qsTr("Sum Up…", "a model of this computer says the day in a few words")
                onClicked: {
                    Notifications.closeCenter();
                    Day.wordsAsked();
                }
            }
        }
    }
}
