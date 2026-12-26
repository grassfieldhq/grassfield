pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Grassfield.Ui
import qs.platform
import qs.services

// What is open on another Grassfield computer, to open here (docs/specs/connect.md CN-15; ADR-0093 lot C4): its desktops by name, each
// with its apps and documents and a check box; what this computer cannot open is said, and cannot be ticked. Nothing opens before
// Open. Keys: Up and Down move, Space ticks, Return opens, Esc closes. SessionResume holds the list and does the opening.
Dialog {
    id: root

    readonly property var rows: SessionResume.rows
    readonly property bool listed: SessionResume.phase === "listed"
    readonly property bool asking: SessionResume.phase === "asking"
    readonly property string other: SessionResume.deviceName

    title: qsTr("Resume the Session of “%1”").arg(root.other)
    message: root.listed ? (root.rows.length > 0 ? qsTr("Choose what to open on this computer. Documents are copied to Downloads.") : "") : ""
    sheet: true
    panelWidth: Tokens.panelResumeWidth

    // Why there is no list, and what to do about it.
    readonly property string reason: {
        switch (SessionResume.phase) {
        case "closed":
            return qsTr("“%1” does not share its session with this computer. Allow it there, in Settings › Connect.").arg(root.other);
        case "busy":
            return qsTr("“%1” cannot say what is open now. Try again in a moment.").arg(root.other);
        case "silent":
            return qsTr("“%1” did not answer. Files must be allowed for this computer there, in Settings › Connect.").arg(root.other);
        case "listed":
            return root.rows.length === 0 ? qsTr("Nothing is open on “%1”.").arg(root.other) : "";
        case "asking":
        case "":
            return "";
        }
        return qsTr("“%1” is not connected.").arg(root.other);
    }

    // A row's second line: its app, and what becomes of it here when that is not plain.
    function detail(row: var): string {
        const app = row.name;
        switch (row.why) {
        case "missing":
            return qsTr("Not installed on this computer");
        case "absent":
            return qsTr("%1 · This folder isn’t on this computer").arg(app);
        case "copy":
            return qsTr("%1 · Copied here, %2").arg(app).arg(root.amount(row.size));
        }
        return row.kind === "app" ? "" : app;
    }

    function amount(bytes: real): string {
        return Qt.locale().formattedDataSize(bytes, 1, Locale.DataSizeSIFormat);
    }

    function nameOf(row: var): string {
        if (row.kind === "app")
            return row.opens ? Apps.nameFor(row.app) : row.name || row.app;
        return row.title || row.name;
    }

    function headingOf(row: var): string {
        return row.name !== "" ? row.name : qsTr("Desktop %1").arg(row.desktop + 1);
    }

    // The rows' heights come from what they say, so that the well's does not wait for the rows it makes the list draw.
    FontMetrics {
        id: nameMetrics
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyMenuSize
    }
    FontMetrics {
        id: noteMetrics
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
    }
    readonly property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real plainHeight: PixelGrid.snapUp(Tokens.menuItemHeight, root.pixelRatio)
    readonly property real notedHeight: PixelGrid.snapUp(Math.max(Tokens.menuItemHeight, nameMetrics.lineSpacing + noteMetrics.lineSpacing + 2 * Tokens.spacingXs), root.pixelRatio)
    function heightOf(row: var): real {
        return row.heading || root.detail(row) === "" ? root.plainHeight : root.notedHeight;
    }
    readonly property real rowsHeight: root.rows.reduce((sum, row) => sum + root.heightOf(row), 0)

    onRejected: Popups.close()

    content: [
        Item {
            visible: !root.listed || root.rows.length === 0
            width: parent.width
            height: visible ? Math.max(spinner.height, reasonText.implicitHeight) + 2 * Tokens.spacingLg : 0

            Spinner {
                id: spinner
                visible: root.asking
                running: visible
                anchors.centerIn: parent
                Accessible.name: qsTr("Asking “%1” what is open there…").arg(root.other)
            }

            Text {
                id: reasonText
                objectName: "reason"
                visible: text !== ""
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                text: root.reason
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                lineHeight: Tokens.typographyBodyLineHeight
                lineHeightMode: Text.FixedHeight
                Accessible.role: Accessible.AlertMessage
                Accessible.name: text
            }
        },
        Rectangle {
            visible: root.listed && root.rows.length > 0
            width: parent.width
            height: visible ? Math.min(root.rowsHeight, Tokens.panelResumeRows * root.plainHeight) + 2 * Tokens.spacingXs : 0
            radius: Tokens.radiusControl
            color: Appearance.dark ? Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity / 2) : Appearance.lightWellFill
            // One device pixel at every scale, as Stop an App's well.
            border.width: PixelGrid.hairline(root.pixelRatio)
            border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)

            KeyFocus {
                id: listFocus
                target: list
                pointer: Popups.openedByPointer
            }

            // The row the keys are on has a ring of its own; round the well only when no row can take them.
            FocusRing {
                visible: listFocus.active && list.currentIndex < 0
            }

            ListView {
                id: list
                objectName: "sessionList"
                boundsBehavior: Flickable.StopAtBounds
                anchors.fill: parent
                anchors.margins: Tokens.spacingXs
                clip: true
                activeFocusOnTab: true
                currentIndex: -1
                // go() scrolls: followed, the first row would hide the heading over it.
                highlightFollowsCurrentItem: false
                // One number, so that a tick keeps the rows and the place in the list.
                model: root.rows.length
                Accessible.role: Accessible.List
                Accessible.name: root.title

                function go(step: int): void {
                    list.currentIndex = SessionResume.nextRow(list.currentIndex, step);
                    if (list.currentIndex >= 0)
                        list.positionViewAtIndex(list.currentIndex, ListView.Contain);
                }

                onCountChanged: {
                    list.currentIndex = SessionResume.nextRow(-1, 1);
                    if (count > 0)
                        list.forceActiveFocus();
                }
                Keys.onUpPressed: list.go(-1)
                Keys.onDownPressed: list.go(1)
                Keys.onSpacePressed: if (list.currentItem)
                    (list.currentItem as SessionRow).tick()
                Keys.onReturnPressed: SessionResume.resume()
                Keys.onEnterPressed: SessionResume.resume()

                delegate: SessionRow {}
            }

            ScrollBar {
                flickable: list
            }
        }
    ]

    component SessionRow: Item {
        id: row

        required property int index
        readonly property var info: root.rows[row.index] ?? null
        readonly property bool heading: row.info !== null && row.info.heading
        readonly property bool opens: row.info !== null && row.info.opens === true
        readonly property bool ticked: row.info !== null && SessionResume.chosen.indexOf(row.info.index) >= 0
        readonly property bool current: ListView.isCurrentItem
        readonly property string name: !row.info ? "" : row.heading ? root.headingOf(row.info) : root.nameOf(row.info)
        readonly property string note: !row.info || row.heading ? "" : root.detail(row.info)

        function tick(): void {
            if (row.opens)
                SessionResume.toggle(row.info.index);
        }

        width: ListView.view ? ListView.view.width : 0
        height: row.info ? root.heightOf(row.info) : 0
        Accessible.role: row.heading ? Accessible.Heading : Accessible.CheckBox
        Accessible.name: row.note !== "" ? row.name + ", " + row.note : row.name
        Accessible.checkable: row.opens
        Accessible.checked: row.ticked
        Accessible.focusable: row.opens
        Accessible.onPressAction: row.tick()
        Accessible.onToggleAction: row.tick()

        // The row the keys are on (the shared selection ring's form; the box says what is chosen).
        SelectionRing {
            anchors.fill: parent
            visible: row.current && listFocus.active
            inside: true
            shapeRadius: Tokens.radiusControl - Tokens.spacingXs
        }

        CheckBox {
            id: box
            visible: !row.heading
            enabled: row.opens
            anchors.verticalCenter: parent.verticalCenter
            x: Tokens.spacingSm
            // The row speaks and takes the keys: one stop for both.
            focusPolicy: Qt.NoFocus
            Accessible.ignored: true
            checked: row.ticked
            onToggled: {
                row.tick();
                box.checked = Qt.binding(() => row.ticked);
            }
        }

        TintedIcon {
            id: icon
            visible: !row.heading
            opacity: row.opens ? 1 : Tokens.materialDisabledOpacity
            size: Tokens.panelForceQuitIconSize
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: box.right
            anchors.leftMargin: Tokens.spacingXs
            source: {
                if (!row.info || row.heading)
                    return "";
                const e = Apps.lookup(row.info.app);
                return ThemeIcons.appIcon(e ? e.icon : row.info.app, "application-x-executable");
            }
            asynchronous: true
        }

        Column {
            id: words
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: row.heading ? parent.left : icon.right
            anchors.leftMargin: Tokens.spacingSm
            anchors.right: parent.right
            anchors.rightMargin: Tokens.spacingSm

            ElidedText {
                width: parent.width
                text: row.name
                textFormat: Text.PlainText
                color: Appearance.colors.text
                opacity: row.heading || row.opens ? 1 : Tokens.materialDisabledOpacity
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyMenuSize
                font.weight: row.heading ? Tokens.typographyTitleWeight : Font.Normal
            }

            ElidedText {
                visible: text !== ""
                width: parent.width
                text: row.note
                textFormat: Text.PlainText
                color: Appearance.colors.textSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: row.opens
            onClicked: {
                list.currentIndex = row.index;
                list.forceActiveFocus();
                row.tick();
            }
        }
    }

    buttons: [
        Button {
            text: root.listed && root.rows.length > 0 ? qsTr("Cancel") : qsTr("Close")
            onClicked: Popups.close()
        },
        Button {
            visible: root.listed && root.rows.length > 0
            text: qsTr("Open")
            primary: true
            enabled: SessionResume.chosen.length > 0
            onClicked: SessionResume.resume()
        }
    ]
}
