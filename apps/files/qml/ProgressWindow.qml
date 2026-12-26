pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The progress window (FP-68): one row per running copy, move, deletion, Compress or Expand with the document icon,
// "Copying “name” to “Desktop”", the bar, "41.9 MB of 111.6 MB – About 10 seconds" and the stop button (FilesApp.jobs,
// cancelJob). Main.qml shows it once a job has run for Tokens.filesProgressShowDelay and hides it when none is left.
// With no browser window left it is all there is of Files: KIO's questions and the errors of the running work come as its
// sheets (Main.qml promptWindow, failures), and the window grows to hold them.
Window {
    id: root

    required property var app
    // Main.qml: where KIO's questions are placed, and the errors no browser window is left to show.
    required property var manager
    readonly property bool asking: root.manager.promptWindow === root || root.manager.failures.length > 0

    title: qsTr("In Progress")
    width: Tokens.filesProgressWindowWidth
    readonly property real fitHeight: Math.max(chrome.height + Math.max(1, rows.count) * Tokens.filesProgressRowHeight, root.asking ? Tokens.filesProgressAskingHeight : 0)
    minimumWidth: Tokens.filesProgressWindowWidth
    height: root.fitHeight
    minimumHeight: root.fitHeight
    maximumHeight: root.fitHeight
    color: Appearance.windowFill
    // ADR-0015: the window draws its own chrome (the titlebar style of grassfield-ui), as Get Info.
    // "progress": its rule opens it without the keyboard (config/hypr/grassfield/windows.lua) and its place is the browser window's
    // lower right corner (placement.lua): a copy is work in the background.
    property string gfChromeRole: "progress"

    // Closed with a sheet up: its safe answer (Esc's), once the window is gone (the next question may show it again). The work
    // goes on, and shows the window again when it has something to say.
    onClosing: {
        if (kioSheets.shownId >= 0)
            Qt.callLater(kioSheets.cancel);
        failureSheet.close();
        root.manager.failures = [];
    }

    UnifiedToolbar {
        id: chrome
        width: parent.width
        window: root
        style: "titlebar"
        showTitle: false
        doubleClickAction: root.app.titlebarDoubleClick
        canMinimize: root.app.canMinimize
    }

    Column {
        y: chrome.height
        width: parent.width

        Repeater {
            id: rows
            model: root.app.jobs

            delegate: Item {
                id: row
                required property var modelData
                width: root.width
                height: Tokens.filesProgressRowHeight
                Accessible.role: Accessible.Grouping
                Accessible.name: row.modelData.title

                Icon {
                    x: Tokens.filesProgressIconInset
                    anchors.verticalCenter: parent.verticalCenter
                    name: "document"
                    size: Tokens.filesProgressIconSize
                    color: Appearance.windowSecondary
                }

                ElidedText {
                    textFormat: Text.PlainText
                    x: Tokens.filesProgressTextInset
                    y: Tokens.filesProgressTitleCenter - height / 2
                    width: parent.width - x - Tokens.filesProgressBarEnd
                    elide: Text.ElideMiddle
                    text: row.modelData.title
                    color: Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                }

                // The bar: the accent over a light track; a job that tells no amount yet sweeps (indeterminate: it is still
                // looking through what it has to copy).
                ProgressBar {
                    id: track
                    x: Tokens.filesProgressTextInset
                    y: Tokens.filesProgressBarCenter - height / 2
                    width: parent.width - x - Tokens.filesProgressBarEnd
                    height: Tokens.filesProgressBarHeight
                    from: 0
                    to: 100
                    value: Math.max(0, row.modelData.percent)
                    indeterminate: row.modelData.percent < 0
                    accessibleName: row.modelData.title
                }

                ElidedText {
                    textFormat: Text.PlainText
                    x: Tokens.filesProgressTextInset
                    y: Tokens.filesProgressDetailCenter - height / 2
                    width: track.width
                    text: row.modelData.detail
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                }

                // Stop: the compact icon button with the one close symbol (docs/design-system.md section 12.7: no filled disc with a
                // knocked-out cross; UI audit of 2026-12-12, K3 and K14).
                ToolButton {
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.filesProgressStopInset
                    y: Tokens.filesProgressBarCenter - height / 2
                    compact: true
                    iconName: "close-glyph"
                    tint: Appearance.windowSecondary
                    accessibleName: qsTr("Stop")
                    onClicked: root.app.cancelJob(row.modelData.id)
                }
            }
        }
    }

    KioSheets {
        id: kioSheets
        // Above the window's toolbar, as in a browser window.
        z: 900
        prompts: root.app.prompts ?? null
        shown: root.manager.promptWindow === root && !failureSheet.shown
    }

    // An error that came with no browser window left to show it.
    Sheet {
        id: failureSheet
        readonly property string failure: root.manager.failures.length > 0 ? root.manager.failures[0] : ""

        z: 900
        keepsKeyboard: true
        title: qsTr("The operation can’t be completed.")
        confirmText: qsTr("OK")
        showCancel: false
        onFailureChanged: failureSheet.refresh()
        Component.onCompleted: failureSheet.refresh()
        // After the sheet has closed: the next error may open it again at once.
        onAccepted: root.manager.failureSeen()
        onCanceled: root.manager.failureSeen()

        function refresh(): void {
            if (failureSheet.failure === "")
                return;
            failureSheet.message = failureSheet.failure;
            failureSheet.open();
        }
    }
}
