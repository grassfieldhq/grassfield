pragma ComponentBehavior: Bound
import qs.services
import QtQuick
import Quickshell
import Grassfield.Ui

// The tasks, all of them, or a day: its events, its tasks (docs/specs/tasks.md). A field adds one, Return after Return. A popover where the
// click was; Esc or a click outside closes it.
FocusScope {
    id: root

    // "" for every task.
    property string day: ""
    signal closed
    signal taskRequested(int id)

    readonly property Item surface: glass
    readonly property var events: root.day !== "" ? Agenda.on(root.day) : []
    readonly property var tasks: root.day !== "" ? Tasks.on(root.day) : Tasks.ordered
    readonly property string title: root.day === "" ? qsTranslate("Tasks", "Tasks") : Qt.locale().toString(new Date(root.day + "T12:00:00"), Qt.locale().dateFormat(Locale.LongFormat))

    width: Tokens.widgetEditorWidth
    height: column.implicitHeight + 2 * Tokens.spacingMd
    Accessible.role: Accessible.Dialog
    Accessible.name: root.title
    Keys.onEscapePressed: root.closed()
    Component.onCompleted: {
        if (root.day !== "")
            Agenda.ask(root.day.slice(0, 7));
    }

    function add(): void {
        const asked = Tasks.read(field.text);
        if (asked === null)
            return;
        if (asked.day === "")
            asked.day = root.day;
        if (Tasks.add(asked))
            field.text = "";
    }

    Popover {
        id: glass
        objectName: "taskSheet"
        anchors.fill: parent
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    Column {
        id: column
        x: Tokens.spacingMd
        y: Tokens.spacingMd
        width: root.width - 2 * Tokens.spacingMd
        spacing: Tokens.spacingSm

        WidgetLabel {
            width: parent.width
            text: root.title
            font.weight: Tokens.typographyTitleWeight
        }

        Flickable {  // focus-ok: reveal() below goes to the whole row
            id: list
            objectName: "taskRows"
            width: parent.width
            height: Math.min(rows.implicitHeight, Tokens.widgetEditorListHeight)
            visible: rows.implicitHeight > 0
            contentHeight: rows.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: rows.implicitHeight > height

            // The row that takes the keyboard is in sight.
            function reveal(row: Item): void {
                if (row.y < list.contentY)
                    list.contentY = row.y;
                else if (row.y + row.height > list.contentY + list.height)
                    list.contentY = row.y + row.height - list.height;
            }

            Column {
                id: rows
                width: list.width

                Repeater {
                    model: ScriptModel {
                        values: root.events
                        objectProp: "id"
                    }

                    EventRow {
                        required property var modelData

                        width: rows.width
                        event: modelData
                    }
                }

                Repeater {
                    model: ScriptModel {
                        values: root.tasks.map(t => t.id)
                    }

                    TaskRow {
                        id: row

                        required property int modelData

                        width: rows.width
                        task: modelData
                        showDay: root.day === ""
                        onOpened: root.taskRequested(modelData)
                        onActiveFocusChanged: if (row.activeFocus)
                            list.reveal(row)
                    }
                }
            }

            ScrollBar.vertical: ScrollBar {}
        }

        WidgetLabel {
            width: parent.width
            objectName: "taskNote"
            readonly property bool gaps: root.day !== "" && Agenda.gapsOn(root.day)
            visible: rows.implicitHeight === 0 || gaps
            text: root.day === "" ? qsTranslate("Tasks", "Nothing to do") : gaps ? qsTranslate("Day", "Some events could not be read.") : qsTranslate("Tasks", "Nothing on that day")
            color: Appearance.colors.textSecondary
        }

        TextField {
            id: field
            objectName: "taskAdd"
            width: parent.width
            focus: true
            enabled: !Tasks.full
            placeholderText: Tasks.full ? qsTranslate("Tasks", "The list is full: finish one first") : qsTranslate("Tasks", "Add a task")
            accessibleName: root.day === "" ? qsTranslate("Tasks", "Add a task") : qsTranslate("Tasks", "Add a task for that day")
            maximumLength: Tasks.maxChars
            onAccepted: root.add()
        }
    }
}
