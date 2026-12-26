pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Grassfield.Ui

// Rename N Items (docs/specs/files.md, "Renaming several items"): Replace Text, Add Text, Format or Change Case, with every name and the one it
// gets under the options (src/renamebatch.h). Nothing is renamed before Rename, then all of them or none, as one step of Undo.
Sheet {
    id: root

    required property var app
    property var batch: null
    property var folder: null

    title: qsTr("Rename %n Items", "", root.batch ? root.batch.count : 0)
    confirmText: qsTr("Rename")
    panelWidth: Tokens.filesRenameSheetWidth
    confirmEnabled: root.batch !== null && root.batch.ready && root.batch.changes > 0 && root.batch.problem === ""
    confirmHandler: () => root.app.renameTo(root.batch.urls, root.batch.names, root.folder)
    onShownChanged: {
        if (!root.shown)
            root.batch = null;
    }

    function start(urls: var, folder: var): void {
        root.folder = folder;
        mode.value = "0";
        find.text = "";
        replaceWith.text = "";
        expression.checked = false;
        matchCase.checked = true;
        root.part = "0";
        add.text = "";
        custom.text = "";
        first.text = "1";
        root.batch = root.app.renameBatch(urls, folder);
        names.positionViewAtBeginning();
        root.open();
        find.forceActiveFocus();
    }

    Binding {
        target: root.batch
        when: root.batch !== null
        property: "options"
        value: root.options
    }

    // What changes and where the added text goes: one answer for the kinds that ask it.
    property string part: "0"
    property string where: "0"
    readonly property var options: ({
        mode: parseInt(mode.value), find: find.text, replaceWith: replaceWith.text, expression: expression.checked, matchCase: matchCase.checked,
        part: parseInt(root.part), addText: add.text, where: parseInt(root.where), format: parseInt(format.value), customFormat: custom.text,
        startAt: parseInt(first.text) || 0, letters: parseInt(letters.value)
    })
    readonly property bool byTaken: mode.value === "2" && format.value === "3"

    component PartChoice: ComboBox {
        accessibleName: qsTr("Part of the Name")
        model: [{id: "0", text: qsTr("in the name")}, {id: "1", text: qsTr("in the extension")}, {id: "2", text: qsTr("in both")}]
        value: root.part
        onPicked: id => root.part = id
    }
    component WhereChoice: ComboBox {
        accessibleName: qsTr("Where")
        model: [{id: "0", text: qsTr("after name")}, {id: "1", text: qsTr("before name")}]
        value: root.where
        onPicked: id => root.where = id
    }

    Column {
        width: parent.width
        spacing: Tokens.spacingSm

        ComboBox {
            id: mode
            accessibleName: qsTr("Rename")
            model: [{id: "0", text: qsTr("Replace Text")}, {id: "1", text: qsTr("Add Text")}, {id: "2", text: qsTr("Format")}, {id: "3", text: qsTr("Change Case")}]
            value: "0"
            onPicked: id => mode.value = id
        }

        // Replace Text
        Row {
            visible: mode.value === "0"
            spacing: Tokens.spacingSm
            TextField {
                id: find
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.filesCriteriaValueWidth
                placeholderText: qsTr("Find")
                accessibleName: qsTr("Find")
            }
            TextField {
                id: replaceWith
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.filesCriteriaValueWidth
                placeholderText: qsTr("Replace with")
                accessibleName: qsTr("Replace with")
            }
            PartChoice {}
        }
        Row {
            visible: mode.value === "0"
            spacing: Tokens.spacingLg
            CheckBox {
                id: matchCase
                text: qsTr("Match case")
            }
            CheckBox {
                id: expression
                text: qsTr("Regular expression")
            }
            Text {
                textFormat: Text.PlainText
                visible: expression.checked
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("%1 is what the first parentheses found").arg("\\1")
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
            }
        }

        // Add Text
        Row {
            visible: mode.value === "1"
            spacing: Tokens.spacingSm
            TextField {
                id: add
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.filesCriteriaValueWidth
                placeholderText: qsTr("Text")
                accessibleName: qsTr("Text to add")
            }
            WhereChoice {}
        }

        // Format
        Row {
            visible: mode.value === "2"
            spacing: Tokens.spacingSm
            ComboBox {
                id: format
                accessibleName: qsTr("Name Format")
                model: [{id: "0", text: qsTr("Name and Index")}, {id: "1", text: qsTr("Name and Counter")}, {id: "2", text: qsTr("Name and Date")}, {id: "3", text: qsTr("Name and Date Taken")}]
                value: "0"
                onPicked: id => format.value = id
            }
            WhereChoice {}
        }
        Row {
            visible: mode.value === "2"
            spacing: Tokens.spacingSm
            TextField {
                id: custom
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.filesCriteriaValueWidth
                placeholderText: qsTr("Custom Format")
                accessibleName: qsTr("Custom Format")
            }
            TextField {
                id: first
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.filesCriteriaValueWidth / 2
                visible: format.value === "0" || format.value === "1"
                placeholderText: qsTr("Start at")
                accessibleName: qsTr("Start numbers at")
                inputMethodHints: Qt.ImhDigitsOnly
                validator: IntValidator {
                    bottom: 0
                }
            }
        }

        // Change Case
        Row {
            visible: mode.value === "3"
            spacing: Tokens.spacingSm
            ComboBox {
                id: letters
                accessibleName: qsTr("Letters")
                model: [{id: "0", text: qsTr("all small")}, {id: "1", text: qsTr("ALL CAPITALS")}, {id: "2", text: qsTr("Each Word Capitalized")}, {id: "3", text: qsTr("First letter capitalized")}]
                value: "0"
                onPicked: id => letters.value = id
            }
            PartChoice {}
        }

        // Every name, and the one it gets.
        Rectangle {
            width: parent.width
            height: Tokens.filesRenameSheetRows * Tokens.filesListRowHeight + 2 * Tokens.spacingXs
            radius: Tokens.radiusControl
            color: Appearance.dark ? Appearance.withAlpha(Appearance.colors.fill, Appearance.fillOpacity) : Appearance.colors.windowBackground

            ListView {
                id: names
                objectName: "names"
                anchors.fill: parent
                anchors.margins: Tokens.spacingXs
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                activeFocusOnTab: true
                currentIndex: -1
                highlightMoveDuration: 0 // literal-ok: a list under the keyboard does not slide
                model: root.batch
                Accessible.role: Accessible.List
                Accessible.name: qsTr("New Names")
                onActiveFocusChanged: {
                    if (names.activeFocus && names.currentIndex < 0)
                        names.currentIndex = 0;
                }

                Keys.onPressed: event => {
                    const page = Math.max(1, Math.floor(names.height / Tokens.filesListRowHeight) - 1);
                    const to = event.key === Qt.Key_Home ? 0 : event.key === Qt.Key_End ? names.count - 1 : event.key === Qt.Key_PageUp ? Math.max(0, names.currentIndex - page) : event.key === Qt.Key_PageDown ? Math.min(names.count - 1, names.currentIndex + page) : -1;
                    event.accepted = to >= 0;
                    if (to >= 0)
                        names.currentIndex = to;
                }

                delegate: Item {
                    id: row
                    required property string from
                    required property string to
                    required property bool changes
                    required property string problem
                    readonly property bool current: names.activeFocus && row.ListView.isCurrentItem
                    readonly property real half: (row.width - arrow.width - 4 * Tokens.spacingXs) / 2
                    width: names.width
                    height: Tokens.filesListRowHeight
                    Accessible.role: Accessible.ListItem
                    Accessible.name: row.problem !== "" ? row.problem : row.changes ? qsTr("%1 becomes %2").arg(row.from).arg(row.to) : qsTr("%1 keeps its name").arg(row.from)

                    Rectangle {
                        anchors.fill: parent
                        radius: Tokens.radiusControl
                        visible: row.current
                        color: Appearance.colors.selection
                    }
                    ElidedText {
                        textFormat: Text.PlainText
                        x: Tokens.spacingXs
                        width: row.half
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideMiddle
                        text: row.from
                        color: row.current ? Appearance.colors.selectionText : Appearance.windowSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyBodySize
                    }
                    Icon {
                        id: arrow
                        x: row.half + 2 * Tokens.spacingXs
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.changes || row.problem !== ""
                        name: row.problem !== "" ? "exclamationmark-triangle" : "chevron-right"
                        size: Tokens.typographyBodySize
                        color: row.current ? Appearance.colors.selectionText : row.problem !== "" ? Appearance.colors.text : Appearance.windowSecondary
                    }
                    ElidedText {
                        textFormat: Text.PlainText
                        x: arrow.x + arrow.width + Tokens.spacingXs
                        width: row.half
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideMiddle
                        text: row.to
                        visible: row.changes || row.problem !== ""
                        color: row.current ? Appearance.colors.selectionText : Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyBodySize
                    }
                }
            }
            ScrollBar {
                flickable: names
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
            }
        }

        Text {
            objectName: "summary"
            textFormat: Text.PlainText
            width: parent.width
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: PixelGrid.snapUp(Tokens.typographyCaptionLineHeight, root.pixelRatio)
            text: {
                const b = root.batch;
                if (!b)
                    return "";
                if (b.problem !== "")
                    return b.problem;
                if (!b.ready)
                    return qsTr("Reading the dates of the pictures…");
                if (b.changes === 0)
                    return qsTr("No name changes.");
                const said = [b.changes === 1 ? qsTr("1 name changes.") : qsTr("%n names change.", "", b.changes)];
                if (b.extensions > 0)
                    said.push(b.extensions === 1 ? qsTr("1 extension changes: its file may open with another application.") : qsTr("%n extensions change: these files may open with another application.", "", b.extensions));
                if (root.byTaken && b.modified > 0)
                    said.push(b.modified === 1 ? qsTr("1 item doesn’t say when it was taken: it gets the date of its last change.") : qsTr("%n items don’t say when they were taken: they get the date of their last change.", "", b.modified));
                return said.join(" ");
            }
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
        }
    }
}
