pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// A pane (docs/specs/terminal.md TM3, TM7 to TM16, TM32): the view of one session and what lies over it: its scroll bar, its shade while
// another pane has the keyboard, the address under the pointer, why its program ended, the drop ring. The view is the app's own
// type (src/terminalview.h), made by name: the linter and the unit tests do without it.
FocusScope {
    id: root

    // TerminalTab.qml, and the backend's session.
    required property var tab
    required property var session
    // The view, null where its type is not there.
    property var view: null

    readonly property var manager: root.tab.manager
    readonly property var win: root.tab.win
    readonly property var settings: root.manager.settings
    readonly property var colors: root.manager.colors
    // The pane its tab gives the keyboard to.
    readonly property bool current: root.tab.session === root.session
    readonly property bool key: root.current && (root.win?.keyLook ?? false)
    // Somebody looks at it: it is in view in the window that has the keyboard.
    readonly property bool seen: root.visible && root.tab.visible && (root.win?.keyLook ?? false)
    readonly property real textSize: root.manager.textSize(root.session.textSteps) * Appearance.textScale
    readonly property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real hairline: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)

    onSeenChanged: root.session.seen = root.seen
    onActiveFocusChanged: {
        if (root.activeFocus)
            root.tab.session = root.session;
    }
    // The view lets go of Tab once its program has ended: the button there is what comes next (TM31, TM32).
    Keys.enabled: ended.visible
    Keys.onTabPressed: again.forceActiveFocus(Qt.TabFocusReason)
    Keys.onBacktabPressed: again.forceActiveFocus(Qt.BacktabFocusReason)
    Accessible.role: Accessible.Pane
    Accessible.name: DisplayName.text(root.session.title)

    Component.onCompleted: {
        root.session.seen = root.seen;
        let view = null;
        try {
            // With a role of its own a screen reader finds it in the pane, and is told that the keyboard is there (TM31).
            view = Qt.createQmlObject("import QtQuick\nimport Grassfield.Terminal\nTerminalView { Accessible.role: Accessible.Terminal }", root, "TerminalView");
        } catch (e) {
            return;
        }
        // Its properties follow these (the type is the app's: named, not known to the linter).
        const follow = {
            width: () => root.width,
            height: () => root.height,
            families: () => [root.settings["text.family"], Tokens.typographyMonoFamily].filter(f => f !== ""),
            fontSize: () => root.textSize,
            lineHeight: () => root.settings["text.lineHeight"] || Tokens.terminalLineHeight,
            ligatures: () => root.settings["text.ligatures"],
            padding: () => Tokens.terminalPadding,
            cursorThickness: () => Tokens.terminalCursorThickness,
            cursorTextColor: () => root.colors.cursorText,
            selectionColor: () => root.key ? root.colors.selection : Appearance.colors.inactiveSelection,
            selectedTextColor: () => root.key ? root.colors.selectedText : "transparent",
            matchColor: () => Tokens.colorBrand.gold,
            matchTextColor: () => Tokens.colorLight.text,
            currentMatchColor: () => Appearance.colors.accent,
            currentMatchTextColor: () => Appearance.colors.accentText,
            faint: () => Tokens.terminalFaintOpacity,
            contrast: () => Tokens.terminalGivenContrast,
            namedContrast: () => Tokens.terminalNamedContrast,
            motion: () => !Appearance.reduceMotion,
            settleDuration: () => Appearance.duration(Tokens.motionFast)
        };
        for (const name in follow)
            view[name] = Qt.binding(follow[name]);
        view.focus = true;
        view.z = -1; // under what is written here
        view.linkActivated.connect(address => root.win.followLink(address));
        view.menuAsked.connect((x, y) => root.win.paneMenu(root, x, y));
        view.pasteAsked.connect(text => root.win.paste(root.session, text));
        view.closeAsked.connect(() => root.manager.closePane(root.session));
        view.scrollChanged.connect(() => {
            if (!view.following || !bar.followed)
                resting.restart();
            bar.followed = view.following;
        });
        view.session = root.session;
        root.view = view;
    }

    Loader {
        z: -1
        anchors.fill: parent
        active: root.view !== null && root.manager.shaderUrl !== ""
        sourceComponent: ShaderPass {
            pane: root
        }
    }

    ScrollBar {
        id: bar

        property bool followed: true

        anchors {
            top: parent.top
            right: parent.right
            bottom: parent.bottom
        }
        windowCorner: true
        size: root.view?.scrollSize ?? 1
        active: resting.running
        Binding on position {
            value: root.view?.scrollPosition ?? 0
            when: !bar.pressed
        }
        onPositionChanged: {
            if (bar.pressed)
                root.view.scrollTo(bar.position);
        }
    }

    // The bar stays a moment after the history has moved.
    Timer {
        id: resting
        interval: Tokens.motionSlow
    }

    // The shade of a pane without the keyboard, beside its hollow cursor (R-8.4). Its text still reads at 4.5:1.
    Rectangle {
        objectName: "shade"
        anchors.fill: parent
        visible: root.tab.sessions.length > 1 && !root.current
        color: Appearance.withAlpha(Appearance.colors.fill, Tokens.terminalVeilOpacity)
    }

    // The real address of the link under the pointer while Ctrl is held (TM16): what opens is what is read here.
    Chip {
        objectName: "linkChip"
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: Tokens.spacingSm
        maximumWidth: root.width - 2 * Tokens.spacingSm
        shown: text !== ""
        text: DisplayName.text(root.view?.link ?? "")
        elide: Text.ElideRight // the host is at the start (src/links.h linkText)
    }

    // Why the program ended (TM32), until a key closes the pane.
    Rectangle {
        id: ended
        objectName: "endedBar"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: visible ? endedRow.implicitHeight + 2 * Tokens.spacingSm : 0
        visible: root.session.endText !== ""
        color: Appearance.colors.windowBackground
        Accessible.role: Accessible.AlertMessage
        Accessible.name: root.session.endText

        Rectangle {
            width: parent.width
            height: root.hairline
            color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
        }

        Row {
            id: endedRow
            x: Tokens.terminalPadding
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.spacingMd

            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, Math.min(implicitWidth, ended.width - again.width - endedRow.spacing - 2 * Tokens.terminalPadding))
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                text: qsTr("%1 Press a key to close.").arg(root.session.endText)
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
            }

            Button {
                id: again
                anchors.verticalCenter: parent.verticalCenter
                text: root.session.startFailed ? qsTr("Try Again") : qsTr("Run Again")
                focusPolicy: Qt.TabFocus
                onClicked: {
                    root.session.restart();
                    root.view?.forceActiveFocus();
                }
            }
        }
    }

    // The dropped files as the backend read them, now or a moment after the drop (TerminalApp::dropFiles): "" when their app did not say in
    // time which they are.
    function dropRead(text: string): void {
        if (text === "")
            root.win.notice(qsTr("The file couldn’t be dropped. Drag it again."));
        else
            root.win.paste(root.session, text + " ");
    }

    // Files become quoted paths, text is pasted under the paste's own rule (TM15).
    DropArea {
        id: drops
        anchors.fill: parent
        keys: ["text/uri-list", "text/plain"]
        onDropped: drop => {
            drop.accept(Qt.CopyAction);
            root.forceActiveFocus();
            if (drop.hasUrls)
                root.manager.backend.dropFiles(drop.urls, root.session, root);
            else
                root.win.paste(root.session, drop.text);
        }

        Item {
            anchors.fill: parent
            anchors.margins: ring.outset

            DropRing {
                id: ring
                active: drops.containsDrag
                shapeRadius: Tokens.radiusControl
            }
        }
    }
}
