pragma ComponentBehavior: Bound
pragma Translator: "SecretSheet" // docs/specs/i18n.md
import QtQuick
import Grassfield.Ui
import qs.security

// The secret sheet of one prompter/1 request (ADR-0035 D-9, step 9b; docs/specs/system-dialogs.md section 5), in the one form
// of every alert (Grassfield.Ui's AlertFrame: docs/design-system.md section 12.10; the UI audit of 2026-12-09, section 10.5).
// The authorization sheet shares the form, never the content: no lock or shield, never the authorization sheet's fixed title,
// other buttons (ADR-0035 9-18, amended). From the top:
//  - the requester (only the bridge fills it): its icon (an app's theme icon, else Grassfield's glyph of the role) and the
//    title naming it in Grassfield's words; who asked under it in a plain sentence (its program's name under Details); an
//    unidentified program's executable path under it, in the secondary style;
//  - the caller's own text in a framed block, introduced as such: its title, message and description, plain text in the
//    secondary style, its warning in the danger colour, each capped in lines (the bridge caps them in characters);
//  - the held notice, the fields (one field style and one height: New and Verify for a new password, with a strength meter),
//    the caller's check box, our own error line;
//  - Cancel and OK, Grassfield's labels (decision 9-16), capsules of one width that stack, the default on top, when they do not
//    fit (French, text size 1.3).
// A NetworkManager request (step 9c): the Wi-Fi glyph, the title naming the network (its SSID a quoted field in Grassfield's
// sentence), who asked (the network service of this computer; NetworkManager under Details), the connection's username (WPA2
// Enterprise, read-only), the password field, Show password (the typed characters shown while it is checked, never selectable
// or copyable), Cancel and Join (only for a password of an acceptable length). No caller text.
// A KIO request (step 9e): the globe glyph for KIO's worker (an app's icon, the warning triangle for an unidentified program),
// the title, the server's name on a line of its own (a host name, always whole), who asked under it, the realm framed as the
// server's unverified words, the name field (read-only when the caller fixed the name, absent when it asks for none), the
// password field (no Show password), Remember this password and the line about a vault without a password, Cancel and Connect
// (only with a password, and a name when one is asked).
// A Bluetooth pairing step (step 10): the device's glyph, the title naming the device as a quoted field ("The Bluetooth device
// “Name” asks to connect"), the device's address under it (a device names itself; its address is what tells two apart),
// Grassfield's sentence for the step, then the code (to compare, or to type on the device with how many numbers were typed
// there), or a field for a PIN or a passkey; Cancel and Connect, Decline and Connect for an incoming pairing or service, Cancel
// alone for a code shown.
// Esc cancels. Every string from the caller is plain text (Text.PlainText), one line from the bridge, capped here in lines.
FocusScope {
    id: root

    required property SecretSheetModel model
    // Image URL of an app's icon (SecretAgent resolves model.appIcon in the icon theme), or "".
    property url appIconSource: ""
    // Set by SecretAgent for a held request (SecretSheetModel.heldNotice), else "".
    property string heldNotice: ""
    // False while SecretAgent keeps the keys on its sink: the fields and the check box take no focus and no key.
    property bool inputEnabled: true

    readonly property real cornerRadius: frame.cornerRadius
    readonly property Item surface: frame.surface
    // The frame as drawn during its entrance (it grows from motion.alertFrom while it fades in): the host's blur region follows
    // its scale and comes from half its fade (owner decision Q-47; UI audit of 2026-12-12, C3 and O6).
    readonly property real frameScale: frame.scale
    readonly property real frameOpacity: frame.opacity
    readonly property real pad: frame.pad
    // Rendered line caps of an unidentified program's path and of the caller's text (elided past them; assistive technologies
    // read the whole block). The sheet's own title has none: it is never cut (SecretSheetModel.titleName bounds the name in it).
    readonly property int pathLines: 2
    // Fewer only when the sheet is taller than the screen, so that its title and its buttons stay there: `cut` lines, one at a time, no
    // more than it takes. (GnuPG's prompt is whole when it fits, in eight lines with large text: which key it asks for is in the last ones.)
    readonly property int callerTitleLines: root.cut > 7 ? 1 : 2
    readonly property int messageLines: root.cut > 6 ? 2 : 3
    readonly property int descriptionLines: 8 - Math.min(root.cut, 6)
    property int cut: 0
    // The height of the screen (SecretAgent).
    property real room: 0
    readonly property int warningLines: 2
    readonly property int choiceLines: 2

    onRoomChanged: root.refit()
    onHeldNoticeChanged: root.refit() // (what comes and goes above the buttons: the lines come back with the room)
    onHeightChanged: Qt.callLater(root.fit)

    function refit(): void {
        root.cut = 0;
        Qt.callLater(root.fit);
    }
    function fit(): void {
        while (root.room > 0 && root.height > root.room && root.cut < 8) {
            root.cut++;
            callerColumn.forceLayout();
            frame.settle();
        }
    }

    width: frame.width
    height: frame.height
    Accessible.role: Accessible.Dialog
    Accessible.name: root.model.serverLine !== "" ? root.model.title + " " + root.model.serverLine : root.model.title
    Accessible.description: root.model.hasCallerText ? [root.model.callerIntro, root.model.callerTitle, root.model.callerMessage, root.model.callerDescription, root.model.callerWarning].filter(s => s !== "").join(" ") : ""

    Keys.onEscapePressed: root.model.cancel()

    // Return on a check box (Show password, Remember this password, the caller's own) is OK's, as in the fields: only while OK can be
    // pressed, and an empty new password is still sent by OK alone (submitNew). ActivationKeys.handReturn calls it.
    function handleKey(key: int, autoRepeat: bool): bool {
        if (key !== Qt.Key_Return && key !== Qt.Key_Enter)
            return false;
        if (!autoRepeat && root.inputEnabled && okButton.visible && okButton.enabled)
            root.press(false);
        return true;
    }

    // The first control a user types into: the (first) password field, or OK for a confirmation. Never while the input is
    // disabled (forcing the focus onto a disabled control would still move this scope's focus to it). Read from the request
    // itself: the sheet is made as the request arrives, before every binding of the model has followed it.
    function focusField(): void {
        const request = root.model.request;
        if (!root.inputEnabled || !request)
            return;
        if (request.kind === "bluetooth") {
            const mode = request.pairing.mode;
            if (mode === "pin" || mode === "passkey")
                field.forceActiveFocus();
            else if (mode === "display-pin" || mode === "display-passkey")
                cancelButton.forceActiveFocus();
            else
                okButton.forceActiveFocus();
        } else if (request.kind === "kio") {
            if (request.login.nameMode === "edit" && nameField.text === "")
                nameField.forceActiveFocus();
            else
                field.forceActiveFocus();
        } else if (request.kind === "nm")
            field.forceActiveFocus();
        else if (request.kind !== "password")
            okButton.forceActiveFocus();
        else if (request.passwordNew === true)
            newField.forceActiveFocus();
        else
            field.forceActiveFocus();
    }

    // OK (the button: a click, or Space or Return once Tab reached it): the typed password (both fields, read in one step,
    // for a new password) or the confirmation. Only here may a new password be empty (decision 9-24).
    function accept(): void {
        root.press(true);
    }

    // `fromButton`: OK itself, or a field whose Return goes through OK's rule; false for Return on a check box.
    function press(fromButton: bool): void {
        if (root.model.pairing) {
            // A code shown has no OK; a PIN or a passkey goes only at its length (its form is checked when sent).
            if (root.model.asksCode) {
                if (root.model.pairingReady(field.length))
                    field.submit();
            } else if (!root.model.displaysCode) {
                root.model.submit(null, null);
            }
            return;
        }
        if (root.model.server) {
            // Connect only with a password, and a name when one is asked: the fields keep what was typed otherwise.
            if (root.model.serverReady(field.length, nameField.text.length))
                field.submit();
            return;
        }
        if (root.model.network) {
            // Join only for a password of an acceptable length (and a name): the field keeps what was typed otherwise.
            if (root.model.networkReady(field.length))
                field.submit();
            return;
        }
        if (!root.model.asksPassword) {
            root.model.submit(null, null);
            return;
        }
        if (!root.model.passwordNew) {
            field.submit();
            return;
        }
        priv.collecting = true;
        newField.submit();
        verifyField.submit();
        priv.collecting = false;
        root.submitNew(fromButton);
    }

    // Return in Verify (Return in New only moves the focus to Verify): Verify has handed over its text, New's is taken in the
    // same step (PasswordField.submit empties each). Nothing is kept past this call.
    function verifyReturned(password: string): void {
        priv.second = password;
        priv.collecting = true;
        newField.submit();
        priv.collecting = false;
        root.submitNew(false);
    }

    // `fromButton`: OK, not Return. An empty new password is sent only from OK: a stray Return never answers with one
    // (opus review of step 9b, MINOR-1).
    function submitNew(fromButton: bool): void {
        const first = priv.first;
        const second = priv.second;
        priv.first = null;
        priv.second = null;
        if (first === null || second === null)
            return;
        if (!fromButton && first === "" && second === "")
            return;
        root.model.submit(first, second);
    }

    QtObject {
        id: priv
        property bool collecting: false
        property var first: null
        property var second: null
    }

    Component.onCompleted: focusField()

    Connections {
        target: root.model

        function onRequestChanged(): void {
            root.refit();
        }
        function onErrorChanged(): void {
            root.refit();
        }

        function onClearRequested(): void {
            field.clear();
            newField.clear();
            verifyField.clear();
        }
    }

    // The alert's form (AlertFrame: radius.alert, the Mist of the panel class with an alert's elevation, its entrance). Display
    // only.
    AlertFrame {
        id: frame

        // The requester's icon: an app's own, else the glyph of its role (a key for the vault, GnuPG and SSH, a warning
        // triangle for an unidentified program). Never a lock or a shield: those are the authorization sheet's.
        Item {
            objectName: "secretIcon"
            width: Tokens.panelAlertIconFrame
            height: Tokens.panelAlertIconFrame

            Image {
                id: appIcon
                objectName: "secretAppIcon"
                // Its tile, not its picture, begins where the text does, as in the shell's alerts (VQ-059).
                x: -width * Tokens.iconModeSysPlateInset
                width: parent.width
                height: parent.height
                source: root.appIconSource
                sourceSize: Qt.size(Tokens.panelAlertIconFrame * 2, Tokens.panelAlertIconFrame * 2)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                visible: status === Image.Ready
                Accessible.ignored: true
            }

            AlertSymbol {
                objectName: "secretGlyph"
                visible: !appIcon.visible
                name: root.model.glyph
                // The text colour, as the authorization sheet's glyph: legible on the Mist at every transparency (gate A2).
                color: Appearance.colors.text
            }
        }

        // The title: who asks (the bridge's requester, in Grassfield's words) and for what. Never the caller's text.
        ElidedText {
            objectName: "secretTitle"
            // It quotes an outside name (the app's chosen name, a device's or a server's): no window-level tooltip that could
            // draw it outside the sheet's frame, over the field (R12 review of rc14).
            tipEnabled: false
            width: parent.width
            textFormat: Text.PlainText
            text: root.model.title
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.weight: Tokens.typographyTitleWeight
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
            Accessible.role: Accessible.Heading
            Accessible.name: text
        }

        // The server a KIO request is for: whole on as many lines as it takes, never cut (two sheets one after the other could not be told
        // apart). A host name has no spaces: it breaks anywhere.
        Text {
            objectName: "secretServer"
            width: parent.width
            textFormat: Text.PlainText
            text: root.model.serverLine
            visible: text !== ""
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            wrapMode: Text.WrapAnywhere
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }

        // Who asked (a NetworkManager, KIO, pairing or vault request), in a plain sentence: the program the bridge checked the
        // call came from (its name under Details), or a device's address.
        Text {
            objectName: "secretRequester"
            width: parent.width
            textFormat: Text.PlainText
            text: root.model.requesterDetail
            visible: text !== ""
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }

        // An unidentified program's executable, as the bridge read it from the caller's pidfd.
        ElidedText {
            objectName: "secretPath"
            // The caller's own choice: no window-level tooltip that could draw it over the field (R12 review of rc14).
            tipEnabled: false
            width: parent.width
            textFormat: Text.PlainText
            text: root.model.requesterPath
            visible: text !== ""
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            wrapMode: Text.WrapAnywhere
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            maximumLineCount: root.pathLines
            elide: Text.ElideMiddle
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }

        // A pairing step: what is asked, in Grassfield's words (the device's name is only in the title).
        Text {
            objectName: "secretPairingMessage"
            width: parent.width
            textFormat: Text.PlainText
            text: root.model.pairingMessage
            visible: text !== ""
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }

        // The code to compare, or to type on the device: large, its digits apart.
        Text {
            objectName: "secretPairingCode"
            width: parent.width
            textFormat: Text.PlainText
            text: root.model.pairingCode
            visible: text !== ""
            horizontalAlignment: Text.AlignHCenter
            color: Appearance.colors.text
            font.family: Tokens.typographyMonoFamily
            font.pixelSize: Tokens.typographyTitleSize
            font.weight: Tokens.typographyTitleWeight
            font.letterSpacing: Tokens.secretCodeTracking
            Accessible.role: Accessible.StaticText
            Accessible.name: text.split("").join(" ")
        }

        // How many digits were typed on the device (a passkey shown; updated without touching the keyboard).
        Text {
            objectName: "secretPairingProgress"
            width: parent.width
            textFormat: Text.PlainText
            text: root.model.pairingProgress
            visible: text !== ""
            horizontalAlignment: Text.AlignHCenter
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }

        // A service the sheet cannot name: its UUID, as bluetoothd gave it.
        Text {
            objectName: "secretPairingUuid"
            width: parent.width
            textFormat: Text.PlainText
            text: root.model.serviceUuid
            visible: text !== ""
            color: Appearance.colors.textSecondary
            font.family: Tokens.typographyMonoFamily
            font.pixelSize: Tokens.typographyCaptionSize
            wrapMode: Text.WrapAnywhere
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }

        // The caller's text, framed and introduced as the caller's (spec SC3, SC3b): nothing in the sheet vouches for it.
        Rectangle {
            objectName: "secretCallerBlock"
            width: parent.width
            height: callerColumn.implicitHeight + 2 * Tokens.spacingSm
            visible: root.model.hasCallerText
            radius: Tokens.radiusControl
            color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)

            Column {
                id: callerColumn
                x: Tokens.spacingSm
                y: Tokens.spacingSm
                width: parent.width - 2 * Tokens.spacingSm
                spacing: Tokens.spacingXs

                // Upright, as every text of these sheets: it names the program, and an italic draws several Cyrillic letters as Latin ones
                // (т, п, и, д as m, n, u, g), so one name could pass for another.
                Text {
                    objectName: "secretCallerIntro"
                    width: parent.width
                    textFormat: Text.PlainText
                    text: root.model.callerIntro
                    color: Appearance.colors.textSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                    wrapMode: Text.Wrap
                    lineHeightMode: Text.FixedHeight
                    lineHeight: Tokens.typographyCaptionLineHeight
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text
                }

                Repeater {
                    model: [{key: "title", text: root.model.callerTitle, lines: root.callerTitleLines}, {key: "message", text: root.model.callerMessage, lines: root.messageLines}, {key: "description", text: root.model.callerDescription, lines: root.descriptionLines}]

                    ElidedText {
                        required property var modelData
                        objectName: "secretCaller_" + modelData.key
                        // The caller's text stays inside its frame (ADR-0035): no tooltip, which would draw it above the sheet, outside the frame.
                        tipEnabled: false
                        width: callerColumn.width
                        visible: text !== ""
                        textFormat: Text.PlainText
                        text: modelData.text
                        color: Appearance.colors.textSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCaptionSize
                        font.weight: Tokens.typographySmallWeight
                        wrapMode: Text.Wrap
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.typographyCaptionLineHeight
                        maximumLineCount: modelData.lines
                        elide: Text.ElideRight
                        Accessible.role: Accessible.StaticText
                        Accessible.name: text
                    }
                }

                ElidedText {
                    objectName: "secretCaller_warning"
                    tipEnabled: false
                    width: parent.width
                    visible: text !== ""
                    textFormat: Text.PlainText
                    text: root.model.callerWarning
                    color: Appearance.colors.danger
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                    wrapMode: Text.Wrap
                    lineHeightMode: Text.FixedHeight
                    lineHeight: Tokens.typographyCaptionLineHeight
                    maximumLineCount: root.warningLines
                    elide: Text.ElideRight
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text
                }
            }
        }

        Text {
            objectName: "secretHeldNotice"
            width: parent.width
            textFormat: Text.PlainText
            text: root.heldNotice
            visible: root.heldNotice !== ""
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            font.weight: Tokens.typographyTitleWeight
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }

        // A WPA2 Enterprise network's username, as the connection holds it: read-only, since NetworkManager keeps only
        // secrets from an agent's reply (opus review of step 9c, MAJOR).
        ElidedText {
            objectName: "secretIdentity"
            // Any program of the session can add a connection with its own username: no window-level tooltip that could
            // draw it over the field (R12 review of rc14).
            tipEnabled: false
            width: parent.width
            textFormat: Text.PlainText
            text: root.model.showsIdentity ? qsTr("Username: %1").arg(root.model.identity) : ""
            visible: text !== ""
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            wrapMode: Text.WrapAnywhere
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            maximumLineCount: 2
            elide: Text.ElideRight
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }

        // A server's name (step 9e): not a secret (the name the caller gave, at first), so a plain field; KIO's client takes
        // it back from the reply, unlike NetworkManager. Read-only when the caller fixed the name.
        TextField {
            id: nameField
            objectName: "secretName"
            visible: root.model.asksName
            enabled: root.inputEnabled && root.model.canSubmit
            readOnly: !visible || !enabled || root.model.nameReadOnly
            width: parent.width
            height: visible ? Tokens.panelAlertFieldHeight : 0
            text: root.model.loginName
            placeholderText: qsTr("Name")
            accessibleName: qsTr("Name")
            inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            onTextEdited: root.model.loginName = text
            onAccepted: field.forceActiveFocus()
        }

        PasswordField {
            id: field
            objectName: "secretField"
            visible: root.model.asksPassword && !root.model.passwordNew
            enabled: root.inputEnabled && root.model.canSubmit
            width: parent.width
            height: visible ? Tokens.panelAlertFieldHeight : 0
            placeholder: root.model.pairingMode === "pin" ? qsTr("PIN") : root.model.pairingMode === "passkey" ? qsTr("Code") : qsTr("Password")
            accessibleName: root.model.pairingMode === "pin" ? qsTr("PIN") : root.model.pairingMode === "passkey" ? qsTr("Code") : qsTr("Password")
            // Show password (a network's only): the characters as typed, never anywhere else than in this field.
            reveal: root.model.network && root.model.showPassword
            // Shown, it is never selectable or copyable (opus review of step 9c, MINOR): not to the clipboard, not to the
            // primary selection. A server's field is never shown (no Show password), so the guard only waits there.
            copyable: false
            // A network's Return goes through Join's rule, a server's and a pairing code's through Connect's (accept): a password
            // too short, a missing name, or a code of the wrong length keeps what was typed.
            submitOnReturn: !root.model.network && !root.model.server && !root.model.asksCode
            onReturnPressed: root.accept()
            onSubmitted: password => root.model.submit(password, null)
        }

        PasswordField {
            id: newField
            objectName: "secretNewField"
            visible: root.model.passwordNew
            enabled: root.inputEnabled && root.model.canSubmit
            allowEmpty: true
            // Return moves on to Verify and hands nothing over (OK takes both fields).
            submitOnReturn: false
            width: parent.width
            height: visible ? Tokens.panelAlertFieldHeight : 0
            placeholder: qsTr("New password")
            accessibleName: qsTr("New password")
            onReturnPressed: verifyField.forceActiveFocus()
            onSubmitted: password => {
                if (priv.collecting)
                    priv.first = password;
            }
        }

        PasswordField {
            id: verifyField
            objectName: "secretVerifyField"
            visible: root.model.passwordNew
            enabled: root.inputEnabled && root.model.canSubmit
            allowEmpty: true
            width: parent.width
            height: visible ? Tokens.panelAlertFieldHeight : 0
            placeholder: qsTr("Verify")
            accessibleName: qsTr("Verify the new password")
            onSubmitted: password => {
                if (priv.collecting)
                    priv.second = password;
                else
                    root.verifyReturned(password);
            }
        }

        // The new password's strength, from its length only (SecretSheetModel.strengthOf).
        Column {
            id: strengthMeter
            objectName: "secretStrength"
            readonly property int level: root.model.strengthOf(newField.length)
            visible: root.model.showsStrength
            width: parent.width
            spacing: Tokens.spacingXs

            ProgressBar {
                width: parent.width
                from: 0
                to: 3
                value: strengthMeter.level
                accessibleName: strengthLabel.text
            }

            Text {
                id: strengthLabel
                width: parent.width
                textFormat: Text.PlainText
                text: [qsTr("Password strength: none"), qsTr("Password strength: weak"), qsTr("Password strength: fair"), qsTr("Password strength: strong")][strengthMeter.level]
                color: Appearance.colors.textSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyCaptionLineHeight
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }
        }

        // Show password (a network's): the field shows the characters as typed while it is checked.
        CheckBox {
            id: showPasswordBox
            objectName: "secretShowPassword"
            visible: root.model.network
            enabled: root.inputEnabled && root.model.canSubmit
            width: parent.width
            text: qsTr("Show password")
            checked: root.model.showPassword
            onToggled: root.model.showPassword = checked
        }

        // The caller's check box (gcr's choice: its label is the caller's text, capped in lines), or a server's Remember this
        // password (Grassfield's label).
        CheckBox {
            id: choiceBox
            objectName: "secretChoice"
            // Its label is the caller's text: no window-level tooltip (R12 review of rc14).
            tipEnabled: false
            visible: root.model.hasChoice
            enabled: root.inputEnabled && root.model.canSubmit
            width: parent.width
            text: root.model.choiceLabel
            checked: root.model.choice
            onToggled: root.model.choice = checked
        }

        // The keyring that would keep a remembered password has no password (decision 9-45): said under Remember, whether or
        // not it is checked.
        Text {
            objectName: "secretKeyringNotice"
            width: parent.width
            textFormat: Text.PlainText
            text: root.model.keyringNotice
            visible: text !== ""
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }

        Text {
            objectName: "secretError"
            width: parent.width
            textFormat: Text.PlainText
            text: root.model.error
            visible: text !== ""
            color: Appearance.colors.danger
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            Accessible.role: Accessible.AlertMessage
            Accessible.name: text
        }

        // The program the bridge resolved (NetworkManager, KIO, gnome-keyring), under Details: an identifier, closed until asked
        // for, reached with Tab. Not while SecretAgent keeps the keys on its sink.
        AlertDetails {
            objectName: "secretDetails"
            enabled: root.inputEnabled
            width: parent.width
            lines: root.model.requesterDetails
        }

        // Capsules of one width filling the row, stacked with the default on top when they do not fit (AlertButtons). One button
        // (a code shown: Cancel alone) fills the row. Grassfield's labels, never the caller's.
        footer: AlertButtons {
            id: buttonRow
            width: parent.width

            Button {
                id: cancelButton
                objectName: "secretCancel"
                capsule: true
                text: root.model.authorizes ? qsTr("Decline") : qsTr("Cancel")
                onClicked: root.model.cancel()
            }

            Button {
                id: okButton
                objectName: "secretOk"
                capsule: true
                primary: true
                text: root.model.network ? qsTr("Join") : root.model.server || root.model.pairing ? qsTr("Connect") : qsTr("OK")
                // A code shown has no OK: only Cancel (decision 10-6).
                visible: !root.model.displaysCode
                enabled: root.model.canSubmit && (root.model.network ? root.model.networkReady(field.length) : !root.model.server || root.model.serverReady(field.length, nameField.text.length)) && (!root.model.asksCode || root.model.pairingReady(field.length))
                onClicked: root.accept()
            }
        }
    }
}
