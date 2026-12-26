pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Quickshell
import Grassfield.Ui
import qs.platform
import qs.services
import "ForceQuitRows.js" as Rows

// Force Quit: lists the running apps, one row per process (ForceQuitRows.js), with the count of its windows or, when an app has
// several processes, the window's title; choosing one asks for confirmation, then SIGKILLs the
// client PID reported by Hyprland. Nothing is killed without the second confirmation. An app that does not respond
// (NotResponding, ADR-0035 D-3) shows "(Not Responding)" in the destructive colour and is selected when the panel opens.
Dialog {
    id: root

    readonly property var windows: Compositor.toplevels ? Compositor.toplevels.values : []
    readonly property var rows: Rows.group(windows.map(t => ({pid: Compositor.pidOf(t), appId: t.appId, title: t.title})))
    readonly property var selectedRow: list.currentIndex >= 0 && list.currentIndex < rows.length ? rows[list.currentIndex] : null
    readonly property var selected: selectedRow ? windows[selectedRow.first] : null
    readonly property int selectedPid: selectedRow ? selectedRow.pid : 0
    // The class Hyprland reports for the selected window: the confirmation checks that the pid still owns a window of it.
    readonly property string selectedClass: {
        const top = selected ? Compositor.hyprlandToplevel(selected) : null;
        return top && top.lastIpcObject && top.lastIpcObject.class ? top.lastIpcObject.class : "";
    }

    // The selection follows a process, not a row: the list is a new array each time a window opens or closes, which
    // resets the view's row. Before the user moves it, it goes onto the first app that does not respond and never away from
    // the app shown when a mark clears (NotResponding.selectionAfterChange, ADR-0035 decision 3-13).
    readonly property int preferred: NotResponding.initialIndex(rows.map(r => r.pid))
    // The key of the selected row (ForceQuitRows), "" for none.
    property string current: ""
    property bool userMoved: false

    function select(index: int): void {
        list.currentIndex = index;
        current = index >= 0 && index < rows.length ? rows[index].key : "";
        if (index >= 0)
            list.positionViewAtIndex(index, ListView.Contain);
    }

    function userSelect(index: int): void {
        userMoved = true;
        select(index);
    }

    function sync(): void {
        const kept = current !== "" ? rows.findIndex(r => r.key === current) : -1;
        const marked = preferred >= 0 && preferred < rows.length && NotResponding.isMarked(rows[preferred].pid);
        select(NotResponding.selectionAfterChange(userMoved, kept, preferred, marked));
    }

    onPreferredChanged: sync()
    // After the view took its new model (which resets its row).
    onRowsChanged: Qt.callLater(sync)

    title: qsTr("Stop an App")
    message: qsTr("If an app is not responding, select it and choose Stop.")
    sheet: true
    panelWidth: Tokens.panelForceQuitWidth

    function ask(): void {
        if (!selected || selectedPid <= 1)
            return;
        Popups.confirm(qsTr("Stop “%1”?").arg(Apps.nameFor(selected.appId)),
            selectedRow.count > 1 ? qsTr("Its %n windows will close, and unsaved changes in them will be lost.", "", selectedRow.count) : qsTr("Unsaved changes in this application will be lost."), qsTr("Stop"), "forcequit", {pid: selectedPid, cls: selectedClass}, true);
    }

    onRejected: Popups.close()

    // Windows opened after the shell started have no pid until Hyprland's list is refreshed.
    Component.onCompleted: {
        Compositor.refreshToplevels();
        sync();
    }

    content: [
        Rectangle {
            width: parent.width
            height: 6 * Tokens.menuItemHeight + 2 * Tokens.spacingXs
            radius: Tokens.radiusControl
            color: Appearance.dark ? Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity / 2) : Appearance.lightWellFill
            // One device pixel at every scale (UI audit 2026-11-05 U37).
            border.width: PixelGrid.hairline(PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
            border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)

            // The well keeps its hairline; the shared ring goes round it while the list has the keyboard (ADR-0039 step 7).
            KeyFocus {
                id: listFocus
                target: list
                // The list has the focus on open: the pointer's when a click opened the panel (step 8).
                pointer: Popups.openedByPointer
            }

            FocusRing {
                visible: listFocus.active
            }

            ListView {
                id: list
                // Stops at its ends, as every scrolling view of Grassfield (UI audit of 2026-12-12, M10: no bounce here alone).
                boundsBehavior: Flickable.StopAtBounds
                anchors.fill: parent
                anchors.margins: Tokens.spacingXs
                clip: true
                focus: true
                activeFocusOnTab: true
                model: root.rows
                Accessible.role: Accessible.List
                Accessible.name: qsTr("Open applications")
                Keys.onReturnPressed: root.ask()
                Keys.onUpPressed: root.userSelect(Math.max(0, list.currentIndex - 1))
                Keys.onDownPressed: root.userSelect(Math.min(root.rows.length - 1, list.currentIndex + 1))

                delegate: Item {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property bool current: ListView.isCurrentItem
                    readonly property bool notResponding: NotResponding.isMarked(row.modelData.pid)
                    readonly property string label: row.notResponding ? qsTr("%1 (Not Responding)").arg(Apps.nameFor(row.modelData.appId)) : Apps.nameFor(row.modelData.appId)
                    // What else tells the row: how many windows go with it, or which one it is.
                    readonly property string about: row.modelData.count > 1 ? qsTr("%n windows", "", row.modelData.count) : row.modelData.title

                    width: ListView.view.width
                    height: Tokens.menuItemHeight
                    Accessible.role: Accessible.ListItem
                    Accessible.name: row.about !== "" ? row.label + ", " + row.about : row.label
                    Accessible.selected: row.current

                    // Concentric with the well around the list (its corner less the list's margin; ADR-0039 step 13, G5).
                    Rectangle {
                        anchors.fill: parent
                        radius: Tokens.radiusControl - Tokens.spacingXs
                        color: Appearance.colors.selection
                        visible: row.current
                    }

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        x: Tokens.spacingSm
                        spacing: Tokens.spacingSm

                        TintedIcon {
                            size: Tokens.panelForceQuitIconSize
                            overAccent: row.current
                            anchors.verticalCenter: parent.verticalCenter
                            source: {
                                const e = Apps.lookup(row.modelData.appId);
                                return ThemeIcons.appIcon(e ? e.icon : row.modelData.appId, "application-x-executable");
                            }
                            asynchronous: true
                        }

                        ElidedText {
                            id: name
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, (list.width - 3 * Tokens.spacingLg) * (row.about !== "" ? 0.6 : 1))
                            text: row.label
                            textFormat: Text.PlainText
                            color: row.current ? Appearance.colors.selectionText : (row.notResponding ? Appearance.colors.danger : Appearance.colors.text)
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyMenuSize
                        }

                        ElidedText {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: row.about !== ""
                            width: list.width - 3 * Tokens.spacingLg - name.width - Tokens.spacingSm
                            text: row.about
                            elide: Text.ElideMiddle
                            color: row.current ? Appearance.colors.selectionText : Appearance.colors.textSecondary
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyMenuSize
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            root.userSelect(row.index);
                            list.forceActiveFocus();
                        }
                        onDoubleClicked: root.ask()
                    }
                }
            }

            // Nothing to stop: the well says so (audit of 2026-12-24: it was an empty box).
            Text {
                objectName: "forceQuitEmpty"
                anchors.centerIn: parent
                width: parent.width - 2 * Tokens.spacingLg
                visible: root.windows.length === 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: qsTr("No open application")
                textFormat: Text.PlainText
                color: Appearance.colors.textSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyMenuSize
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
            }
        }
    ]

    buttons: [
        Button {
            text: qsTr("Cancel")
            onClicked: Popups.close()
        },
        Button {
            text: qsTr("Stop")
            primary: true
            destructive: true
            enabled: root.selectedPid > 1
            onClicked: root.ask()
        }
    ]
}
