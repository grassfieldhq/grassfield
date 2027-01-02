pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Dialogs
import Grassfield.Ui

// Grassfield Passwords (docs/specs/passwords.md; ADR-0114): the passwords that Sanaga and the network places keep in the Vault. The list on the left, without any
// password; the one chosen on the right, hidden until the person confirmed that it is them. A second part lists the passkeys of the browsers.
Window {
    id: root

    // Set by the launcher (src/main.cpp).
    required property var backend
    // The registrar is there (kept up to date by src/main.cpp): the window exports its menus to the global menu bar.
    required property bool globalMenu
    // ADR-0015: this window draws its own chrome.
    property string gfChromeRole: "passwords"

    readonly property bool ready: root.backend.state === "ready"
    // The part that shows: the passwords, or the passkeys.
    property bool keys: false
    readonly property var part: root.keys ? root.backend.passkeys : root.backend
    readonly property bool listed: root.keys ? root.part.state === "ready" : root.ready
    readonly property bool asking: editSheet.shown || importSheet.shown || doneSheet.shown || deleteSheet.shown || forgetSheet.shown || exportSheet.shown || codeSheet.shown || setupSheet.shown || dropCodeSheet.shown || pictureSheet.shown || devicesSheet.shown || deviceFileSheet.shown || devicesOffSheet.shown
    // Something stands between the passwords here and the file shared with the other devices.
    readonly property bool apart: root.backend.devices.on && (root.backend.devices.trouble !== "" || root.backend.devices.goneFrom !== "")
    readonly property bool chosen: !root.keys && root.ready && root.backend.current !== "" && !root.asking && !root.backend.waiting
    // What is chosen has a password; it has one-time codes.
    readonly property bool passworded: root.chosen && root.backend.entry.kind !== "code"
    readonly property bool coded: root.chosen && root.backend.entry.code === true
    readonly property bool canCheck: root.ready && root.backend.total > 0 && !root.backend.waiting && !root.backend.working
    readonly property bool filtered: search.text !== "" || !root.keys && root.backend.onlyFlagged
    // The text that has the keyboard, or had it before the menu bar took it (the global menu's Edit acts on it). Never a password's field.
    property var lastEditor: null
    readonly property var editor: root.lastEditor !== null && root.lastEditor.visible ? root.lastEditor : null
    onActiveFocusItemChanged: if (root.activeFocusItem !== null && root.active)
        root.lastEditor = root.isText(root.activeFocusItem) ? root.activeFocusItem : null
    // The window was asked to close while an import was being written.
    readonly property bool importing: root.backend.importing
    property bool warned: false
    onImportingChanged: root.warned = false
    onClosing: close => {
        if (root.importing && !root.warned) {
            close.accepted = false;
            root.warned = true;
        }
    }
    // One sentence: something was done, or failed.
    property string notice: ""
    property bool failure: false
    readonly property real pixelRatio: PixelGrid.ratio(root, Screen.devicePixelRatio)

    title: qsTr("Passwords")
    width: Tokens.passwordsWindowWidth
    height: Tokens.passwordsWindowHeight
    minimumWidth: Tokens.passwordsWindowMinWidth
    minimumHeight: Tokens.passwordsWindowMinHeight
    visible: true
    color: Appearance.colors.windowBackground

    // A password shows only in a window that has the keyboard and is on screen.
    Binding {
        target: root.backend
        property: "front"
        value: root.active && root.visible && root.visibility !== Window.Minimized
    }

    // A second launch (src/main.cpp).
    function activate(): void {
        root.show();
        root.raise();
        root.requestActivate();
    }

    function isText(item: var): bool {
        return item.canUndo !== undefined && (item.inputMethodHints & Qt.ImhSensitiveData) === 0;
    }

    function say(message: string, failure: bool): void {
        root.notice = message;
        root.failure = failure;
        fade.running = !failure;
    }

    // The one-time codes that an import left where they were, for the question about the Trash: what is deleted is their only copy, or another key than the Vault’s.
    function codesOut(): var {
        const left = root.backend.codesLeft, there = root.backend.codesThere;
        return [left === 0 ? "" : left === 1 ? qsTr("1 one-time code was not kept: look for it before you delete the only copy.")
            : qsTr("%n one-time codes were not kept: look for them before you delete the only copy.", "", left),
            there === 0 ? "" : there === 1 ? qsTr("1 one-time code was not added: one with its name is in the Vault already and stays. The two were not compared: check first that it works.")
            : qsTr("%n one-time codes were not added: those with their names are in the Vault already and stay. They were not compared: check first that they work.", "", there)].filter(said => said !== "");
    }

    // What was done, what is to be looked at before the file goes, each on its line, and what the file still holds.
    function beforeTheTrash(done: string, look: var, last: string): string {
        return [done, ...look, last].join(look.length === 0 ? " " : "\n");
    }

    // Whatever the person does next, the last sentence is over.
    function act(what: var): void {
        root.say("", true);
        what();
    }

    function find(): void {
        search.forceActiveFocus(Qt.ShortcutFocusReason);
        search.selectAll();
    }

    function choose(key: string): void {
        root.act(() => root.part.current = key);
    }

    // The passkeys are asked for when their part shows, and each time the window comes back to it: another program keeps them.
    function showPart(keys: bool): void {
        if (keys === root.keys)
            return;
        root.backend.concealAll();
        root.act(() => root.keys = keys);
        if (keys)
            root.backend.passkeys.refresh();
    }
    onActiveChanged: if (root.active && root.keys && !root.backend.passkeys.busy)
        root.backend.passkeys.refresh()

    function compose(): void {
        if (!root.ready || root.asking)
            return;
        root.showPart(false);
        root.act(() => editSheet.openFor(true));
    }

    // A one-time code to add: of the login chosen, or `alone`.
    function composeCode(alone: bool): void {
        if (!root.ready || root.asking)
            return;
        root.showPart(false);
        root.act(() => codeSheet.openFor(alone));
    }

    // Under the button of the detail.
    function showCodeMenu(button: ToolButton): void {
        const place = button.mapToItem(root.contentItem, 0, button.height + Tokens.spacingXs);
        codeMenu.focusBack = button;
        codeMenu.accessibleName = button.accessibleName;
        codeMenu.byKeyboard = button.visualFocus;
        codeMenu.openAt(place.x, place.y);
    }

    function check(): void {
        root.showPart(false);
        root.act(() => root.backend.check());
    }

    function askDelete(): void {
        root.act(() => root.keys ? forgetSheet.open() : deleteSheet.open());
    }

    function chooseImport(): void {
        root.showPart(false);
        root.act(() => importFile.open());
    }

    function showDevices(): void {
        root.act(() => devicesSheet.open());
    }

    function askExport(): void {
        root.showPart(false);
        root.act(() => exportSheet.open());
    }

    Timer {
        id: fade
        interval: 10000
        onTriggered: root.notice = ""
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
            // (the sheet says it while it is there)
            if (!editSheet.shown && !codeSheet.shown)
                root.say(message, true);
        }
        function onTold(message: string): void {
            root.say(message, false);
        }
        function onEditable(): void {
            editSheet.openFor(false);
        }
        function onCodeKept(fromFile: bool): void {
            if (fromFile)
                pictureSheet.openFor(1);
        }
        function onCodesKept(codes: int, fromFile: bool): void {
            if (fromFile)
                pictureSheet.openFor(codes);
        }
        function onPlanned(added: int, changed: int, skipped: int, codes: int): void {
            importSheet.openFor(added, changed, skipped, codes);
        }
        function onImported(added: int, changed: int, left: int, codes: int): void {
            doneSheet.openFor(added, changed, left, codes);
        }
        // (the question about the imported file stays: no password is in it, and the file still is there)
        function onLockedAway(): void {
            for (const sheet of [editSheet, importSheet, deleteSheet, forgetSheet, exportSheet, codeSheet, setupSheet, dropCodeSheet, devicesSheet, deviceFileSheet, devicesOffSheet]) {
                if (sheet.shown)
                    sheet.cancel();
            }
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
        enabled: !root.asking
        onActivated: root.find()
        onActivatedAmbiguously: root.find()
    }
    Shortcut {
        sequence: "Ctrl+Shift+C"
        enabled: root.passworded
        onActivated: root.act(() => root.backend.copyPassword())
        onActivatedAmbiguously: root.act(() => root.backend.copyPassword())
    }
    Shortcut {
        sequence: "Ctrl+Shift+O"
        enabled: root.coded
        onActivated: root.act(() => root.backend.codes.copy())
        onActivatedAmbiguously: root.act(() => root.backend.codes.copy())
    }
    Shortcut {
        sequence: "Ctrl+W"
        onActivated: root.close()
        onActivatedAmbiguously: root.close()
    }

    // The list ----------------------------------------------------------------------------------
    Item {
        id: sidebar
        width: PixelGrid.snap(Tokens.passwordsSidebarWidth, root.pixelRatio)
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

            SegmentedControl {
                objectName: "part"
                width: parent.width
                fill: true
                accessibleName: qsTr("What the window shows")
                model: [{id: "passwords", text: qsTr("Passwords")}, {id: "passkeys", text: qsTr("Passkeys")}]
                value: root.keys ? "passkeys" : "passwords"
                onPicked: id => root.showPart(id === "passkeys")
            }
            SearchField {
                id: search
                objectName: "search"
                width: parent.width
                enabled: root.listed
                activeFocusOnTab: true
                accessibleName: root.keys ? qsTr("Search passkeys") : qsTr("Search passwords")
                onTextChanged: {
                    root.backend.query = text;
                    root.backend.passkeys.query = text;
                }
                Keys.onDownPressed: list.forceActiveFocus(Qt.TabFocusReason)
                Keys.onReturnPressed: if (list.count > 0) {
                    root.choose(root.part.entries.at(0).key);
                    list.forceActiveFocus(Qt.TabFocusReason);
                }
            }
            SegmentedControl {
                objectName: "filter"
                visible: !root.keys && root.ready && root.backend.checked && root.backend.flagged > 0
                width: parent.width
                fill: true
                accessibleName: qsTr("Passwords shown")
                //: All the passwords, or only those to change after a check; %1 is how many.
                model: [{id: "all", text: qsTr("All")}, {id: "flagged", text: qsTr("To change (%1)").arg(root.backend.flagged)}]
                value: root.backend.onlyFlagged ? "flagged" : "all"
                onPicked: id => root.backend.onlyFlagged = id === "flagged"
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
                bottom: partly.visible ? partly.top : parent.bottom
                bottomMargin: partly.visible ? Tokens.spacingSm : Tokens.windowSidebarPanelInset
            }
            visible: root.listed
            clip: true

            ListView {
                id: list
                objectName: "passwords"
                anchors.fill: parent
                anchors.leftMargin: rows.ring
                topMargin: rows.ring
                bottomMargin: rows.ring
                model: root.part.entries
                acceptedButtons: Qt.NoButton
                boundsBehavior: Flickable.StopAtBounds
                keyNavigationEnabled: false
                activeFocusOnTab: true
                // The keyboard is on the list when the window opens.
                focus: true
                currentIndex: -1
                Accessible.role: Accessible.List
                Accessible.name: root.keys ? qsTr("Passkeys") : qsTr("Passwords")
                ScrollBar.vertical: ScrollBar {}

                KeyFocus {
                    id: listKeys
                }

                function step(by: int): void {
                    const at = root.part.entries.indexOf(root.part.current);
                    const next = at < 0 ? 0 : Math.max(0, Math.min(list.count - 1, at + by));
                    if (list.count === 0)
                        return;
                    root.choose(root.part.entries.at(next).key);
                    list.positionViewAtIndex(next, ListView.Contain);
                }
                Keys.onDownPressed: list.step(1)
                Keys.onUpPressed: list.step(-1)
                Keys.onDeletePressed: if (root.chosen || root.keys && root.part.current !== "" && !root.asking && !root.part.busy)
                    root.askDelete()
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Home || event.key === Qt.Key_End) {
                        list.step(event.key === Qt.Key_Home ? -list.count : list.count);
                        event.accepted = true;
                    }
                }

                delegate: PasswordRow {
                    width: ListView.view.width - Tokens.spacingSm
                    selected: row.key === root.part.current
                    keyboardFocus: selected && listKeys.active
                    onClicked: {
                        root.choose(row.key);
                        list.forceActiveFocus(Qt.MouseFocusReason);
                    }
                }
            }
        }

        StateMessage {
            objectName: "listState"
            anchors.fill: rows
            visible: root.listed && list.count === 0 && root.filtered
            glyph: "search"
            text: root.keys ? qsTr("No passkey found") : qsTr("No password found")
        }

        // Another keyring of the Vault is still closed: what is in it is not in the list.
        StateMessage {
            id: partly
            objectName: "partly"
            // Or the file shared between the devices has a trouble that waits for the person.
            readonly property bool locked: root.backend.partly
            visible: !root.keys && root.ready && (locked || root.apart)
            leading: true
            x: head.x
            width: head.width
            y: parent.height - height - Tokens.windowSidebarPanelInset - Tokens.spacingSm
            text: locked ? qsTr("Part of the Vault is locked.") : qsTr("Your other devices may not have the same passwords.")
            actionText: locked ? qsTr("Unlock…") : qsTr("See Why…")
            onActionTriggered: root.act(() => partly.locked ? root.backend.unlock() : root.showDevices())
        }
    }

    // The password chosen -----------------------------------------------------------------------
    UnifiedToolbar {
        id: toolbar
        x: sidebar.width
        width: parent.width - x
        edges: "right"
        window: root
        title: root.keys ? qsTr("Passkeys") : qsTr("Passwords")
        canMinimize: root.backend.canMinimize
        doubleClickAction: root.backend.titlebarDoubleClick

        trailing: ToolbarGroup {
            anchors.verticalCenter: parent ? parent.verticalCenter : undefined

            ToolButton {
                objectName: "check"
                visible: !root.keys
                capsule: true
                enabled: root.canCheck
                iconName: "shield"
                accessibleName: qsTr("Check for easy and reused passwords")
                onClicked: root.check()
            }
            ToolButton {
                objectName: "add"
                visible: !root.keys
                capsule: true
                enabled: root.ready
                iconName: "plus"
                accessibleName: qsTr("New Password")
                onClicked: root.compose()
            }
            ToolButton {
                id: more
                objectName: "more"
                capsule: true
                menuButton: true
                enabled: root.ready
                iconName: "ellipsis-circle"
                accessibleName: qsTr("More")
                onClicked: {
                    const place = more.mapToItem(root.contentItem, 0, more.height + Tokens.spacingXs);
                    moreMenu.byKeyboard = more.visualFocus;
                    moreMenu.openAt(place.x, place.y);
                }
            }
        }
    }

    Item {
        id: pane
        x: sidebar.width
        y: toolbar.height
        width: parent.width - x
        height: parent.height - y

        DetailPane {
            objectName: "detail"
            width: parent.width
            height: foot.y - (foot.height > 0 ? Tokens.spacingSm : 0)
            visible: !root.keys && root.ready && root.backend.current !== ""
            win: root
        }

        PasskeyPane {
            objectName: "passkeys"
            width: parent.width
            height: foot.y - (foot.height > 0 ? Tokens.spacingSm : 0)
            visible: root.keys
            win: root
        }

        StateMessage {
            objectName: "paneState"
            anchors.fill: parent
            visible: !root.keys && root.ready && root.backend.current === "" && root.backend.total > 0
            glyph: "key"
            text: qsTr("Choose a password")
            detail: qsTr("It stays hidden until you confirm that it is you.")
        }

        StateMessage {
            objectName: "empty"
            anchors.fill: parent
            visible: !root.keys && root.ready && root.backend.total === 0
            glyph: "key"
            text: qsTr("No passwords yet")
            detail: qsTr("Those you save in Sanaga appear here, and those you add here are filled by Sanaga. You can also bring the ones of another browser, from the CSV file it exports.")
            actionText: qsTr("Import…")
            onActionTriggered: root.chooseImport()
        }

        StateMessage {
            objectName: "vaultState"
            anchors.fill: parent
            visible: !root.keys && !root.ready
            busy: root.backend.state === "opening" || root.backend.working
            glyph: root.backend.state === "locked" ? "lock" : "key"
            text: root.backend.state === "locked" ? qsTr("The Vault is locked") : root.backend.state === "absent" ? qsTr("The Vault does not answer") : qsTr("Opening the Vault…")
            detail: root.backend.state === "locked" ? qsTr("Your passwords are in it. It usually opens with your session.")
                : root.backend.state === "absent" ? qsTr("Your passwords are safe in it. Log out, then log in again if it does not come back.") : ""
            actionText: root.backend.working ? "" : root.backend.state === "locked" ? qsTr("Unlock…") : root.backend.state === "absent" ? qsTr("Try Again") : ""
            onActionTriggered: root.act(() => root.backend.state === "locked" ? root.backend.unlock() : root.backend.refresh())
        }

        Column {
            id: foot
            x: Tokens.spacingLg
            width: parent.width - 2 * x
            y: parent.height - height - (height > 0 ? Tokens.spacingLg : 0)

            Text {
                objectName: "notice"
                visible: text !== "" && !root.asking
                width: parent.width
                text: root.warned ? qsTr("The import is not finished. Close the window again to stop it there: the file keeps your passwords in clear.")
                    : root.backend.waiting ? qsTr("Waiting for you to confirm…") : root.importing ? qsTr("Writing to the Vault…")
                    : root.backend.working && root.ready ? qsTr("Reading the Vault…") : root.notice
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyCaptionLineHeight
                color: root.warned || root.failure && !root.backend.waiting && !root.backend.working ? Appearance.colors.danger : Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
                font.weight: Tokens.typographySmallWeight
                Accessible.role: Accessible.AlertMessage
                Accessible.name: text
            }
        }
    }

    MenuPopup {
        id: moreMenu
        objectName: "moreMenu"
        parent: root.contentItem
        focusBack: more
        accessibleName: qsTr("More")
        items: [{id: "code", text: qsTr("New One-Time Code…")}, {id: "devices", text: qsTr("Between Devices…")}, {id: "import", text: qsTr("Import…")}, {id: "export", text: qsTr("Export…"), enabled: root.backend.total > 0}]
        onChosen: id => id === "code" ? root.composeCode(true) : id === "devices" ? root.showDevices() : id === "import" ? root.chooseImport() : root.askExport()
    }

    MenuPopup {
        id: codeMenu
        objectName: "codeMenu"
        parent: root.contentItem
        items: [{id: "setup", text: qsTr("Show the Setup Key…")}].concat(root.backend.entry.kind === "code" ? [] : [{id: "remove", text: qsTr("Remove the Code…"), destructive: true}])
        onChosen: id => root.act(() => id === "setup" ? root.backend.codes.showSetup() : dropCodeSheet.open())
    }

    // The questions -----------------------------------------------------------------------------
    EditSheet {
        id: editSheet
        objectName: "editSheet"
        backend: root.backend
        focusBack: list
    }

    Sheet {
        id: deleteSheet
        objectName: "deleteSheet"
        focusBack: list
        readonly property bool lone: root.backend.entry.kind === "code"
        readonly property bool both: !lone && root.backend.entry.code === true
        title: (deleteSheet.lone ? qsTr("Delete the one-time code of “%1”?") : deleteSheet.both ? qsTr("Delete the password and the one-time code of “%1”?")
            : qsTr("Delete the password of “%1”?")).arg((root.backend.entry.title ?? "").slice(0, 100))
        message: deleteSheet.lone ? dropCodeSheet.warning + "\n" + qsTr("This can’t be undone.") : (deleteSheet.both ? dropCodeSheet.warning + "\n" : "")
            + (root.backend.entry.kind === "network" ? qsTr("Files will ask for it the next time. This can’t be undone.")
            : root.backend.devices.on ? qsTr("Sanaga will no longer fill it, and it goes from your other devices too. This can’t be undone.") : qsTr("Sanaga will no longer fill it. This can’t be undone."))
        destructive: true
        confirmText: qsTr("Delete")
        onAccepted: root.backend.remove()
    }

    CodeSheet {
        id: codeSheet
        objectName: "codeSheet"
        backend: root.backend
        focusBack: list
        onPictureAsked: codePicture.open()
    }

    SetupSheet {
        id: setupSheet
        objectName: "setupSheet"
        codes: root.backend.codes
        focusBack: list
    }

    // The code alone, of a login that stays.
    Sheet {
        id: dropCodeSheet
        objectName: "dropCodeSheet"
        readonly property string warning: qsTr("The site will still ask for a code: turn that off there first, or check that you have another way in.")
        focusBack: list
        title: qsTr("Remove the one-time code of “%1”?").arg((root.backend.entry.title ?? "").slice(0, 100))
        message: dropCodeSheet.warning + "\n" + qsTr("The password stays. This can’t be undone.")
        destructive: true
        confirmText: qsTr("Remove")
        onAccepted: root.backend.removeCode()
    }

    Sheet {
        id: pictureSheet
        objectName: "pictureSheet"
        focusBack: list
        property int codes: 1
        title: qsTr("Move the Picture to Trash?")
        message: pictureSheet.codes === 1 && root.codesOut().length === 0 ? qsTr("The one-time code is added. The picture still holds its key: anyone who has it can make your codes. Empty the Trash afterwards.")
            : root.beforeTheTrash(qsTr("One-time codes added: %1.").arg(pictureSheet.codes), root.codesOut(), qsTr("The picture still holds the keys: anyone who has it can make your codes. Empty the Trash afterwards."))
        confirmText: qsTr("Move to Trash")
        cancelText: qsTr("Keep the Picture")
        onAccepted: root.backend.trashFile()
        onCanceled: root.backend.dropPlan()

        function openFor(codes: int): void {
            pictureSheet.codes = codes;
            pictureSheet.open();
        }
    }

    Sheet {
        id: forgetSheet
        objectName: "forgetSheet"
        focusBack: list
        title: qsTr("Remove the passkey of “%1”?").arg((root.backend.passkeys.entry.site ?? "").slice(0, 100))
        message: qsTr("You can no longer sign in with it. Check first that you have another way in, then remove this passkey on the site too. This can’t be undone.")
        destructive: true
        confirmText: qsTr("Remove")
        onAccepted: root.backend.passkeys.forget()
    }

    ImportSheet {
        id: importSheet
        objectName: "importSheet"
        backend: root.backend
        focusBack: list
    }

    Sheet {
        id: doneSheet
        objectName: "doneSheet"
        property int added: 0
        property int changed: 0
        property int untouched: 0
        property int codes: 0
        focusBack: list
        title: qsTr("Move the File to Trash?")
        message: root.beforeTheTrash(qsTr("Passwords added: %1. Changed: %2.").arg(doneSheet.added).arg(doneSheet.changed) + (doneSheet.codes === 0 ? "" : " " + qsTr("One-time codes added: %1.").arg(doneSheet.codes)), [
            doneSheet.untouched === 0 ? "" : doneSheet.untouched === 1 ? qsTr("1 password was changed in the Vault meanwhile and stays as it is there.")
                : qsTr("%n passwords were changed in the Vault meanwhile and stay as they are there.", "", doneSheet.untouched),
            root.backend.passwordsLeft === 0 ? "" : root.backend.passwordsLeft === 1 ? qsTr("1 password of the file was not kept: look for it in the file before you delete it.")
                : qsTr("%n passwords of the file were not kept: look for them in the file before you delete it.", "", root.backend.passwordsLeft),
            ...root.codesOut()].filter(said => said !== ""), qsTr("The file still holds your passwords in clear: anyone who opens it can read them. Empty the Trash afterwards."))
        confirmText: qsTr("Move to Trash")
        cancelText: qsTr("Keep the File")
        onAccepted: root.backend.trashFile()
        onCanceled: root.backend.dropPlan()

        function openFor(added: int, changed: int, left: int, codes: int): void {
            doneSheet.codes = codes;
            doneSheet.added = added;
            doneSheet.changed = changed;
            doneSheet.untouched = left;
            doneSheet.open();
        }
    }

    Sheet {
        id: exportSheet
        objectName: "exportSheet"
        focusBack: list
        title: qsTr("Export Your Passwords?")
        message: qsTr("The file holds all of them in clear: anyone, and any app, that opens it can read them. Delete it once it has served.")
            + (root.backend.codes.count > 0 ? " " + qsTr("Your one-time codes are not in it.") : "")
        returnCancels: true
        confirmText: qsTr("Export…")
        onAccepted: exportFile.open()
    }

    DevicesSheet {
        id: devicesSheet
        objectName: "devicesSheet"
        focusBack: list
        win: root
        onCreateAsked: {
            devicesSheet.close();
            newDeviceFile.open();
        }
        onUseAsked: {
            devicesSheet.close();
            deviceFile.open();
        }
        onAgainAsked: {
            devicesSheet.close();
            deviceFileSheet.openFor(root.backend.devices.url, false);
        }
        onOffAsked: {
            devicesSheet.close();
            devicesOffSheet.open();
        }
    }

    // On: what it does now, in the place of what was typed.
    Connections {
        target: root.backend.devices

        function onTurnedOn(): void {
            deviceFileSheet.close();
            devicesSheet.open();
        }
        function onTurnedOff(): void {
            root.say(qsTr("Your passwords are no longer shared between devices."), false);
        }
    }

    DeviceFileSheet {
        id: deviceFileSheet
        objectName: "deviceFileSheet"
        focusBack: list
        backend: root.backend
    }

    Sheet {
        id: devicesOffSheet
        objectName: "devicesOffSheet"
        focusBack: list
        title: qsTr("Stop sharing your passwords between devices?")
        message: qsTr("The passwords of this computer stay in the Vault. The file stays where it is, with the passwords in it, for your other devices.")
        confirmText: qsTr("Turn Off")
        onAccepted: root.backend.devices.leave()
    }

    FileDialog {
        id: newDeviceFile
        title: qsTr("Where to keep the file: a folder that travels between your devices")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "kdbx"
        nameFilters: [qsTr("KeePass files (%1)").arg("*.kdbx")]
        onAccepted: root.act(() => deviceFileSheet.openFor(newDeviceFile.selectedFile, true))
    }
    FileDialog {
        id: deviceFile
        title: qsTr("Choose the file of your other device")
        nameFilters: [qsTr("KeePass files (%1)").arg("*.kdbx"), qsTr("All files (*)")]
        onAccepted: root.act(() => deviceFileSheet.openFor(deviceFile.selectedFile, false))
    }
    FileDialog {
        id: codePicture
        title: qsTr("Choose a picture of the QR code")
        nameFilters: [qsTr("Pictures (%1)").arg("*.png *.jpg *.jpeg *.webp *.bmp *.gif"), qsTr("All files (*)")]
        onAccepted: root.backend.codes.considerFile(codePicture.selectedFile)
    }
    FileDialog {
        id: importFile
        title: qsTr("Choose the file of passwords")
        nameFilters: [qsTr("CSV files (%1)").arg("*.csv"), qsTr("All files (*)")]
        onAccepted: root.act(() => root.backend.readFile(importFile.selectedFile))
    }
    FileDialog {
        id: exportFile
        title: qsTr("Export Your Passwords")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "csv"
        nameFilters: [qsTr("CSV files (%1)").arg("*.csv")]
        onAccepted: root.act(() => root.backend.exportTo(exportFile.selectedFile))
    }
}
