pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Two folders and what differs in all they hold (docs/specs/files.md, "Comparing two folders"; src/foldercompare.h): a row for each item that
// is only in one of them, newer in one of them, or different, with its date and size in both. It changes nothing. Return shows the item in
// its folders, Space glances at both.
Window {
    id: root

    required property var app
    // The BrowserWindow it was asked from: where the items are shown.
    required property var browser
    // The FolderCompare.
    required property var comparison
    // ADR-0015: the window draws its own chrome (the titlebar style of grassfield-ui), as the card.
    property string gfChromeRole: "info"
    property real pixelRatio: PixelGrid.ratio(root, Screen.devicePixelRatio)

    readonly property bool running: root.comparison.phase === "listing" || root.comparison.phase === "comparing"
    readonly property string leftName: DisplayName.text(root.comparison.leftName)
    readonly property string rightName: DisplayName.text(root.comparison.rightName)
    // The two columns of what each folder has; the names take the rest.
    readonly property real sideWidth: Math.floor(root.width * Tokens.filesCompareSideShare)

    title: qsTr("Compare Folders")
    visible: true
    width: Tokens.filesCompareWidth
    height: Tokens.filesCompareHeight
    minimumWidth: Tokens.filesWindowMinWidth
    minimumHeight: Tokens.filesSettingsMinHeight
    color: Appearance.windowFill

    onClosing: {
        root.comparison.stop();
        Qt.callLater(root.destroy);
    }
    Component.onCompleted: rows.forceActiveFocus()

    // The kinds of rows there are, with how many of each; the one shown stays while it has none.
    readonly property var kinds: {
        const counts = root.comparison.counts;
        const list = [
            {id: "differences", text: counts.differences === 0 ? qsTr("No difference") : counts.differences === 1 ? qsTr("1 difference") : qsTr("%n differences", "", counts.differences)},
            {id: "onlyLeft", text: qsTr("Only in “%1” (%2)").arg(root.leftName).arg(counts.onlyLeft)},
            {id: "onlyRight", text: qsTr("Only in “%1” (%2)").arg(root.rightName).arg(counts.onlyRight)},
            {id: "newerLeft", text: qsTr("Newer in “%1” (%2)").arg(root.leftName).arg(counts.newerLeft)},
            {id: "newerRight", text: qsTr("Newer in “%1” (%2)").arg(root.rightName).arg(counts.newerRight)},
            {id: "other", text: qsTr("Different, or not read (%1)").arg(counts.other)},
            {id: "all", text: qsTr("All, the same ones too (%1)").arg(counts.all)}
        ];
        return list.filter(kind => counts[kind.id] > 0 || kind.id === "differences" || kind.id === root.comparison.shown);
    }

    function current(): var {
        return rows.currentItem;
    }

    function show(): void {
        const row = root.current();
        if (row)
            root.browser.showCompared(String(row.leftUrl), String(row.rightUrl));
    }

    function glance(): void {
        if (rows.currentIndex >= 0)
            root.app.glance(root.comparison.glanceList(rows.currentIndex), null);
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

    // What is shown, and how it is compared.
    Item {
        id: choices
        anchors.top: chrome.bottom
        anchors.topMargin: Tokens.spacingSm
        x: Tokens.spacingMd
        width: parent.width - 2 * x
        height: Math.max(kind.height, contents.height) + Tokens.spacingMd

        ComboBox {
            id: kind
            objectName: "compareKind"
            enabled: !root.running && root.comparison.phase !== "failed"
            accessibleName: qsTr("Show")
            model: root.kinds
            value: root.comparison.shown
            onPicked: id => root.comparison.shown = id
        }
        CheckBox {
            id: contents
            objectName: "compareContents"
            anchors.right: parent.right
            anchors.verticalCenter: kind.verticalCenter
            enabled: root.comparison.canReadContents
            text: qsTr("Read files of the same size")
            checked: root.comparison.contents
            onToggled: {
                root.comparison.contents = contents.checked;
                contents.checked = Qt.binding(() => root.comparison.contents);
            }

            HoverHandler {
                id: contentsHover
            }
            Tooltip {
                shown: contentsHover.hovered
                text: contents.enabled ? qsTr("Two files that hold the same are the same, whatever their dates") : qsTr("Only for folders of this computer")
                x: contents.width - width
                y: contents.height + Tokens.spacingXs
                z: 1
            }
        }
    }

    component Caption: ElidedText {
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
        font.weight: Tokens.typographySmallWeight
    }
    component Cell: ElidedText {
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
        font.features: ({"tnum": 1})
    }

    Item {
        id: captions
        anchors.top: choices.bottom
        width: parent.width
        height: Tokens.filesListHeaderHeight

        Caption {
            x: Tokens.spacingMd
            width: parent.width - 2 * root.sideWidth - 2 * Tokens.spacingMd
            text: qsTr("Name")
        }
        Caption {
            objectName: "leftCaption"
            x: parent.width - 2 * root.sideWidth
            width: root.sideWidth - Tokens.spacingMd
            text: root.leftName
        }
        Caption {
            objectName: "rightCaption"
            x: parent.width - root.sideWidth
            width: root.sideWidth - Tokens.spacingMd
            text: root.rightName
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)
            color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
        }
        // How far it is: what is read when it is known, else a line that crosses.
        HorizonProgress {
            anchors.bottom: parent.bottom
            x: Tokens.spacingMd
            width: parent.width - 2 * x
            visible: root.running
            indeterminate: root.comparison.percent < 0
            value: Math.max(0, root.comparison.percent) / 100
            accessibleName: root.said
        }
    }

    // The sentence at the foot of the window.
    readonly property string said: {
        const c = root.comparison;
        if (c.phase === "listing")
            return c.found === 0 ? qsTr("Looking through the folders…") : c.found === 1 ? qsTr("Looking through the folders… 1 item") : qsTr("Looking through the folders… %Ln items", "", c.found);
        if (c.phase === "comparing")
            return c.percent >= 0 ? qsTr("Reading the files… %1%").arg(c.percent) : qsTr("Comparing…");
        if (c.phase === "failed")
            return "";
        return c.counts.same === 0 ? qsTr("No item is the same in both.") : c.counts.same === 1 ? qsTr("1 item is the same in both.") : qsTr("%Ln items are the same in both.", "", c.counts.same);
    }

    ListView {
        id: rows
        objectName: "compareRows"
        anchors.top: captions.bottom
        anchors.bottom: foot.top
        width: parent.width
        clip: true
        activeFocusOnTab: true
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: 0 // literal-ok: a list under the keyboard does not slide
        reuseItems: true
        model: root.comparison
        currentIndex: -1
        Accessible.role: Accessible.List
        Accessible.name: qsTr("Differences")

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
                root.glance();
            else
                event.accepted = false;
        }

        delegate: Item {
            id: row

            required property int index
            required property string path
            required property bool folder
            required property string says
            // "state" is every Item's own: the row's is read from the model.
            required property var model
            required property string leftText
            required property string rightText
            required property url leftUrl
            required property url rightUrl
            readonly property int slash: row.path.lastIndexOf("/")

            width: rows.width
            height: Tokens.filesListRowHeight
            Accessible.role: Accessible.ListItem
            Accessible.name: qsTr("%1, %2", "an item of two folders compared, and what is said of it").arg(DisplayName.text(row.path)).arg(row.says)
            Accessible.selectable: true
            Accessible.selected: plate.selected
            Accessible.onPressAction: rows.currentIndex = row.index

            Rectangle {
                anchors.fill: plate
                radius: plate.radius
                visible: !plate.selected && row.index % 2 === 1
                color: Appearance.withAlpha(Appearance.colors.fill, Tokens.filesStripeOpacity)
            }
            SidebarRow {
                id: plate
                anchors.fill: parent
                anchors.leftMargin: Tokens.spacingXs
                anchors.rightMargin: Tokens.spacingXs
                selected: row.ListView.isCurrentItem
                // Qt counts a window active with the one it was opened from (BrowserWindow.childIsKey).
                keyLook: Appearance.looksKey(root, root.active && root.app.focusWindow !== root.browser)
            }
            Icon {
                id: symbol
                x: Tokens.spacingMd
                anchors.verticalCenter: parent.verticalCenter
                name: row.model.state === "unread" ? "exclamationmark-triangle" : row.folder ? "folder" : "document"
                size: Tokens.filesListIconSize
                color: plate.symbolColor
            }

            // The item, then the folder it is in: a path cut in its middle hides one of them.
            Cell {
                id: name
                x: symbol.x + symbol.width + Tokens.spacingSm
                width: Math.min(implicitWidth, row.width - 2 * root.sideWidth - Tokens.spacingMd - x)
                elide: Text.ElideMiddle
                text: DisplayName.text(row.path.substring(row.slash + 1))
                color: plate.textColor
            }
            Cell {
                x: name.x + name.width + Tokens.spacingSm
                width: Math.max(0, row.width - 2 * root.sideWidth - Tokens.spacingMd - x)
                visible: row.slash > 0 && width > Tokens.spacingLg
                elide: Text.ElideMiddle
                color: plate.secondaryColor
                text: row.slash > 0 ? qsTr("in %1", "the folder an item is in").arg(DisplayName.text(row.path.substring(0, row.slash))) : ""
                font.pixelSize: Tokens.typographyCaptionSize
            }
            Cell {
                visible: row.model.state !== "unread"
                x: row.width - 2 * root.sideWidth
                width: root.sideWidth - Tokens.spacingMd
                color: plate.secondaryColor
                text: row.leftText
            }
            Cell {
                x: row.width - root.sideWidth
                width: root.sideWidth - Tokens.spacingMd
                visible: row.model.state !== "unread"
                color: plate.secondaryColor
                text: row.rightText
            }
            Cell {
                visible: row.model.state === "unread"
                x: row.width - 2 * root.sideWidth
                width: 2 * root.sideWidth - Tokens.spacingMd
                color: plate.secondaryColor
                text: qsTr("Can’t be read: what it holds was not compared")
            }

            MouseArea {
                anchors.fill: parent
                onPressed: {
                    rows.forceActiveFocus();
                    rows.currentIndex = row.index;
                }
                onDoubleClicked: root.show()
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
        objectName: "compareState"
        anchors.centerIn: rows
        width: rows.width
        visible: !root.running && rows.count === 0
        alert: root.comparison.phase === "failed"
        glyph: root.comparison.phase === "failed" ? "exclamationmark-triangle" : "checkmark"
        text: root.comparison.phase === "failed" ? root.comparison.error : root.comparison.shown === "differences" ? qsTr("These folders hold the same.") : qsTr("No item is like this.")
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
            objectName: "compareSaid"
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
            objectName: "compareAgain"
            anchors.right: reveal.left
            anchors.rightMargin: Tokens.spacingSm
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("Compare Again")
            enabled: !root.running
            onClicked: root.comparison.again()
        }
        Button {
            id: reveal
            objectName: "compareReveal"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("Show in Folders")
            enabled: rows.currentItem !== null
            onClicked: root.show()
        }
    }
}
