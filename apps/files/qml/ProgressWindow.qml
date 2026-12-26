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
    // Its height is its content's: the three bounds together, or the old maximum would hold back a new row.
    readonly property real fitHeight: chrome.height + Math.max(1, root.app.jobs.length) * Tokens.filesProgressRowHeight + (footer.visible ? footer.height : 0)
    height: root.fitHeight
    minimumWidth: Tokens.filesProgressWindowWidth
    minimumHeight: root.fitHeight
    maximumHeight: root.fitHeight
    color: Appearance.windowFill
    readonly property int transfers: root.app.jobs.filter(job => job.transfer === true).length

    function rowAt(index: int): var {
        return rows.itemAt(index);
    }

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
            // The rows by their number, not by what they show: the amounts change several times a second, and a row made again each time would
            // drop the button that is pressed or has the keyboard.
            model: root.app.jobs.length

            delegate: Item {
                id: row
                required property int index
                readonly property var job: root.app.jobs[row.index] ?? ({id: -1, title: "", detail: "", percent: 0, state: "running"})
                readonly property bool runs: row.job.state === "running"
                readonly property bool transfer: row.job.transfer === true
                // The keyboard follows the transfer that moves up; the first one has no Move Up, but Start Now.
                function takeKeyboard(): void {
                    (up.visible ? up : pause).forceActiveFocus(Qt.TabFocusReason);
                }
                // The end of the texts and of the bar: before the buttons, clear of their focus ring.
                readonly property real textWidth: row.width - Tokens.filesProgressTextInset - Tokens.filesProgressBarEnd - (row.transfer ? buttons.width - stop.width + Tokens.spacingXs : 0)
                width: root.width
                height: Tokens.filesProgressRowHeight
                Accessible.role: Accessible.Grouping
                Accessible.name: row.job.title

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
                    text: row.job.title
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
                    value: Math.max(0, row.job.percent)
                    indeterminate: row.job.percent < 0
                    accessibleName: row.job.title
                }

                ElidedText {
                    textFormat: Text.PlainText
                    x: Tokens.filesProgressTextInset
                    y: Tokens.filesProgressDetailCenter - height / 2
                    width: track.width
                    text: row.job.detail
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
                        id: up
                        objectName: "up"
                        visible: row.transfer && !row.runs && row.index > 0 && root.app.oneTransferAtATime
                        compact: true
                        iconName: "chevron-down"
                        iconRotation: 180
                        tint: Appearance.windowSecondary
                        accessibleName: qsTr("Move Up")
                        onClicked: {
                            const keyboard = up.activeFocus, id = row.job.id;
                            root.app.moveJobUp(id);
                            if (keyboard && root.app.jobs[row.index - 1]?.id === id)
                                root.rowAt(row.index - 1)?.takeKeyboard();
                        }
                    }

                    ToolButton {
                        id: pause
                        objectName: "pause"
                        visible: row.transfer
                        compact: true
                        iconName: row.runs ? "media-pause" : "media-play"
                        tint: Appearance.windowSecondary
                        accessibleName: row.runs ? qsTr("Pause") : row.job.state === "waiting" ? qsTr("Start Now") : qsTr("Resume")
                        onClicked: row.runs ? root.app.pauseJob(row.job.id) : root.app.resumeJob(row.job.id)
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
                        onClicked: root.app.cancelJob(row.job.id)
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
