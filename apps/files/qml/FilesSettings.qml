pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Files' settings (Ctrl+, ; docs/specs/files.md, "Settings"; FP-27, FP-31; cahier R-6.13.7, R-6.13.10): what opens and where, where the
// search field looks, the question about an extension, the places of the sidebar. Each choice applies at once, to every window, and
// follows what is changed elsewhere. How a folder looks is in View Options (ViewOptions.qml). Main.qml keeps one, over the window that
// asked for it.
Window {
    id: root

    required property var app
    // The BrowserWindow it was asked from: the folder it shows can be the one new windows open.
    required property var browser
    // ADR-0015: the window draws its own chrome (the titlebar style of grassfield-ui), as the card.
    property string gfChromeRole: "info"

    readonly property var tab: root.browser ? root.browser.tab : null

    title: qsTr("Files Settings")
    visible: true
    width: Tokens.filesSettingsWidth
    // As tall as its rows, never taller than its screen: they scroll then.
    height: Math.min(chrome.height + content.height + 2 * Tokens.spacingLg, Math.max(Tokens.filesSettingsMinHeight, Screen.desktopAvailableHeight - 2 * Tokens.spacingXl))
    minimumWidth: Tokens.filesSettingsWidth
    maximumWidth: Tokens.filesSettingsWidth
    color: Appearance.windowFill

    // Where new windows can open: the places everyone has, then the chosen folder when it is another one, then the folder shown.
    readonly property var startPlaces: {
        const list = [{url: "file://" + encodeURI(root.app.homePath), text: qsTr("Home")}];
        for (const place of root.app.places.standardPlaces) {
            if (place.kind === "recents" || place.kind === "folder" && !root.app.sameUrl(place.url, list[0].url))
                list.push({url: String(place.url), text: place.name});
        }
        const has = url => list.some(p => root.app.sameUrl(p.url, url));
        if (!has(root.app.newWindowUrl))
            list.push({url: String(root.app.newWindowUrl), text: root.placeName(root.app.newWindowUrl)});
        const shown = root.tab ? root.tab.url : "";
        if (root.app.sidebarCandidate(shown) && !has(shown))
            list.push({url: String(shown), text: qsTr("“%1”, the Folder Shown").arg(root.placeName(shown))});
        return list;
    }
    readonly property int startPlace: root.startPlaces.findIndex(p => root.app.sameUrl(p.url, root.app.newWindowUrl))

    onClosing: Qt.callLater(root.destroy)

    // Where a location is, in a word: the last part of its path.
    function placeName(url: url): string {
        const segments = root.app.pathSegments(url);
        return segments.length > 0 ? DisplayName.text(segments[segments.length - 1].label) : "";
    }

    Shortcut {
        sequences: [StandardKey.Close, "Escape"]
        enabled: root.app.focusWindow === root && !oldTrashSheet.shown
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

    component RowText: Text {
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyBodyLineHeight
        color: Appearance.colors.text
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyBodySize
    }

    // A group: its caption and its rows.
    component Group: Column {
        id: group
        property alias text: caption.text
        property alias detail: caption.detail
        width: content.width
        spacing: Tokens.spacingSm

        SectionHeader {
            id: caption
            width: group.width
        }
    }

    // A choice among a few: its question, then the pop-up button.
    component ChoiceRow: Item {
        id: choice
        property alias label: question.text
        property alias model: box.model
        property alias value: box.value
        property alias boxName: box.objectName
        property alias boxFocus: box.focus
        signal picked(string id)
        width: content.width
        height: Math.max(question.height, box.height)

        RowText {
            id: question
            anchors.verticalCenter: parent.verticalCenter
            width: box.x - Tokens.spacingMd
        }
        ComboBox {
            id: box
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Tokens.filesSettingsChoiceWidth
            accessibleName: choice.label
            onPicked: id => choice.picked(id)
        }
    }

    // A choice of yes or no.
    component SwitchRow: Item {
        id: line
        property alias label: name.text
        property alias checked: toggle.checked
        property alias switchName: toggle.objectName
        signal toggled(bool on)
        width: content.width
        height: Math.max(name.height, toggle.height)

        RowText {
            id: name
            anchors.verticalCenter: parent.verticalCenter
            width: toggle.x - Tokens.spacingMd
        }
        Toggle {
            id: toggle
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            accessibleName: line.label
            onToggled: on => line.toggled(on)
        }
    }

    // The Trash after 30 days: what is already older goes at once, so its number is said first (R-6.13.7).
    property bool countingTrash: false
    function askOldTrash(): void {
        root.countingTrash = true;
        root.app.countOldTrash();
    }

    Connections {
        target: root.app
        ignoreUnknownSignals: true
        function onOldTrashCounted(count: int): void {
            if (!root.countingTrash)
                return;
            root.countingTrash = false;
            oldTrashSheet.count = count;
            if (count === 0)
                root.app.removesOldTrash = true;
            else if (count > 0)
                oldTrashSheet.open();
        }
    }

    PageFlick {
        anchors.top: chrome.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        contentHeight: content.height + 2 * Tokens.spacingLg

        Column {
            id: content
            x: Tokens.spacingLg
            y: Tokens.spacingLg
            width: parent.width - 2 * Tokens.spacingLg
            spacing: Tokens.spacingLg

            Group {
                text: qsTr("Windows")

                ChoiceRow {
                    label: qsTr("When Files starts, open")
                    boxName: "settingsStart"
                    boxFocus: true
                    model: [{id: "last", text: qsTr("The Windows of Last Time")}, {id: "new", text: qsTr("A New Window")}]
                    value: root.app.restoresWindows ? "last" : "new"
                    onPicked: id => root.app.restoresWindows = id === "last"
                }
                ChoiceRow {
                    label: qsTr("New windows and tabs open in")
                    boxName: "settingsPlace"
                    model: root.startPlaces.map((p, i) => ({id: String(i), text: p.text}))
                    value: String(root.startPlace)
                    onPicked: id => root.app.newWindowUrl = root.startPlaces[Number(id)].url
                }
            }

            Group {
                text: qsTr("Search")

                ChoiceRow {
                    label: qsTr("The search field looks in")
                    boxName: "settingsSearch"
                    model: [{id: "home", text: qsTr("Home")}, {id: "folder", text: qsTr("The Folder Shown")}]
                    value: root.app.searchesFolder ? "folder" : "home"
                    onPicked: id => root.app.searchesFolder = id === "folder"
                }
            }

            Group {
                text: qsTr("Names")

                SwitchRow {
                    label: qsTr("Ask before a file’s extension changes")
                    switchName: "settingsExtension"
                    checked: root.app.warnsExtension
                    onToggled: on => root.app.warnsExtension = on
                }
            }

            Group {
                text: qsTr("Archives")

                ChoiceRow {
                    label: qsTr("Opening an archive")
                    boxName: "settingsArchives"
                    model: [{id: "expand", text: qsTr("Expands It")}, {id: "folder", text: qsTr("Shows What It Holds")}]
                    value: root.app.archivesAsFolders ? "folder" : "expand"
                    onPicked: id => root.app.archivesAsFolders = id === "folder"
                }
            }

            // Only where there is a Git to ask, and a sandbox to ask it in.
            Group {
                visible: root.app.hasGit
                text: qsTr("Git projects")
                detail: qsTr("A sign on what is new, modified, ready to commit or in conflict. Files only reads the project.")

                SwitchRow {
                    label: qsTr("Show what changed")
                    switchName: "settingsGit"
                    checked: root.app.showsGit
                    onToggled: on => root.app.showsGit = on
                }
            }

            // A dev session never touches the Trash (ADR-0011).
            Group {
                visible: !root.app.devSession
                text: qsTr("Trash")
                detail: qsTr("Once a day, while Files is open. What is deleted can’t be put back.")

                SwitchRow {
                    label: qsTr("Delete what has been there for more than 30 days")
                    switchName: "settingsOldTrash"
                    checked: root.app.removesOldTrash
                    onToggled: on => {
                        if (on)
                            root.askOldTrash();
                        else
                            root.app.removesOldTrash = false;
                    }
                }
            }

            Group {
                text: qsTr("Sidebar")
                detail: qsTr("The places Files lists itself. A folder of your own is added with File > Add to Sidebar, or dropped there.")

                Grid {
                    id: places
                    columns: 2
                    columnSpacing: Tokens.spacingLg
                    rowSpacing: Tokens.spacingXs
                    readonly property real columnWidth: (content.width - places.columnSpacing) / 2

                    Repeater {
                        model: root.app.places.standardPlaces.length

                        delegate: Item {
                            id: place
                            required property int index
                            readonly property var entry: root.app.places.standardPlaces[place.index] ?? null
                            width: places.columnWidth
                            height: box.height

                            CheckBox {
                                id: box
                                objectName: "settingsPlace" + place.index
                                width: Math.min(box.implicitWidth, place.width)
                                text: place.entry ? DisplayName.text(place.entry.name) : ""
                                checked: place.entry !== null && place.entry.shown
                                onToggled: {
                                    root.app.setPlaceShown(place.entry.url, box.checked);
                                    box.checked = Qt.binding(() => place.entry !== null && place.entry.shown);
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Sheet {
        id: oldTrashSheet
        objectName: "oldTrashSheet"
        property int count: 0
        title: oldTrashSheet.count === 1 ? qsTr("Delete 1 Item from the Trash?") : qsTr("Delete %n Items from the Trash?", "", oldTrashSheet.count)
        message: oldTrashSheet.count === 1 ? qsTr("It has been there for more than 30 days. You can’t undo this action.") : qsTr("They have been there for more than 30 days. You can’t undo this action.")
        confirmText: qsTr("Delete")
        destructive: true
        keepsKeyboard: true
        confirmHandler: () => {
            root.app.removesOldTrash = true;
            return "";
        }
    }
}
