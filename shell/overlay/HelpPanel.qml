pragma ComponentBehavior: Bound
import qs.platform
import qs.jose
import qs.lib
import qs.services
import QtQuick
import QtQuick.Window
import Quickshell.Io
import Grassfield.Ui
import "../services/PopupKinds.js" as PopupKinds

// Help (the Grassfield menu, Search; docs/specs/menubar.md): a short guide in the product, read without a network. Its topics at the
// left, the page of the chosen one at the right: a few sentences, the keys of the session for it (SessionKeys.qml, as the
// Keyboard Shortcuts sheet) and, where it helps, a button that does it. Payload: {page} opens on that topic.
// Keyboard: Up and Down choose a topic, Page Up and Page Down scroll the page, Tab reaches its button, Esc closes.
Dialog {
    id: root

    title: qsTr("Help")
    sheet: true
    panelWidth: Math.min(Tokens.panelHelpWidth, (root.Window.width > 0 ? root.Window.width : Infinity) - 2 * Tokens.panelPopupMargin)
    onRejected: Popups.close()

    readonly property var pages: guide.pages
    property int index: 0
    readonly property var page: root.pages[root.index]

    HelpPages {
        id: guide
    }

    SessionKeys {
        id: sessionKeys
    }
    // [{title, keys: [text]}] of every action, by its description.
    readonly property var actions: Bindings.actions(sessionKeys.list, t => qsTranslate("Bindings", t), k => MenuShortcut.label(k, Appearance.shortcutStyle))
    readonly property var keyRows: root.page.keys.map(k => root.actions[k]).filter(a => a !== undefined)

    // What the sheet is tall without its page (constant once laid out): the page gives way on a small screen.
    property real chrome: 0
    onHeightChanged: root.chrome = root.height - body.height

    function choose(at: int): void {
        root.index = Math.max(0, Math.min(root.pages.length - 1, at));
        // The ends with their margin, any other row whole.
        if (root.index === 0)
            topics.contentY = topics.originY - topics.topMargin;
        else if (root.index === root.pages.length - 1)
            topics.contentY = Math.max(topics.originY - topics.topMargin, topics.originY + topics.contentHeight + topics.bottomMargin - topics.height);
        else
            topics.positionViewAtIndex(root.index, ListView.Contain);
        pageView.contentY = 0;
    }

    Component.onCompleted: {
        const at = root.pages.findIndex(p => p.id === Popups.data.page);
        root.choose(at < 0 ? 0 : at);
        session.running = true;
    }

    // ---- Go back to Omarchy: the session that opens at the next login (packaging/bin/grassfield-login, a choice of this account). ----
    // "grassfield", "omarchy", or "" while it is not known (the program is not there: the page keeps its words, without a button).
    property string nextSession: ""

    Process {
        id: session
        property string wanted: ""
        command: session.wanted === "" ? ["grassfield-login", "get"] : ["sh", "-c", "grassfield-login set \"$1\" && grassfield-login get", "sh", session.wanted]
        stdout: StdioCollector {
            onStreamFinished: root.nextSession = /^(grassfield|omarchy)$/.test(text.trim().split("\n").pop()) ? text.trim().split("\n").pop() : root.nextSession
        }
    }

    function chooseSession(name: string): void {
        if (session.running)
            return;
        if (Mode.dev) {
            console.info("dev guard: the session of the next login is not changed");
            return;
        }
        session.wanted = name;
        session.running = true;
    }

    readonly property string projectPage: "https://github.com/grassfieldhq/grassfield/issues"

    // The buttons of the page shown: [{id, text}].
    readonly property var pageActions: {
        switch (root.page.action ?? "") {
        case "jose":
            return [{id: "jose", text: qsTr("Ask José…")}];
        case "settings":
            return [{id: "settings", text: qsTr("Open Settings")}];
        case "problem":
            return [{id: "about", text: qsTr("Open About")}, {id: "project", text: qsTr("Open the Project’s Page")}];
        case "omarchy":
            return root.nextSession === "omarchy" ? [{id: "stay", text: qsTr("Keep Grassfield")}, {id: "logout", text: qsTr("Log Out…")}]
                : root.nextSession === "grassfield" ? [{id: "leave", text: qsTr("Open Omarchy at the Next Login")}] : [];
        }
        return [];
    }

    function act(id: string): void {
        switch (id) {
        case "settings":
            Popups.close();
            SettingsApp.open("grassfield-overlay");
            break;
        // Her panel takes the sheet's place.
        case "jose":
            Jose.show();
            break;
        case "about":
            Popups.close();
            SettingsApp.openSection("about");
            break;
        case "project":
            Popups.close();
            Apps.openDetached(["xdg-open", root.projectPage]);
            break;
        case "leave":
            root.chooseSession("omarchy");
            break;
        case "stay":
            root.chooseSession("grassfield");
            break;
        case "logout":
            Popups.confirm(qsTranslate("SystemMenu", "Are you sure you want to quit all apps and log out?"), "", qsTranslate("SystemMenu", "Log Out"), "logout", {}, true);
            break;
        }
    }

    content: [
        Item {
            id: body

            width: parent ? parent.width : 0
            height: PopupKinds.listRoom({wanted: Tokens.panelHelpHeight, least: 6 * Tokens.menuItemHeight, output: root.Window.height > 0 ? root.Window.height : Infinity, bar: Tokens.menubarHeight, margin: Tokens.panelPopupMargin, chrome: root.chrome})

            // The topics.
            ListView {
                id: topics
                objectName: "helpTopics"

                readonly property real rowHeight: Tokens.sidebarRowHeight

                // Room round the rows for the focus ring, which the list would cut; the glyphs stand under the title's first letter.
                x: -2 * Tokens.spacingSm
                width: Tokens.panelHelpTopicsWidth + 2 * Tokens.spacingSm
                height: parent.height
                topMargin: Tokens.spacingSm
                bottomMargin: Tokens.spacingSm
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                focus: true
                activeFocusOnTab: true
                model: root.pages
                currentIndex: root.index
                highlightFollowsCurrentItem: false
                Accessible.role: Accessible.List
                Accessible.name: qsTr("Topics")
                Keys.onUpPressed: root.choose(root.index - 1)
                Keys.onDownPressed: root.choose(root.index + 1)
                Keys.onPressed: event => {
                    const by = {[Qt.Key_PageDown]: 1, [Qt.Key_PageUp]: -1}[event.key];
                    if (event.key === Qt.Key_Home || event.key === Qt.Key_End)
                        root.choose(event.key === Qt.Key_Home ? 0 : root.pages.length - 1);
                    else if (by !== undefined)
                        pageView.scroll(by * (pageView.height - Tokens.spacingXl));
                    else
                        return;
                    event.accepted = true;
                }

                KeyFocus {
                    id: topicsFocus
                    target: topics
                    pointer: Popups.openedByPointer
                }

                delegate: Item {
                    id: topic

                    required property var modelData
                    required property int index
                    readonly property bool current: topic.index === root.index

                    // The list places its rows at its own edge: the inset is inside them.
                    width: topics.width
                    height: topics.rowHeight
                    Accessible.role: Accessible.ListItem
                    Accessible.name: topic.modelData.title
                    Accessible.selected: topic.current
                    Accessible.onPressAction: root.choose(topic.index)

                    HoverInk {
                        anchors.fill: undefined
                        x: Tokens.spacingSm
                        width: Tokens.panelHelpTopicsWidth
                        height: parent.height
                        radius: Tokens.radiusHighlight
                        hovered: rowMouse.containsMouse && !topic.current
                    }

                    Rectangle {
                        x: Tokens.spacingSm
                        width: Tokens.panelHelpTopicsWidth
                        height: parent.height
                        radius: Tokens.radiusHighlight
                        color: Appearance.colors.selection
                        visible: topic.current

                        FocusRing {
                            visible: topicsFocus.active
                        }
                    }

                    Icon {
                        id: glyph
                        x: 2 * Tokens.spacingSm
                        anchors.verticalCenter: parent.verticalCenter
                        size: Tokens.menuIconSize
                        name: topic.modelData.icon
                        followsText: false
                        color: topic.current ? Appearance.colors.selectionText : Appearance.colors.textSecondary
                    }

                    ElidedText {
                        x: glyph.x + glyph.width + Tokens.spacingSm
                        width: parent.width - x - 2 * Tokens.spacingSm
                        anchors.verticalCenter: parent.verticalCenter
                        text: topic.modelData.title
                        color: topic.current ? Appearance.colors.selectionText : Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyBodySize
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            root.choose(topic.index);
                            topics.forceActiveFocus(Qt.MouseFocusReason);
                        }
                    }
                }
            }

            // The page.
            Flickable {
                id: pageView

                function scroll(by: real): void {
                    contentY = Math.max(0, Math.min(Math.max(0, contentHeight - height), contentY + by));
                }

                anchors.left: topics.right
                anchors.leftMargin: Tokens.spacingLg
                anchors.right: parent.right
                height: parent.height
                contentWidth: width
                contentHeight: pageColumn.height
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                FocusInView {
                    view: pageView
                }

                Column {
                    id: pageColumn
                    width: pageView.width - (pageBar.visible ? pageBar.width : 0)
                    spacing: Tokens.spacingMd
                    Accessible.role: Accessible.Grouping
                    Accessible.name: root.page.title

                    // Her page shows who she is (Q-195).
                    JosePortrait {
                        objectName: "helpPortrait"
                        scarf: Settings.joseScarf
                        visible: root.page.id === "jose"
                        size: Tokens.josePortraitLargeSize
                    }

                    Text {
                        width: parent.width
                        text: root.page.title
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        color: Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyTitleSize
                        font.weight: Tokens.typographyTitleWeight
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.typographyTitleLineHeight
                        Accessible.role: Accessible.Heading
                        Accessible.name: text
                    }

                    Repeater {
                        model: root.page.text

                        Text {
                            required property string modelData

                            width: pageColumn.width
                            // The command to type stays in one piece: a line that broke at its hyphen would leave the reader in doubt.
                            text: modelData.replace("grassfield-login set grassfield", "grassfield\u2011login\u00a0set\u00a0grassfield")
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            color: Appearance.colors.text
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyBodySize
                            lineHeightMode: Text.FixedHeight
                            lineHeight: Tokens.typographyBodyLineHeight
                            Accessible.role: Accessible.StaticText
                            Accessible.name: text
                        }
                    }

                    // The keys of the page, in the device's style.
                    Column {
                        width: parent.width
                        visible: root.keyRows.length > 0

                        Rectangle {
                            width: parent.width
                            height: PixelGrid.hairline(PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
                            color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
                        }

                        Repeater {
                            model: root.keyRows

                            Item {
                                id: keyRow

                                required property var modelData

                                width: pageColumn.width
                                height: Math.max(Tokens.menuItemHeight, what.implicitHeight + Tokens.spacingSm)
                                Accessible.role: Accessible.StaticText
                                Accessible.name: keyRow.modelData.title + ", " + keyRow.modelData.keys.join(", ")

                                Text {
                                    id: what
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - chord.width - Tokens.spacingLg
                                    text: keyRow.modelData.title
                                    textFormat: Text.PlainText
                                    wrapMode: Text.Wrap
                                    color: Appearance.colors.textSecondary
                                    font.family: Appearance.fontFamily
                                    font.pixelSize: Tokens.typographyBodySize
                                    lineHeightMode: Text.FixedHeight
                                    lineHeight: Tokens.typographyBodyLineHeight
                                    Accessible.ignored: true
                                }

                                Text {
                                    id: chord
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: parent.right
                                    text: keyRow.modelData.keys.join("  ")
                                    textFormat: Text.PlainText
                                    // The action's line, so that both stand on one baseline.
                                    lineHeightMode: Text.FixedHeight
                                    lineHeight: Tokens.typographyBodyLineHeight
                                    color: Appearance.colors.text
                                    font.family: Appearance.fontFamily
                                    font.pixelSize: Tokens.typographyBodySize
                                    font.weight: Tokens.typographyTitleWeight
                                    Accessible.ignored: true
                                }
                            }
                        }
                    }

                    // What was chosen, in words, before the buttons that change it.
                    Text {
                        objectName: "helpSession"
                        width: parent.width
                        visible: root.page.id === "omarchy" && root.nextSession === "omarchy"
                        text: qsTr("Omarchy opens at the next login.")
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        color: Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyBodySize
                        font.weight: Tokens.typographyTitleWeight
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.typographyBodyLineHeight
                    }

                    Flow {
                        width: parent.width
                        spacing: Tokens.spacingSm
                        visible: root.pageActions.length > 0

                        Repeater {
                            model: root.pageActions

                            Button {
                                required property var modelData

                                text: modelData.text
                                onClicked: root.act(modelData.id)
                            }
                        }
                    }
                }
            }

            ScrollBar {
                id: pageBar
                flickable: pageView
                anchors.right: parent.right
                height: parent.height
            }
        }
    ]

    buttons: [
        Button {
            text: qsTr("Done")
            primary: true
            onClicked: Popups.close()
        }
    ]
}
