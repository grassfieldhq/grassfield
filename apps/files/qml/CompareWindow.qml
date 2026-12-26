pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Two folders and what differs in all they hold (docs/specs/files.md, "Comparing two folders"; src/foldercompare.h): a row for each item that
// is only in one of them, newer in one of them, or different, with its date and size in both. Return shows the item in its folders, Space
// glances at both. With a choice of what they should become ("Synchronising two folders"), a sign between the two says what happens to each item;
// Left, Right or a click changes it, and nothing is done before Synchronize.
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
    // What the folders should become is chosen: the signs, the plan and Synchronize are there.
    readonly property bool deciding: root.comparison.aim !== "compare"
    readonly property var plan: root.comparison.plan
    readonly property real signWidth: root.deciding ? Tokens.filesCompareSignWidth : 0
    readonly property real leftX: root.width - 2 * root.sideWidth - root.signWidth
    readonly property real signX: root.width - root.sideWidth - root.signWidth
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

    // The current row, for its own properties: an Item to qmllint otherwise.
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

    // How many items in the plan, of a kind: "added", "replaced", "removed".
    function planned(kind: string): int {
        return root.plan.left[kind] + root.plan.right[kind];
    }

    function synchronize(): void {
        if (root.plan.items === 0 || root.comparison.busy || root.running)
            return;
        if (root.planned("replaced") + root.planned("removed") === 0) {
            root.app.synchronize(root.comparison);
            return;
        }
        // What goes, where, and whether it can come back.
        const lines = [];
        for (const side of [{name: root.leftName, change: root.plan.left}, {name: root.rightName, change: root.plan.right}]) {
            const c = side.change;
            if (c.replaced > 0)
                lines.push(c.replaced === 1 ? qsTr("In “%1”, 1 item is replaced.").arg(side.name) : qsTr("In “%1”, %n items are replaced.", "", c.replaced).arg(side.name));
            if (c.newer > 0)
                lines.push(c.newer === 1 ? qsTr("1 of them is newer than what replaces it.") : qsTr("%n of them are newer than what replaces them.", "", c.newer));
            if (c.removed > 0)
                lines.push(c.removed === 1 ? qsTr("In “%1”, 1 item is removed.").arg(side.name) : qsTr("In “%1”, %n items are removed.", "", c.removed).arg(side.name));
            if (c.replaced + c.removed > 0)
                lines.push(c.server ? qsTr("There is no Trash there: this can’t be undone.") : c.replaced + c.removed === 1 ? qsTr("It goes to the Trash.") : qsTr("They go to the Trash."));
        }
        confirmSheet.message = lines.join(" ");
        confirmSheet.destructive = (root.plan.left.server && root.plan.left.replaced + root.plan.left.removed > 0) || (root.plan.right.server && root.plan.right.replaced + root.plan.right.removed > 0);
        confirmSheet.open();
    }

    Shortcut {
        sequences: [StandardKey.Close, "Escape"]
        enabled: root.app.focusWindow === root && !confirmSheet.shown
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
            enabled: !root.running && !root.comparison.busy && root.comparison.phase !== "failed"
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
            enabled: root.comparison.canReadContents && !root.comparison.busy
            text: qsTr("Read files of the same size")
            checked: root.comparison.contents
            onToggled: {
                root.comparison.contents = contents.checked;
                contents.checked = Qt.binding(() => root.comparison.contents);
            }

            HoverHandler {
                id: contentsHover
            }
            SignTip {
                sign: contents
                wanted: contentsHover.hovered
                text: root.comparison.canReadContents ? qsTr("Two files that hold the same are the same, whatever their dates") : qsTr("Only for folders of this computer")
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
            width: root.leftX - 2 * Tokens.spacingMd
            text: qsTr("Name")
        }
        Caption {
            objectName: "leftCaption"
            x: root.leftX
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
            visible: root.running || root.comparison.busy
            indeterminate: root.comparison.percent < 0
            value: Math.max(0, root.comparison.percent) / 100
            accessibleName: root.said
        }
    }

    // The sentence at the foot of the window.
    readonly property string said: {
        const c = root.comparison;
        if (c.busy)
            return qsTr("Synchronizing…");
        if (c.phase === "listing")
            return c.found === 0 ? qsTr("Looking through the folders…") : c.found === 1 ? qsTr("Looking through the folders… 1 item") : qsTr("Looking through the folders… %Ln items", "", c.found);
        if (c.phase === "comparing")
            return c.percent >= 0 ? qsTr("Reading the files… %1%").arg(c.percent) : qsTr("Comparing…");
        if (c.phase === "failed")
            return "";
        if (root.deciding) {
            if (root.plan.items === 0)
                return qsTr("Nothing to synchronize.");
            const parts = [];
            const added = root.planned("added");
            const replaced = root.planned("replaced");
            const removed = root.planned("removed");
            if (added > 0)
                parts.push(added === 1 ? qsTr("1 item to copy") : qsTr("%n items to copy", "", added));
            if (replaced > 0)
                parts.push(replaced === 1 ? qsTr("1 to replace") : qsTr("%n to replace", "", replaced));
            if (removed > 0)
                parts.push(removed === 1 ? qsTr("1 to remove") : qsTr("%n to remove", "", removed));
            return root.plan.bytes > 0 ? qsTr("%1: %2", "what will be copied and removed, what it weighs").arg(parts.join(", ")).arg(root.plan.size) : parts.join(", ");
        }
        return c.counts.same === 0 ? qsTr("No item is the same in both.") : c.counts.same === 1 ? qsTr("1 item is the same in both.") : qsTr("%Ln items are the same in both.", "", c.counts.same);
    }

    ListView {
        id: rows
        objectName: "compareRows"
        anchors.top: captions.bottom
        anchors.bottom: decision.top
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
            else if (plain && root.deciding && (event.key === Qt.Key_Left || event.key === Qt.Key_Right))
                root.comparison.turn(rows.currentIndex, event.key === Qt.Key_Left ? -1 : 1);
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
            required property string take
            required property string takeText
            readonly property int slash: row.path.lastIndexOf("/")

            width: rows.width
            height: Tokens.filesListRowHeight
            Accessible.role: Accessible.ListItem
            Accessible.name: {
                const said = qsTr("%1, %2", "an item of two folders compared, and what is said of it").arg(DisplayName.text(row.path)).arg(row.says);
                return row.takeText === "" ? said : qsTr("%1, %2", "an item of two folders compared, and what is said of it").arg(said).arg(row.takeText);
            }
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
                width: Math.min(implicitWidth, root.leftX - Tokens.spacingMd - x)
                elide: Text.ElideMiddle
                text: DisplayName.text(row.path.substring(row.slash + 1))
                color: plate.textColor
            }
            Cell {
                x: name.x + name.width + Tokens.spacingSm
                width: Math.max(0, root.leftX - Tokens.spacingMd - x)
                visible: row.slash > 0 && width > Tokens.spacingLg
                elide: Text.ElideMiddle
                color: plate.secondaryColor
                text: row.slash > 0 ? qsTr("in %1", "the folder an item is in").arg(DisplayName.text(row.path.substring(0, row.slash))) : ""
                font.pixelSize: Tokens.typographyCaptionSize
            }
            Cell {
                visible: row.model.state !== "unread"
                x: root.leftX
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
                x: root.leftX
                width: 2 * root.sideWidth + root.signWidth - Tokens.spacingMd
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
            // What happens to it, between the two: an arrow to the folder that gets it, a bin where it is removed, a dash when it is left alone.
            Item {
                id: take
                visible: row.take !== ""
                x: root.signX
                width: root.signWidth - Tokens.spacingMd
                height: row.height

                Rectangle {
                    anchors.fill: parent
                    radius: plate.radius
                    visible: signMouse.containsMouse && !plate.selected
                    color: Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity)
                }
                Icon {
                    objectName: "takeSign"
                    anchors.centerIn: parent
                    name: row.take === "right" ? "arrow-right" : row.take === "left" ? "arrow-left" : row.take === "remove" ? "trash" : "minus"
                    size: Tokens.filesListIconSize
                    color: row.take === "nothing" ? plate.secondaryColor : plate.textColor
                }
                MouseArea {
                    id: signMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !root.comparison.busy
                    onClicked: {
                        rows.forceActiveFocus();
                        rows.currentIndex = row.index;
                        root.comparison.turn(row.index, 0);
                    }
                }
                SignTip {
                    sign: take
                    wanted: signMouse.containsMouse
                    text: row.takeText
                }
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

    // What the two folders should become, and what goes with it.
    Item {
        id: decision
        anchors.bottom: foot.top
        x: Tokens.spacingMd
        width: parent.width - 2 * x
        height: aim.height + 2 * Tokens.spacingSm

        Rectangle {
            x: -decision.x
            width: root.width
            height: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)
            color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
        }
        ComboBox {
            id: aim
            objectName: "compareAim"
            anchors.verticalCenter: parent.verticalCenter
            enabled: !root.comparison.busy && root.comparison.phase !== "failed"
            accessibleName: qsTr("Synchronize")
            model: [
                {id: "compare", text: qsTr("Only compare")},
                {id: "both", text: qsTr("Bring both up to date")},
                {id: "likeLeft", text: qsTr("Make the right one like the left one")},
                {id: "likeRight", text: qsTr("Make the left one like the right one")}
            ]
            value: root.comparison.aim
            onPicked: id => root.comparison.aim = id
        }
        CheckBox {
            id: removes
            objectName: "compareRemoves"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: root.comparison.aim === "likeLeft" || root.comparison.aim === "likeRight"
            enabled: !root.comparison.busy
            text: qsTr("Also remove what only “%1” has").arg(root.comparison.aim === "likeRight" ? root.leftName : root.rightName)
            checked: root.comparison.removes
            onToggled: {
                root.comparison.removes = removes.checked;
                removes.checked = Qt.binding(() => root.comparison.removes);
            }
        }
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
            enabled: !root.running && !root.comparison.busy
            onClicked: root.comparison.again()
        }
        Button {
            id: reveal
            objectName: "compareReveal"
            anchors.right: go.visible ? go.left : parent.right
            anchors.rightMargin: go.visible ? Tokens.spacingSm : 0
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("Show in Folders")
            enabled: rows.currentItem !== null
            onClicked: root.show()
        }
        Button {
            id: go
            objectName: "compareGo"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: root.deciding
            primary: true
            text: root.planned("replaced") + root.planned("removed") > 0 ? qsTr("Synchronize…") : qsTr("Synchronize")
            enabled: root.plan.items > 0 && !root.running && !root.comparison.busy
            onClicked: root.synchronize()
        }
    }

    Sheet {
        id: confirmSheet
        objectName: "compareSheet"
        title: qsTr("Synchronize these folders?")
        confirmText: qsTr("Synchronize")
        focusBack: rows
        confirmHandler: () => {
            root.app.synchronize(root.comparison);
            return "";
        }
    }
}
