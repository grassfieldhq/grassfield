pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Used By… (docs/specs/files.md "The Files tools of lot 9"; R-6.14.6): the person's own processes that hold an item open
// (FilesApp.readUsedBy), and the way to Stop an App. Files stops nothing itself. The list is read again each time the window gets
// the keyboard back: from Stop an App, or from the app where the item was closed.
Sheet {
    id: sheet

    required property var app
    property url url
    property string name: ""
    // [{pid, name}], or null while they are read for the first time.
    property var holders: null

    function show(url: url, name: string): void {
        sheet.url = url;
        sheet.name = DisplayName.text(name);
        sheet.holders = null;
        sheet.open();
        sheet.app.readUsedBy(url);
    }

    readonly property bool held: sheet.holders !== null && sheet.holders.length > 0
    readonly property bool windowActive: sheet.Window.active
    onWindowActiveChanged: {
        if (sheet.windowActive && sheet.shown)
            sheet.app.readUsedBy(sheet.url);
    }

    Connections {
        target: sheet.app
        function onUsedByRead(url: url, holders: var): void {
            if (sheet.shown && String(url) === String(sheet.url))
                sheet.holders = holders;
        }
    }

    title: qsTr("Used By")
    message: sheet.holders === null ? qsTr("Looking for what has “%1” open…").arg(sheet.name)
        : sheet.held ? qsTr("These apps and processes of yours have “%1” open. Close it there, or stop the app.").arg(sheet.name)
        : qsTr("None of your apps and processes has “%1” open.").arg(sheet.name)
    showCancel: false
    confirmText: qsTr("Done")
    extraButtons: sheet.held ? [{id: "stop", text: qsTr("Stop an App…")}] : []
    onExtra: sheet.errorText = sheet.app.openStopAnApp()

    Column {
        width: parent.width
        spacing: Tokens.spacingSm

        SheetList {
            id: list
            visible: sheet.held
            width: parent.width
            accessibleName: qsTr("Used By")
            model: sheet.held ? sheet.holders : []

            delegate: Item {
                id: holder
                required property var modelData
                width: list.rowWidth
                height: Tokens.filesGoRowHeight
                Accessible.role: Accessible.ListItem
                Accessible.name: DisplayName.text(holder.modelData.name) + ", " + pid.text

                ElidedText {
                    textFormat: Text.PlainText
                    width: parent.width - pid.width - Tokens.spacingSm
                    anchors.verticalCenter: parent.verticalCenter
                    text: DisplayName.text(holder.modelData.name)
                    color: Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                    Accessible.ignored: true
                }
                Text {
                    id: pid
                    textFormat: Text.PlainText
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Process %1").arg(holder.modelData.pid)
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                    Accessible.ignored: true
                }
            }
        }

        Text {
            textFormat: Text.PlainText
            width: parent.width
            text: qsTr("What other accounts and the system have open can’t be read.")
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
        }
    }
}
