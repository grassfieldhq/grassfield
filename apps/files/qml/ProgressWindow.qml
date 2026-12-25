pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The copy window (FP-68): one row per running copy, move or deletion with the document icon,
// "Copying “name” to “Desktop”", the bar, "41.9 MB of 111.6 MB – 6.97 MB/s – About 10 seconds" and the stop button (FilesApp.jobs,
// cancelJob). A copy or a move has Pause and Resume too, and with "One at a time" the ones that wait have their order (docs/specs/files.md,
// "Transfers"). Under them, the report of each one that left items where they were (FilesApp.reports): what, and why. Main.qml shows it once a
// job has run for Tokens.filesProgressShowDelay, or for a report, and hides it when neither is left.
Window {
    id: root

    required property var app

    title: qsTr("Copy")
    width: Tokens.filesProgressWindowWidth
    // Its height is its content's: the three bounds together, or the old maximum would hold back a new row.
    readonly property real fitHeight: chrome.height + Math.max(1, root.app.jobs.length + root.app.reports.length) * Tokens.filesProgressRowHeight
                                      + (root.openReport >= 0 ? root.listHeight : 0) + (footer.visible ? footer.height : 0)
    height: root.fitHeight
    minimumWidth: Tokens.filesProgressWindowWidth
    minimumHeight: root.fitHeight
    maximumHeight: root.fitHeight
    color: Appearance.windowFill
    readonly property int transfers: root.app.jobs.filter(job => job.transfer === true).length

    // The report whose list is open: its id, -1 for none (one at a time: the window stays small).
    property int openReport: -1
    readonly property int openItems: root.app.reports.find(report => report.id === root.openReport)?.items.length ?? 0
    readonly property real listHeight: Math.min(root.openItems, Tokens.filesProgressReportRows) * Tokens.filesListRowHeight + Tokens.spacingMd
    // A dismissed report takes its list with it.
    onOpenItemsChanged: {
        if (root.openItems === 0)
            root.openReport = -1;
    }
    // Closed: the reports were seen.
    onClosing: root.app.dismissReports()

    signal showRequested(url item)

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

    // The reports.
    Column {
        y: chrome.height + root.app.jobs.length * Tokens.filesProgressRowHeight
        width: parent.width

        Repeater {
            model: root.app.reports

            delegate: Column {
                id: report
                required property var modelData
                readonly property bool open: root.openReport === report.modelData.id
                width: root.width
                Accessible.role: Accessible.Grouping
                Accessible.name: report.modelData.title

                Item {
                    width: parent.width
                    height: Tokens.filesProgressRowHeight

                    Icon {
                        x: Tokens.filesProgressIconInset
                        anchors.verticalCenter: parent.verticalCenter
                        name: "exclamationmark-triangle"
                        size: Tokens.filesProgressIconSize
                        color: Appearance.windowSecondary
                    }

                    Column {
                        x: Tokens.filesProgressTextInset
                        anchors.verticalCenter: parent.verticalCenter
                        width: reportButtons.x - x - Tokens.spacingSm
                        spacing: Tokens.spacingXs

                        ElidedText {
                            textFormat: Text.PlainText
                            width: parent.width
                            text: report.modelData.title
                            color: Appearance.colors.text
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyBodySize
                        }
                        ElidedText {
                            textFormat: Text.PlainText
                            width: parent.width
                            elide: Text.ElideMiddle
                            text: report.modelData.detail
                            color: Appearance.windowSecondary
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyBodySize
                        }
                    }

                    Row {
                        id: reportButtons
                        anchors.right: parent.right
                        anchors.rightMargin: Tokens.filesProgressStopInset
                        anchors.verticalCenter: parent.verticalCenter

                        ToolButton {
                            objectName: "items"
                            compact: true
                            iconName: "chevron-down"
                            iconRotation: report.open ? 180 : 0
                            tint: Appearance.windowSecondary
                            accessibleName: report.open ? qsTr("Hide These Items") : qsTr("Show These Items")
                            onClicked: root.openReport = report.open ? -1 : report.modelData.id
                        }
                        ToolButton {
                            objectName: "dismiss"
                            compact: true
                            iconName: "close-glyph"
                            tint: Appearance.windowSecondary
                            accessibleName: qsTr("Close the Report")
                            onClicked: root.app.dismissReport(report.modelData.id)
                        }
                    }
                }

                // What was left, and why. Return or a double click shows it in its folder.
                Item {
                    visible: report.open
                    width: parent.width
                    height: root.listHeight

                    ListView {
                        id: items
                        objectName: "left"
                        x: Tokens.filesProgressTextInset
                        width: parent.width - x - Tokens.filesProgressStopInset
                        height: parent.height - Tokens.spacingMd
                        clip: true
                        activeFocusOnTab: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: report.open ? report.modelData.items : []
                        Accessible.role: Accessible.List
                        Accessible.name: report.modelData.title
                        Keys.onReturnPressed: items.showCurrent()
                        Keys.onEnterPressed: items.showCurrent()

                        function showCurrent(): void {
                            const target = report.modelData.items[items.currentIndex]?.url ?? "";
                            if (String(target) !== "")
                                root.showRequested(target);
                        }

                        delegate: Item {
                            id: leftRow
                            required property var modelData
                            required property int index
                            readonly property bool current: leftRow.ListView.isCurrentItem && items.activeFocus
                            width: items.width
                            height: Tokens.filesListRowHeight
                            Accessible.role: Accessible.ListItem
                            Accessible.name: leftRow.modelData.reason === "" ? DisplayName.text(leftRow.modelData.name) : qsTr("%1, %2").arg(DisplayName.text(leftRow.modelData.name)).arg(leftRow.modelData.reason)
                            Accessible.selected: leftRow.current

                            Rectangle {
                                anchors.fill: parent
                                radius: Tokens.radiusControl
                                visible: leftRow.current
                                color: Appearance.colors.selection
                            }
                            ElidedText {
                                id: leftName
                                textFormat: Text.PlainText
                                x: Tokens.spacingXs
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, leftRow.width - leftReason.width - 3 * Tokens.spacingXs)
                                elide: Text.ElideMiddle
                                text: DisplayName.text(leftRow.modelData.name)
                                color: leftRow.current ? Appearance.colors.selectionText : Appearance.colors.text
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyBodySize
                            }
                            Text {
                                id: leftReason
                                textFormat: Text.PlainText
                                anchors.right: parent.right
                                anchors.rightMargin: Tokens.spacingXs
                                anchors.verticalCenter: parent.verticalCenter
                                text: leftRow.modelData.reason
                                color: leftRow.current ? Appearance.colors.selectionText : Appearance.windowSecondary
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyBodySize
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    items.currentIndex = leftRow.index;
                                    items.forceActiveFocus(Qt.MouseFocusReason);
                                }
                                onDoubleClicked: items.showCurrent()
                            }
                        }
                    }
                    ScrollBar {
                        flickable: items
                        anchors.right: items.right
                        anchors.top: items.top
                        anchors.bottom: items.bottom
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
