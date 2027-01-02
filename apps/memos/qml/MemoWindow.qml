pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "MemoLogic.js" as MemoLogic

// One memo (ADR-0051 D-5, docs/specs/memos.md MM1 to MM10): the titlebar row of every Grassfield window with its capsule
// (cahier des charges R-4.1.3, R-4.1.6; the first line while collapsed), its styled text on the coloured paper, the resize
// grip, the in-memo Delete alert. Every change goes to the backend, which
// saves it after a short pause. Main.qml makes the windows and owns their list.
Window {
    id: memo

    // Set by Main.qml.
    required property var backend
    required property var manager
    required property string memoId
    property string colorName: "gold"
    property string initialHtml: ""
    property bool collapsed: false
    property bool translucent: false
    // The memo's own height, kept while it is collapsed (the window is then its titlebar's height).
    property int expandedHeight: Tokens.memosWindowHeight
    // The registrar is there (Main.qml, kept up to date by src/main.cpp): the memo exports its menus.
    property bool globalMenu: false
    // ADR-0015 and ADR-0051 D-6: the window draws its own chrome; its xdg-toplevel tag is its memo tag (memo:<id>...), which
    // the compositor's rules read (no plugin titlebar, the stored position). Set before the window maps, then sent again with a new size
    // (applyCollapse) or a new translucency (clear).
    property string gfChromeRole: ""
    // The Delete alert is up (Delete Memo… on a memo with text).
    property bool confirmingDelete: false
    // Its text could not go to the Trash (a full disk): the alert then asks about losing it for good.
    property bool trashFailed: false
    // Main.qml is deleting it: the close goes through.
    property bool deleting: false
    property string firstLine: ""
    // The first memo of a first launch (Main.qml): until something is typed, the paper shows the Memos scene (owner decision
    // Q-55).
    property bool first: false

    readonly property alias editor: textEdit
    readonly property bool keyLook: Appearance.looksKey(memo, memo.active)
    readonly property color paperColor: MemoLogic.paper(Tokens, memo.colorName)
    readonly property color stripColor: MemoLogic.strip(Tokens, memo.colorName)
    // Translucent lets the desktop through the paper alone (the text, the capsule and the alerts stay opaque: R-5.2.1, Highland
    // Mist is the only translucent material); Reduce Transparency makes it opaque.
    readonly property real paperOpacity: memo.translucent && !Appearance.reduceTransparency ? Tokens.memosTranslucentOpacity : 1
    // The compositor's tag follows (MemoLogic.clearTag); Main.qml gives the first one.
    readonly property bool clear: memo.paperOpacity < 1
    onClearChanged: if (memo.ready)
        memo.sendTag(memo.gfChromeRole)
    // A height change that is the collapse itself, not the user's resize.
    property bool applyingHeight: false
    // The tag with the new size goes out once the window has committed its new constraints (the next frame).
    property bool sizeTagDue: false
    property string tagBeforeResize: ""
    // Set once the window is made: the sizes given at creation are the stored ones, not changes.
    property bool ready: false
    // A collapse (1) or an expand (0) waiting for the frames the backend reads on its worker (-1: none): the corner the memo
    // has now goes on the tag before the window changes size.
    property int pendingCollapse: -1
    // Main.qml asks this memo to hold the Quit alert (the memos could not be written).
    readonly property bool confirmingQuit: memo.manager.quitAlertWindow === memo
    // One of the memo's own questions is up: it has the keyboard, and nothing changes the text behind it.
    readonly property bool asking: memo.confirmingDelete || memo.confirmingQuit
    // The text can be worked on: the memo is open and asks nothing.
    readonly property bool editable: !memo.collapsed && !memo.asking
    // Why the memos are not written ("" while they are): the band at the bottom of every memo (M1 of the 2026-11 audit).
    readonly property string saveError: memo.backend.saveError

    title: MemoLogic.title(memo.firstLine, qsTr("Memo"))
    color: "transparent"
    minimumWidth: Tokens.memosWindowMinWidth
    minimumHeight: memo.collapsed ? Tokens.memosStripHeight : Tokens.memosWindowMinHeight
    // Collapsed, the memo is its titlebar: it does not grow taller from the edges.
    maximumHeight: memo.collapsed ? Tokens.memosStripHeight : Tokens.memosWindowMaxSide
    visible: true

    onFrameSwapped: {
        if (!memo.sizeTagDue)
            return;
        memo.sizeTagDue = false;
        memo.sendTag(MemoLogic.sizedTag(memo.tagBeforeResize, memo.width, memo.height));
    }

    function sendTag(tag: string): void {
        memo.backend.retag(memo, MemoLogic.clearTag(tag, memo.clear));
    }

    function plainText(): string {
        return MemoLogic.plainLines(textEdit.getText(0, textEdit.length));
    }

    // The keyboard goes to the question that is up, else to the text.
    function takeFocus(): void {
        if (memo.confirmingDelete)
            alert.forceActiveFocus();
        else if (memo.confirmingQuit)
            quitAlert.forceActiveFocus();
        else
            textEdit.forceActiveFocus();
    }
    onAskingChanged: memo.takeFocus()

    function push(changes: var): void {
        memo.backend.update(memo.memoId, changes);
    }

    function setColor(name: string): void {
        const c = MemoLogic.validColor(name);
        if (c === memo.colorName)
            return;
        memo.colorName = c;
        memo.push({color: c});
    }

    // The frames are read first (on the backend's worker, never on this thread); applyCollapse() follows when they are in.
    function setCollapsed(on: bool): void {
        if (on === memo.collapsed && memo.pendingCollapse < 0)
            return;
        memo.pendingCollapse = on ? 1 : 0;
        memo.backend.refreshFrames();
    }

    function applyCollapse(on: bool): void {
        memo.pendingCollapse = -1;
        if (on === memo.collapsed)
            return;
        // The corner the memo has now, read before the change: Hyprland moves a window whose surface changes size.
        memo.tagBeforeResize = memo.backend.tagFor(memo.memoId);
        memo.applyingHeight = true;
        memo.collapsed = on;
        memo.height = MemoLogic.windowHeight(on, memo.expandedHeight, Tokens.memosStripHeight, Tokens.memosWindowMinHeight);
        memo.applyingHeight = false;
        // Wayland has no resize request for a floating window: the compositor's rule resizes it to the size on the tag.
        memo.sizeTagDue = true;
        if (!on)
            memo.takeFocus();
        memo.push({collapsed: on});
    }

    function toggleCollapsed(): void {
        memo.setCollapsed(memo.pendingCollapse >= 0 ? memo.pendingCollapse === 0 : !memo.collapsed);
    }

    function toggleTranslucent(): void {
        memo.translucent = !memo.translucent;
        memo.push({translucent: memo.translucent});
    }

    function pushText(): void {
        memo.firstLine = memo.liveFirstLine();
        memo.push({html: textEdit.text});
    }

    // The first line from the live document's plain text (its first 4 KiB first: a long memo is not read whole for it).
    function liveFirstLine(): string {
        const head = MemoLogic.firstLine(textEdit.getText(0, Math.min(textEdit.length, 4096)));
        return head !== "" || textEdit.length <= 4096 ? head : MemoLogic.firstLine(memo.plainText());
    }

    // The text still in the short pause goes to the backend now (a close, a save, the memo left; review of the memos slice:
    // text typed in the last 300 ms was lost on Quit, SIGTERM and a compositor close).
    function flush(): void {
        if (!textPush.running)
            return;
        textPush.stop();
        memo.pushText();
    }

    // Close has one meaning, whatever asks for it (the capsule, Ctrl+W, File > Close, the session's Super+W, the Dock's Quit):
    // the memo is put away and kept. An empty one, which holds nothing to keep, goes (Main.qml windowClosed).
    function requestClose(): void {
        memo.close();
    }

    // Delete Memo…: an empty memo goes at once, one with text asks first.
    function requestDelete(): void {
        memo.flush();
        if (!MemoLogic.hasText(memo.plainText())) {
            memo.manager.deleteMemo(memo);
            return;
        }
        if (memo.collapsed)
            memo.setCollapsed(false);
        memo.trashFailed = false;
        memo.confirmingDelete = true;
    }

    // Delete in the alert: the text goes to the Trash first, and the memo goes only once it is there.
    function confirmDelete(): void {
        if (!memo.trashFailed && !memo.backend.moveToTrash(MemoLogic.title(memo.firstLine, qsTr("Memo")), memo.plainText())) {
            memo.trashFailed = true;
            memo.takeFocus();
            return;
        }
        memo.manager.deleteMemo(memo);
    }

    function cancelDelete(): void {
        memo.confirmingDelete = false;
    }

    // Every paste is plain text (ADR-0051 D-4): rich text could carry remote images, which Qt Quick would load.
    function pastePlain(text: string): void {
        const end = memo.backend.formatter.insertPlain(textEdit.textDocument, textEdit.selectionStart, textEdit.selectionEnd, text);
        textEdit.cursorPosition = end;
    }

    // About what is selected, else about the whole memo, which is selected so that the person sees it (docs/specs/jose.md section 7).
    function askJose(): void {
        if (textEdit.selectedText === "")
            textEdit.selectAll();
        memo.backend.askJose(textEdit.selectedText);
    }

    function paste(): void {
        memo.pastePlain(memo.backend.clipboardText(false));
    }

    function bold(): void {
        memo.backend.formatter.toggleBold(textEdit.textDocument, textEdit.selectionStart, textEdit.selectionEnd);
    }

    function italic(): void {
        memo.backend.formatter.toggleItalic(textEdit.textDocument, textEdit.selectionStart, textEdit.selectionEnd);
    }

    function underline(): void {
        memo.backend.formatter.toggleUnderline(textEdit.textDocument, textEdit.selectionStart, textEdit.selectionEnd);
    }

    function resize(delta: int): void {
        memo.backend.formatter.changeSize(textEdit.textDocument, textEdit.selectionStart, textEdit.selectionEnd, delta, Tokens.memosTextSize,
                                          Tokens.memosTextSizeMin, Tokens.memosTextSizeMax);
    }

    function bigger(): void {
        memo.resize(Tokens.memosTextSizeStep);
    }

    function smaller(): void {
        memo.resize(-Tokens.memosTextSizeStep);
    }

    function toggleList(): void {
        memo.backend.formatter.toggleList(textEdit.textDocument, textEdit.selectionStart, textEdit.selectionEnd);
    }

    // File > Print… (owner decision Q-32; docs/specs/memos.md, Print): the memo's text as a document, titled by its first line,
    // on Grassfield's print sheet (the backend makes the PDF and sends it to the session's Print portal). Not for a memo with
    // no text.
    readonly property bool canPrint: memo.firstLine !== ""
    function printMemo(): void {
        if (memo.canPrint)
            memo.backend.printText(textEdit.textDocument, MemoLogic.title(memo.firstLine, qsTr("Memo")));
    }

    // Every close keeps the memo (ADR-0051 D-5, amended on 2026-12-26): the window goes; the memo comes back with File > Show All
    // Memos, a new launch or an activation. Only Delete Memo… deletes.
    onClosing: close => {
        memo.flush();
        if (!memo.deleting)
            memo.manager.windowClosed(memo);
    }

    // A memo the user leaves is written at once (its text and its frame): a session that ends abruptly (the compositor gone,
    // so no Quit) loses nothing typed before the user moved on.
    onActiveChanged: {
        if (memo.active) {
            memo.manager.lastActive = memo;
            return;
        }
        memo.flush();
        memo.backend.save();
    }

    onWidthChanged: {
        if (memo.ready)
            memo.push({width: memo.width});
    }
    onHeightChanged: {
        if (!memo.ready || memo.applyingHeight || !MemoLogic.keepsHeight(memo.collapsed, memo.height, Tokens.memosStripHeight))
            return;
        memo.expandedHeight = memo.height;
        memo.push({height: memo.height});
    }

    Component.onCompleted: {
        textEdit.text = memo.initialHtml;
        memo.firstLine = memo.liveFirstLine();
        memo.ready = true;
        textEdit.forceActiveFocus();
    }

    Theme {
        backend: memo.backend
        paper: true
    }

    Connections {
        target: memo.backend
        function onFramesRead(): void {
            if (memo.pendingCollapse >= 0)
                memo.applyCollapse(memo.pendingCollapse === 1);
        }
    }

    // Global menu (T1): its keys repeat the Shortcuts below; each Shortcut acts on activatedAmbiguously too (Preview's rule).
    Loader {
        active: memo.globalMenu
        sourceComponent: GlobalMenu {
            win: memo
        }
    }

    // The text's changes reach the backend after a short pause (the store adds its own debounce before writing).
    Timer {
        id: textPush
        interval: 300
        onTriggered: memo.pushText()
    }

    Shortcut {
        sequence: "Ctrl+N"
        onActivated: memo.manager.newMemo()
        onActivatedAmbiguously: memo.manager.newMemo()
    }
    Shortcut {
        sequence: "Ctrl+W"
        onActivated: memo.requestClose()
        onActivatedAmbiguously: memo.requestClose()
    }
    Shortcut {
        sequence: "Ctrl+Shift+Backspace"
        onActivated: memo.requestDelete()
        onActivatedAmbiguously: memo.requestDelete()
    }
    Shortcut {
        sequence: "Ctrl+Shift+A"
        onActivated: memo.manager.showAll()
        onActivatedAmbiguously: memo.manager.showAll()
    }
    Shortcut {
        sequence: "Ctrl+Q"
        onActivated: memo.manager.requestQuit()
        onActivatedAmbiguously: memo.manager.requestQuit()
    }
    // Print… on Super+P (Q-32): the Grassfield session sends Super+P as Ctrl+P (ADR-0098); elsewhere Super reaches the app as
    // Qt's Meta.
    Shortcut {
        sequences: ["Ctrl+P", "Meta+P"]
        enabled: memo.canPrint
        onActivated: memo.printMemo()
        onActivatedAmbiguously: memo.printMemo()
    }
    Shortcut {
        sequence: "Ctrl+B"
        enabled: memo.editable
        onActivated: memo.bold()
        onActivatedAmbiguously: memo.bold()
    }
    Shortcut {
        sequence: "Ctrl+I"
        enabled: memo.editable
        onActivated: memo.italic()
        onActivatedAmbiguously: memo.italic()
    }
    Shortcut {
        sequence: "Ctrl+U"
        enabled: memo.editable
        onActivated: memo.underline()
        onActivatedAmbiguously: memo.underline()
    }
    Shortcut {
        sequences: ["Ctrl++", "Ctrl+="]
        enabled: memo.editable
        onActivated: memo.bigger()
        onActivatedAmbiguously: memo.bigger()
    }
    Shortcut {
        sequence: "Ctrl+-"
        enabled: memo.editable
        onActivated: memo.smaller()
        onActivatedAmbiguously: memo.smaller()
    }
    Shortcut {
        // The key 7 with Shift: the French layout names it by the letter it types alone.
        sequences: ["Ctrl+Shift+7", "Ctrl+Shift+È"]
        enabled: memo.editable
        onActivated: memo.toggleList()
        onActivatedAmbiguously: memo.toggleList()
    }
    Shortcut {
        sequence: "Ctrl+Alt+T"
        onActivated: memo.toggleTranslucent()
        onActivatedAmbiguously: memo.toggleTranslucent()
    }
    Shortcut {
        sequence: "Ctrl+Alt+C"
        onActivated: memo.toggleCollapsed()
        onActivatedAmbiguously: memo.toggleCollapsed()
    }
    Repeater {
        model: MemoLogic.colors

        Item {
            id: colorKey

            required property int index
            required property string modelData

            Shortcut {
                sequence: MemoLogic.colorShortcut(colorKey.index)
                onActivated: memo.setColor(colorKey.modelData)
                onActivatedAmbiguously: memo.setColor(colorKey.modelData)
            }
        }
    }

    Item {
        id: body
        anchors.fill: parent

        Rectangle {
            objectName: "memoPaper"
            anchors.fill: parent
            color: Appearance.withAlpha(memo.paperColor, memo.paperOpacity)
        }

        // The titlebar row of every Grassfield window, on the paper (R-4.1.3, R-4.1.6: the same capsule and the same line as
        // the other windows). Its close is the memo's Close (the memo is kept: MM10); a
        // double-click on its empty space collapses and expands (MM3); collapsed, its title is the memo's first line.
        UnifiedToolbar {
            id: titlebar
            objectName: "memoTitlebar"
            width: parent.width
            style: "titlebar"
            window: memo
            title: memo.saveError !== "" ? qsTr("Not saved") : memo.firstLine
            showTitle: memo.collapsed
            doubleClickAction: "none"
            onEmptyDoubleClicked: memo.toggleCollapsed()
        }

        Connections {
            target: titlebar.controls
            function onCloseRequested(): void {
                titlebar.controls.handled = true;
                memo.requestClose();
            }
        }

        Flickable {  // focus-ok: one text, which follows its cursor
            id: flick
            anchors {
                left: parent.left
                right: parent.right
                top: titlebar.bottom
                bottom: unsavedBand.visible ? unsavedBand.top : parent.bottom
                leftMargin: Tokens.memosTextMargin
                rightMargin: Tokens.memosTextMargin
                topMargin: Tokens.memosTextMargin
                bottomMargin: Tokens.memosTextMargin
            }
            visible: !memo.collapsed
            clip: true
            contentWidth: width
            contentHeight: textEdit.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            function ensureVisible(r: rect): void {
                if (contentY >= r.y)
                    contentY = r.y;
                else if (contentY + height <= r.y + r.height)
                    contentY = r.y + r.height - height;
            }

            TextEdit {
                id: textEdit
                objectName: "memoText"
                width: flick.width
                textFormat: TextEdit.RichText
                wrapMode: TextEdit.Wrap
                // Behind a question the text takes no key, no click and no input method.
                enabled: !memo.asking
                selectByMouse: true
                persistentSelection: true
                color: Tokens.memosInk
                selectionColor: Appearance.highlight
                selectedTextColor: Appearance.highlightText
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.memosTextSize
                Accessible.name: qsTr("Memo text")
                onTextChanged: textPush.restart()
                // The first memo's scene goes for good with the first character.
                onLengthChanged: if (textEdit.length > 0)
                    memo.first = false
                onCursorRectangleChanged: flick.ensureVisible(cursorRectangle)

                // The right click's and the Menu key's menu, as every text of Grassfield (audit of 2026-12-24, U4); its Paste is plain
                // text too.
                Keys.forwardTo: [textMenu]
                TextMenu {
                    id: textMenu
                    commands: ({
                            paste: () => memo.paste()
                        })
                }

                // Paste (Ctrl+V, Shift+Insert) is plain text, before the TextEdit's own rich paste.
                Keys.onPressed: event => {
                    if (event.matches(StandardKey.Paste)) {
                        memo.paste();
                        event.accepted = true;
                    }
                }
            }
        }

        // The first launch's first memo, while it is empty: the shared StateMessage with the Memos scene, a sprout on the
        // near hill, in the paper's light form and its ink (owner decision Q-55). Decorative under the text: it takes no
        // pointer and no key, so a click and typing reach the memo; it goes with the first character.
        StateMessage {
            objectName: "firstMemoState"
            anchors.fill: flick
            visible: memo.first && !memo.collapsed && textEdit.length === 0
            scene: "memo"
            sceneDark: false
            // The words whole first: in a longer language or at a larger text size the picture gives them its place. The writing
            // area has its own margins.
            padding: 0
            sceneRoom: flick.height
            color: Tokens.memosInk
            text: qsTr("Your first memo")
            detail: qsTr("Type here. Memos keeps what you write.")
        }

        // A drop is plain text too, at the place it lands; while text is over the memo its writing area wears the one drop ring
        // (DropRing, docs/design-system.md section 12.19).
        DropArea {
            id: textDrop
            anchors.fill: flick
            enabled: memo.editable
            keys: ["text/plain"]
            onDropped: drop => {
                const p = textEdit.positionAt(drop.x + flick.contentX, drop.y + flick.contentY);
                textEdit.select(p, p);
                memo.pastePlain(drop.text);
                drop.accept(Qt.CopyAction);
            }

            DropRing {
                active: textDrop.containsDrag
            }
        }

        // The middle button pastes the primary selection on Linux: plain text too. With Settings › Mouse › Middle-click paste off the
        // press stops here, and the text under it does not paste it either.
        MouseArea {
            anchors.fill: flick
            enabled: memo.editable
            acceptedButtons: Qt.MiddleButton
            onClicked: mouse => {
                if (!memo.backend.middleClickPaste)
                    return;
                const p = textEdit.positionAt(mouse.x + flick.contentX, mouse.y + flick.contentY);
                textEdit.select(p, p);
                memo.pastePlain(memo.backend.clipboardText(true));
            }
        }

        // The memos are not written (disk full, read only, too much text): said in every memo until a write passes, so no one
        // types on believing it is kept. The backend tries again by itself; Quit waits for it (Main.qml requestQuit).
        Rectangle {
            id: unsavedBand
            objectName: "memoUnsavedBand"
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            visible: memo.saveError !== "" && !memo.collapsed
            height: visible ? unsavedText.implicitHeight + 2 * Tokens.spacingXs : 0
            color: memo.stripColor

            Text {
                id: unsavedText
                objectName: "memoUnsavedText"
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    leftMargin: Tokens.memosTextMargin
                    rightMargin: Tokens.memosGripSize
                }
                text: qsTr("Not saved: %1").arg(memo.saveError)
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyCaptionLineHeight
                color: Tokens.memosInk
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
                font.weight: Tokens.typographyTitleWeight
                Accessible.role: Accessible.AlertMessage
            }
        }

        // The resize grip, bottom right: a memo has no frame to take hold of.
        Canvas {
            id: grip
            objectName: "memoGrip"
            anchors {
                right: parent.right
                bottom: parent.bottom
            }
            width: Tokens.memosGripSize
            height: Tokens.memosGripSize
            visible: !memo.collapsed
            opacity: Tokens.memosBoxOpacity
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.strokeStyle = Tokens.memosInk;
                ctx.lineWidth = Tokens.memosBoxStroke;
                for (let i = 1; i <= 3; i++) {
                    const d = i * Tokens.memosGripLineGap;
                    ctx.beginPath();
                    ctx.moveTo(width - d, height);
                    ctx.lineTo(width, height - d);
                    ctx.stroke();
                }
            }

            DragHandler {
                target: null
                acceptedButtons: Qt.LeftButton
                cursorShape: Qt.SizeFDiagCursor
                onActiveChanged: {
                    if (active)
                        memo.startSystemResize(Qt.RightEdge | Qt.BottomEdge);
                }
            }
        }
    }

    // José beside what is selected (ADR-0127 D-7, docs/specs/jose.md section 13).
    JoseSelection {
        objectName: "memoJose"
        anchors.fill: parent
        enabled: !memo.collapsed && !memo.asking
        onAsked: (what, text, x, y, top, writes) => memo.backend.askJoseBeside(what, text, x, y, top, writes)
    }

    // The Delete alert, inside the memo (a memo is too small for a sheet of its own).
    Rectangle {
        id: alert
        objectName: "memoDeleteAlert"
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            bottom: parent.bottom
            topMargin: Tokens.memosStripHeight
        }
        visible: memo.confirmingDelete
        color: Appearance.withAlpha(memo.paperColor, Tokens.memosAlertFillOpacity)
        focus: memo.confirmingDelete
        // Delete is the default: the text is in the Trash after it. When it could not go there, Delete loses it: a destructive
        // button is never the default (docs/specs/system-dialogs.md section 3), and Return cancels as Esc does.
        Keys.onEscapePressed: memo.cancelDelete()
        Keys.onReturnPressed: alert.byDefault()
        Keys.onEnterPressed: alert.byDefault()

        function byDefault(): void {
            if (memo.trashFailed)
                memo.cancelDelete();
            else
                memo.confirmDelete();
        }

        // The text below is not reachable through the alert.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Column {
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                margins: Tokens.memosTextMargin
            }
            spacing: Tokens.spacingSm

            Text {
                width: parent.width
                text: qsTr("Delete this memo?")
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                horizontalAlignment: Text.AlignHCenter
                color: Tokens.memosInk
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.weight: Tokens.typographyTitleWeight
            }

            Text {
                objectName: "memoDeleteDetail"
                width: parent.width
                text: memo.trashFailed ? qsTr("It couldn’t be moved to the Trash. Its text can’t be recovered.") : qsTr("Its text goes to the Trash.")
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyCaptionLineHeight
                horizontalAlignment: Text.AlignHCenter
                color: Tokens.memosInk
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
            }

            // An alert's buttons share its full width, or stack when a label needs more (docs/design-system.md section 12.10).
            AlertButtons {
                objectName: "memoDeleteButtons"
                width: parent.width
                defaultOnTop: !memo.trashFailed

                Button {
                    objectName: "memoCancelDelete"
                    push: true
                    // The paper's ink on the paper (a memo is light in both appearances).
                    labelColor: Tokens.memosInk
                    fillColor: Appearance.withAlpha(Tokens.memosInk, Tokens.memosAlertButtonFillOpacity)
                    text: qsTr("Cancel")
                    onClicked: memo.cancelDelete()
                }

                Button {
                    objectName: "memoConfirmDelete"
                    push: true
                    primary: !memo.trashFailed
                    destructive: memo.trashFailed
                    text: qsTr("Delete")
                    onClicked: memo.confirmDelete()
                }
            }
        }
    }

    // The Quit alert (Main.qml requestQuit): the memos could not be written. Quit waits: it goes on by itself as soon as a
    // write passes; Quit Anyway leaves without the latest changes.
    Rectangle {
        id: quitAlert
        objectName: "memoQuitAlert"
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            bottom: parent.bottom
            topMargin: Tokens.memosStripHeight
        }
        visible: memo.confirmingQuit
        color: Appearance.withAlpha(memo.paperColor, Tokens.memosAlertFillOpacity)
        focus: memo.confirmingQuit
        Keys.onEscapePressed: memo.manager.cancelQuit()
        Keys.onReturnPressed: memo.manager.cancelQuit()
        Keys.onEnterPressed: memo.manager.cancelQuit()

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Column {
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                margins: Tokens.memosTextMargin
            }
            spacing: Tokens.spacingSm

            Text {
                width: parent.width
                text: qsTr("Quit without saving?")
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                horizontalAlignment: Text.AlignHCenter
                color: Tokens.memosInk
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.weight: Tokens.typographyTitleWeight
            }

            Text {
                objectName: "memoQuitReason"
                width: parent.width
                text: memo.saveError !== "" ? memo.saveError : qsTr("Your latest changes couldn’t be saved.")
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyCaptionLineHeight
                horizontalAlignment: Text.AlignHCenter
                color: Tokens.memosInk
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
            }

            // Quit Anyway loses the latest changes: destructive and never the default, so Cancel stays on top when they stack.
            AlertButtons {
                objectName: "memoQuitButtons"
                width: parent.width
                defaultOnTop: false

                Button {
                    objectName: "memoCancelQuit"
                    push: true
                    labelColor: Tokens.memosInk
                    fillColor: Appearance.withAlpha(Tokens.memosInk, Tokens.memosAlertButtonFillOpacity)
                    text: qsTr("Cancel")
                    onClicked: memo.manager.cancelQuit()
                }

                Button {
                    objectName: "memoQuitAnyway"
                    push: true
                    destructive: true
                    text: qsTr("Quit Anyway")
                    onClicked: memo.manager.quitAnyway()
                }
            }
        }
    }
}
