pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The files that hold the same in a folder and all it holds (docs/specs/files.md, "Finding duplicates"; src/folderduplicates.h), group after group,
// each with a box: ticked, it goes to the Trash. One of each group always stays. Return shows a file in its folder, Space glances at it, Delete
// ticks it or no longer. Nothing is ticked at first, and nothing moves before Move to Trash.
Window {
    id: root

    required property var app
    // The BrowserWindow it was asked from: where the files are shown.
    required property var browser
    // The FolderDuplicates.
    required property var duplicates
    // ADR-0015: the window draws its own chrome (the titlebar style of grassfield-ui), as the card.
    property string gfChromeRole: "info"
    property real pixelRatio: PixelGrid.ratio(root, Screen.devicePixelRatio)

    readonly property bool running: root.duplicates.phase === "looking" || root.duplicates.phase === "reading"
    readonly property real dateX: root.width - Tokens.filesListDateWidth - Tokens.spacingMd
    // Said for a moment instead of the sentence at the foot.
    property string note: ""

    title: root.duplicates.name === "" ? qsTr("Duplicates") : qsTr("Duplicates in “%1”").arg(DisplayName.text(root.duplicates.name))
    visible: true
    width: Tokens.filesDuplicatesWidth
    height: Tokens.filesDuplicatesHeight
    minimumWidth: Tokens.filesWindowMinWidth
    minimumHeight: Tokens.filesSettingsMinHeight
    color: Appearance.windowFill

    onClosing: {
        root.duplicates.stop();
        Qt.callLater(root.destroy);
    }
    Component.onCompleted: rows.forceActiveFocus()

    // The current row, for its own properties: an Item to qmllint otherwise.
    function current(): var {
        return rows.currentItem;
    }

    function show(): void {
        const row = root.current();
        if (row)
            root.browser.showCompared(String(row.url), "");
    }

    function mark(index: int): void {
        if (root.running || root.duplicates.busy || index < 0)
            return;
        root.note = root.duplicates.mark(index) ? "" : qsTr("One of them always stays.");
        if (root.note !== "")
            noteTimer.restart();
    }

    Timer {
        id: noteTimer
        interval: Tokens.filesNoticeTimeout
        onTriggered: root.note = ""
    }

    Shortcut {
        sequences: [StandardKey.Close, "Escape"]
        enabled: root.app.focusWindow === root
        onActivated: root.close()
    }

    UnifiedToolbar {
        id: chrome
        width: parent.width
        window: root
        style: "titlebar"
        title: root.title
        doubleClickAction: root.app.titlebarDoubleClick
        canMinimize: root.app.canMinimize
    }

    component Cell: ElidedText {
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
        font.features: ({"tnum": 1})
    }

    Item {
        id: choices
        anchors.top: chrome.bottom
        anchors.topMargin: Tokens.spacingSm
        x: Tokens.spacingMd
        width: parent.width - 2 * x
        height: keep.height + Tokens.spacingMd

        ComboBox {
            id: keep
            objectName: "duplicatesKeep"
            enabled: root.duplicates.phase === "done" && root.duplicates.copies > 0 && !root.duplicates.busy
            accessibleName: qsTr("What goes to the Trash")
            model: [
                {id: "every", text: qsTr("Tick them one by one")},
                {id: "oldest", text: qsTr("Tick all but the oldest of each")},
                {id: "newest", text: qsTr("Tick all but the newest of each")}
            ]
            value: root.duplicates.keep
            onPicked: id => root.duplicates.keep = id
        }
        ElidedText {
            objectName: "duplicatesLeftOut"
            textFormat: Text.PlainText
            anchors.right: parent.right
            anchors.verticalCenter: keep.verticalCenter
            width: Math.min(implicitWidth, parent.width - keep.width - Tokens.spacingMd)
            visible: root.duplicates.phase === "done" && root.duplicates.leftOut > 0
            text: root.duplicates.leftOut === 1 ? qsTr("1 item couldn’t be read") : qsTr("%Ln items couldn’t be read", "", root.duplicates.leftOut)
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
        }
    }

    Rectangle {
        id: rule
        anchors.top: choices.bottom
        width: parent.width
        height: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)
        color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
    }
    // How far it is: what is read when it is known, else a line that crosses.
    HorizonProgress {
        anchors.bottom: rule.bottom
        x: Tokens.spacingMd
        width: parent.width - 2 * x
        z: 1
        visible: root.running || root.duplicates.busy
        indeterminate: root.duplicates.percent < 0
        value: Math.max(0, root.duplicates.percent) / 100
        accessibleName: root.said
    }

    // The sentence at the foot of the window.
    readonly property string said: {
        const d = root.duplicates;
        if (root.note !== "")
            return root.note;
        if (d.busy)
            return qsTr("Moving to the Trash…");
        if (d.phase === "looking")
            return d.found < 2 ? qsTr("Looking for the files…") : qsTr("Looking for the files… %Ln", "how many were found", d.found);
        if (d.phase === "reading")
            return d.percent >= 0 ? qsTr("Reading the files… %1%").arg(d.percent) : qsTr("Reading the files of the same size…");
        if (d.phase === "failed")
            return "";
        if (d.marked > 0)
            return d.marked === 1 ? qsTr("1 file to the Trash, %1").arg(d.markedSize) : qsTr("%Ln files to the Trash, %1", "", d.marked).arg(d.markedSize);
        if (d.spared > 0)
            return d.spared === 1 ? qsTr("1 file has changed, and stays") : qsTr("%Ln files have changed, and stay", "", d.spared);
        return d.copies === 0 ? "" : d.copies === 1 ? qsTr("1 file too many, %1").arg(d.copiesSize) : qsTr("%Ln files too many, %1", "", d.copies).arg(d.copiesSize);
    }

    ListView {
        id: rows
        objectName: "duplicatesRows"
        anchors.top: rule.bottom
        anchors.bottom: foot.top
        width: parent.width
        clip: true
        activeFocusOnTab: true
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: 0 // literal-ok: a list under the keyboard does not slide
        reuseItems: true
        model: root.duplicates
        currentIndex: -1
        Accessible.role: Accessible.List
        Accessible.name: qsTr("Files that hold the same")

        // The first row is the current one once the keyboard comes in: Return and Space have something to act on.
        function settle(): void {
            if (rows.activeFocus && rows.currentIndex < 0 && rows.count > 0)
                rows.currentIndex = 0;
        }
        onActiveFocusChanged: rows.settle()
        onCountChanged: Qt.callLater(rows.settle)

        Keys.onPressed: event => {
            const page = Math.max(1, Math.floor(rows.height / Tokens.filesListRowHeight) - 1);
            const plain = event.modifiers === Qt.NoModifier;
            const to = event.key === Qt.Key_Home ? 0 : event.key === Qt.Key_End ? rows.count - 1 : event.key === Qt.Key_PageUp ? Math.max(0, rows.currentIndex - page) : event.key === Qt.Key_PageDown ? Math.min(rows.count - 1, rows.currentIndex + page) : -1;
            event.accepted = true;
            if (to >= 0)
                rows.currentIndex = to;
            else if (plain && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter))
                root.show();
            else if (plain && event.key === Qt.Key_Space)
                root.app.glance(root.duplicates.glanceList(rows.currentIndex), null);
            else if ((plain || event.modifiers === Qt.ControlModifier) && (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace))
                root.mark(rows.currentIndex);
            else
                event.accepted = false;
        }

        section.property: "group"
        section.delegate: Item {
            id: header

            required property string section

            width: rows.width
            height: Tokens.filesListGroupHeight
            Accessible.role: Accessible.Heading
            Accessible.name: title.text

            ElidedText {
                id: title
                textFormat: Text.PlainText
                x: Tokens.spacingMd
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Tokens.spacingXs
                width: parent.width - 2 * x
                text: root.duplicates.groupText(header.section)
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyHeadlineSize
                font.variableAxes: Appearance.axes(Tokens.typographyHeadlineSize)
                font.weight: Tokens.typographyTitleWeight
            }
        }

        delegate: Item {
            id: row

            required property int index
            required property string path
            required property url url
            required property string date
            required property bool marked
            // The last of its group that stays: it can't be ticked.
            required property bool last
            readonly property int slash: row.path.lastIndexOf("/")
            readonly property string shownName: DisplayName.text(row.path.substring(row.slash + 1))
            readonly property string place: row.slash > 0 ? qsTr("in %1", "the folder an item is in").arg(DisplayName.text(row.path.substring(0, row.slash))) : ""

            width: rows.width
            height: Tokens.filesListRowHeight
            Accessible.role: Accessible.CheckBox
            Accessible.name: [row.shownName, row.place, row.date, row.last ? qsTr("always stays") : ""].filter(part => part !== "").join(", ")
            Accessible.checkable: true
            Accessible.checked: row.marked
            Accessible.selectable: true
            Accessible.selected: plate.selected
            Accessible.onPressAction: rows.currentIndex = row.index
            Accessible.onToggleAction: root.mark(row.index)

            SidebarRow {
                id: plate
                anchors.fill: parent
                anchors.leftMargin: Tokens.spacingXs
                anchors.rightMargin: Tokens.spacingXs
                selected: row.ListView.isCurrentItem
                // Qt counts a window active with the one it was opened from (BrowserWindow.childIsKey).
                keyLook: Appearance.looksKey(root, root.active && root.app.focusWindow !== root.browser)
            }
            // Under the box, which takes its own clicks.
            MouseArea {
                anchors.fill: parent
                onPressed: {
                    rows.forceActiveFocus();
                    rows.currentIndex = row.index;
                }
                onDoubleClicked: root.show()
            }
            CheckBox {
                id: box
                objectName: "duplicatesBox"
                x: Tokens.spacingMd
                anchors.verticalCenter: parent.verticalCenter
                // The row is the control for the keyboard and a screen reader: Delete.
                focusPolicy: Qt.NoFocus
                Accessible.ignored: true
                enabled: !row.last && !root.duplicates.busy
                checked: row.marked
                onToggled: {
                    root.mark(row.index);
                    box.checked = Qt.binding(() => row.marked);
                }

                HoverHandler {
                    id: boxHover
                }
                SignTip {
                    sign: box
                    wanted: boxHover.hovered
                    text: row.last ? qsTr("One of them always stays") : row.marked ? qsTr("Goes to the Trash") : qsTr("Stays")
                }
            }
            Icon {
                id: symbol
                x: box.x + box.width + Tokens.spacingSm
                anchors.verticalCenter: parent.verticalCenter
                name: "document"
                size: Tokens.filesListIconSize
                color: plate.symbolColor
            }
            Cell {
                id: name
                x: symbol.x + symbol.width + Tokens.spacingSm
                width: Math.min(implicitWidth, root.dateX - Tokens.spacingMd - x)
                elide: Text.ElideMiddle
                text: row.shownName
                color: plate.textColor
            }
            Cell {
                x: name.x + name.width + Tokens.spacingSm
                width: Math.max(0, root.dateX - Tokens.spacingMd - x)
                visible: row.place !== "" && width > Tokens.spacingLg
                elide: Text.ElideMiddle
                color: plate.secondaryColor
                text: row.place
                font.pixelSize: Tokens.typographyCaptionSize
            }
            Cell {
                x: root.dateX
                width: Tokens.filesListDateWidth
                color: plate.secondaryColor
                text: row.date
            }
        }
    }
    ScrollBar {
        flickable: rows
        anchors.right: rows.right
        anchors.top: rows.top
        anchors.bottom: rows.bottom
    }

    StateMessage {
        objectName: "duplicatesState"
        anchors.centerIn: rows
        width: rows.width
        visible: !root.running && rows.count === 0
        alert: root.duplicates.phase === "failed"
        glyph: root.duplicates.phase === "failed" ? "exclamationmark-triangle" : "checkmark"
        text: root.duplicates.phase === "failed" ? root.duplicates.error : qsTr("No two files here hold the same.")
    }

    Item {
        id: foot
        anchors.bottom: parent.bottom
        x: Tokens.spacingMd
        width: parent.width - 2 * x
        height: again.height + 2 * Tokens.spacingMd

        Rectangle {
            x: -foot.x
            width: root.width
            height: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)
            color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
        }
        ElidedText {
            objectName: "duplicatesSaid"
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            width: again.x - Tokens.spacingMd
            text: root.said
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
        }
        Button {
            id: again
            objectName: "duplicatesAgain"
            anchors.right: reveal.left
            anchors.rightMargin: Tokens.spacingSm
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("Look Again")
            enabled: !root.running && !root.duplicates.busy
            onClicked: root.duplicates.again()
        }
        Button {
            id: reveal
            objectName: "duplicatesReveal"
            anchors.right: go.left
            anchors.rightMargin: Tokens.spacingSm
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("Show in Folder")
            enabled: rows.currentItem !== null
            onClicked: root.show()
        }
        Button {
            id: go
            objectName: "duplicatesGo"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            primary: true
            text: qsTr("Move to Trash")
            enabled: root.duplicates.marked > 0 && !root.running && !root.duplicates.busy
            onClicked: root.app.trashDuplicates(root.duplicates)
        }
    }
}
