pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The copy window (FP-68): one row per running copy, move or deletion with the document icon,
// "Copying “name” to “Desktop”", the bar, "41.9 MB of 111.6 MB – 6.97 MB/s – About 10 seconds" and the stop button (FilesApp.jobs,
// cancelJob). A copy or a move has Pause and Resume too, and with "One at a time" the ones that wait have their order (docs/specs/files.md,
// "Transfers"). Main.qml shows it once a job has run for Tokens.filesProgressShowDelay and hides it when none is left.
Window {
    id: root

    required property var app

    title: qsTr("Copy")
    width: Tokens.filesProgressWindowWidth
    height: chrome.height + Math.max(1, rows.count) * Tokens.filesProgressRowHeight + (footer.visible ? footer.height : 0)
    minimumWidth: Tokens.filesProgressWindowWidth
    minimumHeight: height
    maximumHeight: height
    color: Appearance.windowFill
    readonly property int transfers: root.app.jobs.filter(job => job.transfer === true).length

    // ADR-0015: the window draws its own chrome (the titlebar style of grassfield-ui), as Get Info.
    property string gfChromeRole: "info"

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
                required property int index
                readonly property bool runs: row.modelData.state === "running"
                readonly property bool transfer: row.modelData.transfer === true
                // The end of the texts and of the bar: before the buttons.
                readonly property real textWidth: row.width - Tokens.filesProgressTextInset - Tokens.filesProgressBarEnd - (buttons.width - stop.width)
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
                    width: row.textWidth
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
                    width: row.textWidth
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

                Row {
                    id: buttons
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.filesProgressStopInset
                    y: Tokens.filesProgressBarCenter - height / 2

                    // One that waits, one place earlier.
                    ToolButton {
                        objectName: "up"
                        visible: row.transfer && !row.runs && row.index > 0 && root.app.oneTransferAtATime
                        compact: true
                        iconName: "chevron-down"
                        iconRotation: 180
                        tint: Appearance.windowSecondary
                        accessibleName: qsTr("Move Up")
                        onClicked: root.app.moveJobUp(row.modelData.id)
                    }

                    ToolButton {
                        objectName: "pause"
                        visible: row.transfer
                        compact: true
                        iconName: row.runs ? "media-pause" : "media-play"
                        tint: Appearance.windowSecondary
                        accessibleName: row.runs ? qsTr("Pause") : row.modelData.state === "waiting" ? qsTr("Start Now") : qsTr("Resume")
                        onClicked: row.runs ? root.app.pauseJob(row.modelData.id) : root.app.resumeJob(row.modelData.id)
                    }

                    // Stop: the compact icon button with the one close symbol (docs/design-system.md section 12.7: no filled disc with a
                    // knocked-out cross; UI audit of 2026-12-12, K3 and K14).
                    ToolButton {
                        id: stop
                        objectName: "stop"
                        compact: true
                        iconName: "close-glyph"
                        tint: Appearance.windowSecondary
                        accessibleName: qsTr("Stop")
                        onClicked: root.app.cancelJob(row.modelData.id)
                    }
                }
            }
        }
    }

    // The order of several copies: one after the other, or together. It stays while it is on, to be turned off.
    Item {
        id: footer
        visible: root.transfers > 1 || (root.transfers > 0 && root.app.oneTransferAtATime)
        anchors.bottom: parent.bottom
        width: parent.width
        height: Tokens.filesProgressFooterHeight

        CheckBox {
            objectName: "oneAtATime"
            x: Tokens.filesProgressTextInset
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("One at a time")
            checked: root.app.oneTransferAtATime
            onToggled: root.app.oneTransferAtATime = checked
        }
    }
}
