pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Grassfield Messages (docs/specs/messages.md; ADR-0103 lots C6 and C7, CN-19, CN-21): the messages of a phone connected with Grassfield Connect. The
// conversations on the left, the one chosen on the right with the field under it. The phone keeps the messages; when there is nothing
// to show, the window says why and what to do.
Window {
    id: root

    // Set by the launcher (src/main.cpp).
    required property var backend
    // The registrar is there (kept up to date by src/main.cpp): the window exports its menus to the global menu bar.
    required property bool globalMenu
    // ADR-0015: this window draws its own chrome.
    property string gfChromeRole: "messages"

    readonly property bool ready: root.backend.state === "ready"
    // Something is shown on the right: a conversation, or a new message.
    readonly property bool open: root.ready && (root.backend.thread !== "" || root.backend.composing)
    // The phone takes no answer to the conversation shown (a group on an iPhone, a sender without a number).
    readonly property bool mute: root.open && !root.backend.composing && !root.backend.answers
    // The person of the conversation shown can be called, with this phone.
    readonly property bool callable: root.open && !root.backend.composing && root.backend.callee !== "" && root.backend.calls
    onMuteChanged: if (root.mute && messageBox.editor.activeFocus)
        list.forceActiveFocus(Qt.OtherFocusReason)
    readonly property string whom: root.backend.bluetooth ? qsTr("Choose a contact, or type a phone number or an email address.") : qsTr("Choose a contact, or type a phone number.")
    // The text that had the keyboard last (the global menu's Edit acts on it); null once it is gone.
    property var lastEditor: null
    readonly property var editor: root.lastEditor !== null && root.lastEditor.visible ? root.lastEditor : null
    readonly property alias threadsList: list
    readonly property alias messagesList: thread
    readonly property alias composer: messageBox
    readonly property alias searchField: search
    readonly property alias recipientField: recipient
    // Whose the words in the field are: a phone and its conversation, or its new message; "" when there is none.
    readonly property string place: root.backend.composing ? root.backend.phone + "\nnew" : root.backend.thread !== "" ? root.backend.phone + "\n" + root.backend.thread : ""
    // What each field held when another conversation, or another phone, took its place. Forgotten with the window.
    property var drafts: ({})
    property string held: ""
    // The person goes to another conversation; false when the backend goes there by itself (the conversation of a new message, another phone).
    property bool going: false
    onPlaceChanged: {
        const words = messageBox.text, kept = Object.assign({}, root.drafts);
        // What was typed since the new message left is for the same person.
        const same = !root.going && root.held === root.backend.phone + "\nnew" && root.place !== "";
        if (root.held !== "")
            kept[root.held] = same ? "" : words;
        root.drafts = kept;
        root.held = root.place;
        if (!same)
            messageBox.text = kept[root.place] || "";
    }
    // The recipient of the new message, once it is known: {name, number}; null while it is typed.
    property var to: null
    property string notice: ""
    readonly property real pixelRatio: PixelGrid.ratio(root, Screen.devicePixelRatio)

    title: root.open && root.backend.title !== "" ? root.backend.title : qsTr("Messages")
    width: Tokens.messagesWindowWidth
    height: Tokens.messagesWindowHeight
    minimumWidth: Tokens.messagesWindowMinWidth
    minimumHeight: Tokens.messagesWindowMinHeight
    visible: true
    color: Appearance.colors.windowBackground

    // A second launch (src/main.cpp).
    function activate(): void {
        root.show();
        root.raise();
        root.requestActivate();
    }

    function find(): void {
        search.forceActiveFocus(Qt.ShortcutFocusReason);
        search.selectAll();
    }

    function openThread(id: string, focusField: bool): void {
        if (id === root.backend.thread)
            return;
        root.notice = "";
        root.going = true;
        root.backend.openThread(id);
        root.going = false;
        if (focusField)
            messageBox.editor.forceActiveFocus();
    }

    function compose(): void {
        if (!root.ready)
            return;
        if (!root.backend.composing) {
            root.notice = "";
            root.to = null;
            recipient.text = "";
            root.backend.compose();
        }
        recipient.forceActiveFocus();
    }

    // The recipient is chosen: the conversation there is already with this number opens instead of a second one.
    function choose(person: var): void {
        const known = root.backend.threadWith(person.number);
        if (known !== "") {
            root.openThread(known, true);
            return;
        }
        root.to = person;
        recipient.text = person.name !== "" ? person.name : person.number;
        messageBox.editor.forceActiveFocus();
    }

    function send(text: string): void {
        root.notice = "";
        thread.follows = true;
        if (!root.backend.composing) {
            root.backend.answer(text);
        } else if (!root.backend.writeTo(root.to ? root.to.number : recipient.text, text)) {
            messageBox.text = text;
            root.notice = root.whom;
            recipient.forceActiveFocus();
        }
        thread.positionViewAtBeginning();
    }

    Theme {
        backend: root.backend
    }

    Loader {
        active: root.globalMenu
        sourceComponent: GlobalMenu {
            win: root
        }
    }

    Connections {
        target: root.backend
        function onFailed(message: string): void {
            root.notice = message;
        }
    }

    // The keys of the window, while the global menu is not there to hold them.
    Shortcut {
        sequence: "Ctrl+N"
        onActivated: root.compose()
        onActivatedAmbiguously: root.compose()
    }
    Shortcut {
        sequence: "Ctrl+F"
        onActivated: root.find()
        onActivatedAmbiguously: root.find()
    }
    Shortcut {
        sequence: "Ctrl+W"
        onActivated: root.close()
        onActivatedAmbiguously: root.close()
    }

    // The conversations -------------------------------------------------------------------------
    Item {
        id: sidebar
        width: PixelGrid.snap(Tokens.messagesSidebarWidth, root.pixelRatio)
        height: parent.height

        SidebarPanel {
            anchors.fill: parent
        }

        UnifiedToolbar {
            id: sidebarToolbar
            width: parent.width
            edges: "left"
            window: root
            showTitle: false
            canMinimize: root.backend.canMinimize
            doubleClickAction: root.backend.titlebarDoubleClick
        }

        Column {
            id: head
            x: Tokens.windowSidebarPanelInset + Tokens.sidebarInset
            y: sidebarToolbar.height + Tokens.spacingSm
            width: parent.width - x - Tokens.sidebarInset
            spacing: Tokens.spacingSm

            // Which phone, when there are several.
            ComboBox {
                objectName: "phones"
                visible: root.backend.phones.length > 1
                width: parent.width
                accessibleName: qsTr("Phone")
                model: root.backend.phones.map(p => ({id: p.id, text: p.name}))
                value: root.backend.phone
                onPicked: id => root.backend.phone = id
            }

            SearchField {
                id: search
                width: parent.width
                enabled: root.ready
                activeFocusOnTab: true
                accessibleName: qsTr("Search conversations")
                onTextChanged: root.backend.query = text
                onActiveFocusChanged: if (activeFocus)
                    root.lastEditor = search
                Keys.onDownPressed: list.forceActiveFocus(Qt.TabFocusReason)
                Keys.onReturnPressed: if (list.count > 0)
                    root.openThread(root.backend.threads.at(0).thread, true)
            }
        }

        // It cuts the rows that scroll away, and not the focus ring around the one that is there.
        Item {
            id: rows
            readonly property real ring: PixelGrid.ringRoom(Tokens.controlFocusOutline, Tokens.controlFocusGap, PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
            anchors {
                top: head.bottom
                topMargin: Tokens.spacingSm
                left: parent.left
                leftMargin: Tokens.windowSidebarPanelInset + Tokens.sidebarInset - rows.ring
                right: parent.right
                rightMargin: Tokens.spacingSm
                bottom: parent.bottom
                bottomMargin: Tokens.windowSidebarPanelInset
            }
            visible: root.ready
            clip: true

            ListView {
                id: list
                objectName: "threads"
                anchors.fill: parent
                anchors.leftMargin: rows.ring
                topMargin: rows.ring
                bottomMargin: rows.ring
                model: root.backend.threads
                acceptedButtons: Qt.NoButton
                boundsBehavior: Flickable.StopAtBounds
                keyNavigationEnabled: false
                activeFocusOnTab: true
                // The keyboard is on the conversations when the window opens.
                focus: true
                currentIndex: -1
                Accessible.role: Accessible.List
                Accessible.name: qsTr("Conversations")
                ScrollBar.vertical: ScrollBar {}

                KeyFocus {
                    id: listKeys
                }

                function step(by: int): void {
                    const at = root.backend.threads.indexOf(root.backend.thread);
                    const next = at < 0 ? 0 : Math.max(0, Math.min(list.count - 1, at + by));
                    if (list.count === 0)
                        return;
                    root.openThread(root.backend.threads.at(next).thread, false);
                    list.positionViewAtIndex(next, ListView.Contain);
                }
                Keys.onDownPressed: list.step(1)
                Keys.onUpPressed: list.step(-1)
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Home || event.key === Qt.Key_End) {
                        list.step(event.key === Qt.Key_Home ? -list.count : list.count);
                        event.accepted = true;
                    } else if (ActivationKeys.activation(event.key) && root.backend.thread !== "" && !root.mute) {
                        messageBox.editor.forceActiveFocus();
                        event.accepted = true;
                    }
                }

                delegate: ConversationRow {
                    width: ListView.view.width - Tokens.spacingSm
                    height: Tokens.messagesRowHeight
                    selected: row.thread === root.backend.thread
                    keyboardFocus: selected && listKeys.active
                    onClicked: root.openThread(row.thread, true)
                }
            }
        }

        StateMessage {
            objectName: "listState"
            anchors.fill: rows
            visible: root.ready && list.count === 0
            glyph: search.text !== "" ? "search" : ""
            text: search.text !== "" ? qsTr("No conversation found") : qsTr("No messages")
        }
    }

    // The conversation --------------------------------------------------------------------------
    UnifiedToolbar {
        id: toolbar
        x: sidebar.width
        width: parent.width - x
        edges: "right"
        window: root
        title: root.open ? (root.backend.composing ? qsTr("New Message") : root.backend.title) : ""
        canMinimize: root.backend.canMinimize
        doubleClickAction: root.backend.titlebarDoubleClick

        trailing: ToolbarGroup {
            anchors.verticalCenter: parent ? parent.verticalCenter : undefined

            ToolButton {
                objectName: "call"
                capsule: true
                visible: root.callable
                iconName: "handset"
                accessibleName: qsTr("Call %1", "%1 is the name or the number of the person a conversation is with").arg(root.backend.title)
                onClicked: root.backend.placeCall()
            }
            ToolButton {
                objectName: "compose"
                capsule: true
                enabled: root.ready
                iconName: "plus"
                accessibleName: qsTr("New Message")
                onClicked: root.compose()
            }
        }
    }

    Item {
        id: pane
        x: sidebar.width
        y: toolbar.height
        width: parent.width - x
        height: parent.height - y

        // To whom, for a new message.
        Item {
            id: recipientRow
            visible: root.open && root.backend.composing
            width: parent.width
            height: visible ? recipient.height + 2 * Tokens.spacingSm : 0

            Text {
                id: toLabel
                x: Tokens.spacingLg
                anchors.verticalCenter: parent.verticalCenter
                //: The label before the field that says who a new message goes to.
                text: qsTr("To:")
                textFormat: Text.PlainText
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.weight: Tokens.typographyMenuWeight
                Accessible.ignored: true
            }
            TextField {
                id: recipient
                objectName: "recipient"
                anchors.left: toLabel.right
                anchors.leftMargin: Tokens.spacingSm
                anchors.right: parent.right
                anchors.rightMargin: Tokens.spacingLg
                anchors.verticalCenter: parent.verticalCenter
                accessibleName: qsTr("To")
                placeholderText: root.backend.bluetooth ? qsTr("Name, phone number or email address") : qsTr("Name or phone number")
                // A message on its way: its recipient does not change any more.
                readOnly: !visible || thread.count > 0
                onTextEdited: {
                    root.to = null;
                    root.notice = "";
                    people.currentIndex = 0;
                }
                onActiveFocusChanged: if (activeFocus)
                    root.lastEditor = recipient
                Keys.onDownPressed: people.currentIndex = Math.min(people.count - 1, people.currentIndex + 1)
                Keys.onUpPressed: people.currentIndex = Math.max(0, people.currentIndex - 1)
                onAccepted: {
                    if (root.to !== null) {
                        messageBox.editor.forceActiveFocus();
                        return;
                    }
                    const found = people.visible && people.count > 0 ? people.model[people.currentIndex] : null;
                    const number = root.backend.numberOf(recipient.text);
                    if (found)
                        root.choose(found);
                    else if (number !== "")
                        root.choose({name: "", number: number});
                    else if (recipient.text.trim() !== "")
                        root.notice = root.whom;
                }
            }
        }

        // The contacts that match what is typed.
        ListView {
            id: people
            objectName: "people"
            anchors.top: recipientRow.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: foot.top
            anchors.leftMargin: Tokens.spacingLg
            anchors.rightMargin: Tokens.spacingLg
            visible: recipientRow.visible && root.to === null && count > 0 && thread.count === 0
            clip: true
            interactive: false
            currentIndex: 0
            model: recipientRow.visible && root.to === null ? root.backend.suggestions(recipient.text) : []
            Accessible.role: Accessible.List
            Accessible.name: qsTr("Contacts")

            delegate: SidebarRow {
                id: person
                required property var modelData
                required property int index
                width: ListView.view.width
                selected: person.index === people.currentIndex
                hovered: personMouse.containsMouse
                Accessible.ignored: false
                Accessible.role: Accessible.ListItem
                Accessible.name: person.modelData.name !== "" ? qsTr("%1, %2").arg(person.modelData.name).arg(person.modelData.number) : person.modelData.number
                Accessible.selected: person.selected
                Accessible.onPressAction: root.choose(person.modelData)

                ElidedText {
                    x: Tokens.spacingSm
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, parent.width - number.width - 3 * Tokens.spacingSm)
                    host: person
                    hostHovered: person.hovered
                    text: person.modelData.name !== "" ? person.modelData.name : person.modelData.number
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    color: person.textColor
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                    font.weight: Tokens.typographyMenuWeight
                }
                Text {
                    id: number
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.spacingSm
                    anchors.verticalCenter: parent.verticalCenter
                    visible: person.modelData.name !== ""
                    text: person.modelData.number
                    textFormat: Text.PlainText
                    color: person.secondaryColor
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                    font.weight: Tokens.typographySmallWeight
                }
                MouseArea {
                    id: personMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.choose(person.modelData)
                }
            }
        }

        // The newest at the bottom: the list grows upwards. It stays on the newest message, whatever comes above it or under it, until the
        // person goes up; then it stays where it is read.
        ListView {
            id: thread
            objectName: "messages"
            anchors.top: recipientRow.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: foot.top
            anchors.leftMargin: Tokens.spacingLg
            anchors.rightMargin: Tokens.spacingLg
            // Clear of the field's focus ring.
            anchors.bottomMargin: Tokens.spacingMd
            visible: root.open && !people.visible
            clip: true
            verticalLayoutDirection: ListView.BottomToTop
            model: root.backend.messages
            acceptedButtons: Qt.NoButton
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: false
            activeFocusOnTab: count > 0
            // Rows of very different heights: a screen of them ahead, so that the bar and the place do not jump.
            cacheBuffer: Tokens.messagesWindowHeight
            Accessible.role: Accessible.List
            Accessible.name: qsTr("Messages with %1").arg(root.backend.title)
            ScrollBar.vertical: ScrollBar {
                id: threadBar
            }

            property bool follows: true
            function follow(): void {
                if (thread.follows && thread.count > 0)
                    thread.positionViewAtBeginning();
            }
            onContentYChanged: if (thread.moving || threadBar.pressed)
                thread.follows = thread.atYEnd
            // At once, or the newest message is cut for one frame when the height of a row changes (VQ-072); and once the rows are laid out.
            onContentHeightChanged: {
                thread.follow();
                Qt.callLater(thread.follow);
            }
            onHeightChanged: Qt.callLater(thread.follow)

            KeyFocus {
                id: threadKeys
            }
            function scroll(by: real): void {
                thread.contentY = Math.max(thread.originY, Math.min(thread.originY + thread.contentHeight - thread.height, thread.contentY + by));
                thread.follows = thread.atYEnd;
            }
            Keys.onUpPressed: thread.scroll(-Tokens.messagesRowHeight)
            Keys.onDownPressed: thread.scroll(Tokens.messagesRowHeight)
            Keys.onPressed: event => {
                const page = {[Qt.Key_PageUp]: -thread.height, [Qt.Key_PageDown]: thread.height, [Qt.Key_Home]: -thread.contentHeight, [Qt.Key_End]: thread.contentHeight}[event.key];
                if (page !== undefined) {
                    thread.scroll(page);
                    event.accepted = true;
                }
            }

            // Near the top: older ones.
            readonly property bool nearTop: thread.count > 0 && thread.contentY - thread.originY < thread.height
            onNearTopChanged: if (thread.nearTop)
                root.backend.older()
            onCountChanged: {
                // Another conversation starts at its newest message.
                if (thread.count === 0)
                    thread.follows = true;
                if (thread.nearTop)
                    Qt.callLater(root.backend.older);
            }

            delegate: MessageRow {
                width: ListView.view.width
                title: root.backend.title
                fetching: root.backend.fetching
                onOpenPart: (part, file) => {
                    root.notice = "";
                    root.backend.openPart(part, file);
                }
                onAgain: root.backend.again(row.pending)
                onDiscard: root.backend.discard(row.pending)
                onEdited: editor => root.lastEditor = editor
                onMenuRequested: (text, x, y) => {
                    menu.toCopy = text;
                    menu.openAt(x, y);
                }
            }
        }

        // The list cuts what goes out of it, its own ring too: this one is outside, under the toolbar.
        Item {
            anchors.fill: thread
            anchors.topMargin: threadRing.outset

            FocusRing {
                id: threadRing
                objectName: "messagesRing"
                shapeRadius: 0
                visible: threadKeys.active
            }
        }

        // Nothing here yet.
        StateMessage {
            objectName: "threadState"
            anchors.fill: thread
            visible: root.ready && (root.open ? !root.backend.composing && thread.count === 0 : list.count > 0)
            busy: root.open
            text: root.open ? qsTr("Asking the phone…") : qsTr("Choose a conversation")
            detail: root.open ? "" : qsTr("Or start a new message.")
        }

        Column {
            id: foot
            visible: root.open
            x: Tokens.spacingLg
            width: parent.width - 2 * x
            y: parent.height - height - Tokens.spacingLg
            height: visible ? implicitHeight : 0
            spacing: Tokens.spacingSm

            Text {
                objectName: "notice"
                visible: root.notice !== ""
                width: parent.width
                text: root.notice
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyCaptionLineHeight
                color: Appearance.colors.danger
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
                font.weight: Tokens.typographySmallWeight
                Accessible.role: Accessible.AlertMessage
                Accessible.name: text
            }

            // Instead of the field (R-6.16.7).
            Text {
                objectName: "mute"
                visible: root.mute
                width: parent.width
                text: qsTr("This conversation can’t be answered from here. Answer it on the phone.")
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.weight: Tokens.typographyMenuWeight
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }

            Composer {
                id: messageBox
                visible: !root.mute
                width: parent.width
                ready: root.ready
                placeholder: qsTr("Message")
                onSent: text => root.send(text)
                onEdited: editor => root.lastEditor = editor
            }
        }

        // Why there is nothing, and what to do (cahier des charges R-6.16.6).
        StateMessage {
            objectName: "phoneState"
            anchors.fill: parent
            visible: !root.ready
            busy: root.backend.state === "waiting"
            glyph: root.backend.state === "waiting" ? "" : "phone"
            text: {
                const name = DisplayName.text(root.backend.phoneName);
                switch (root.backend.state) {
                case "off":
                    return qsTr("Connect is off");
                case "none":
                    return qsTr("No phone is connected");
                case "away":
                    return qsTr("“%1” isn’t here").arg(name);
                case "cannot":
                    return qsTr("“%1” doesn’t give its messages").arg(name);
                case "closed":
                    return qsTr("The messages of “%1” aren’t allowed here").arg(name);
                case "refused":
                    return qsTr("“%1” doesn’t give its messages yet").arg(name);
                case "waiting":
                    return qsTr("Asking “%1” for its messages…").arg(name);
                }
                return "";
            }
            detail: {
                switch (root.backend.state) {
                case "off":
                    return qsTr("Connect brings the messages of an iPhone or an Android phone to this computer.");
                case "none":
                    return qsTr("Add an iPhone or an Android phone in Settings to read and answer its messages here.");
                case "away":
                    return root.backend.bluetooth ? qsTr("Its messages come back when it is near, with Bluetooth on.") : qsTr("Its messages come back when it is on and on the same network.");
                case "cannot":
                    return qsTr("On it, open KDE Connect, choose this computer, and allow it to read and send SMS.");
                case "refused":
                    return qsTr("On the iPhone, open Settings › Bluetooth, tap the “i” next to this computer and allow messages and contacts. If neither is there, forget this computer on it, then add the iPhone again in Connect.");
                case "closed":
                    return qsTr("This computer could read its messages and contacts, and send messages from it. They stay on the phone.");
                }
                return "";
            }
            actionText: root.backend.state === "closed" ? qsTr("Allow") : ["off", "none", "refused"].includes(root.backend.state) ? qsTr("Connect Settings…") : ""
            onActionTriggered: {
                if (root.backend.state === "closed")
                    root.backend.allow();
                else
                    root.backend.openConnectSettings();
            }
        }
    }

    // José beside what is selected (ADR-0127 D-7, docs/specs/jose.md section 13), in a message or in the one that is written.
    JoseSelection {
        objectName: "messagesJose"
        anchors.fill: parent
        onAsked: (what, text, x, y, top, writes) => root.backend.askJoseBeside(what, text, x, y, top, writes)
    }

    MenuPopup {
        id: menu
        objectName: "messageMenu"
        property string toCopy: ""
        parent: root.contentItem
        accessibleName: qsTr("Message")
        items: [{id: "copy", text: qsTr("Copy")}]
        onChosen: root.backend.copy(menu.toCopy)
    }
}
