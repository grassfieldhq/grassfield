import QtQuick
import "LockFace.js" as Face

// Password entry shared by the lock screen, the authorization dialog, the secret sheets (shell/security) and the login screen
// (packaging/greetd/ui, ADR-0071). The text lives only in the TextInput: submit() hands it over once and empties the field in
// the same step, and moveTo() gives it to another PasswordField the same way; nothing else reads it (tests/ci/greeter_ui.py). Copy, undo history and input-method prediction are off (Password echo, sensitive-data hints). A field
// shown as typed (reveal) keeps Qt's normal-echo behaviour, copy included, unless `copyable` is false
// (a secret sheet's Show password: opus review of step 9c).
// In Grassfield.Ui since the login screen shares it (ADR-0071, amendment of the shared lock face): moved from
// shell/security unchanged, the two words below added (busyText, submitName). What the host does with the password it is handed
// (PAM, polkit, greetd) stays with the host. R12: a change here is a change of every password entry of the session.
// Its box is the shared field's (FieldFrame, the one TextField draws): a password field beside a name field is one field style,
// one height (panel.alertFieldHeight) in an alert (UI audit of 2026-12-09, section 10.5). The box takes this field's fill, and
// shows its edge and its ring only while the host keeps the ring (`focusRing`): the lock face's form (the lock and the login
// screen: the dark inset, radius 26, no ring) gives every colour itself and turns the ring off, so nothing of the box follows the
// appearance there (tests/security/lock_palette.py), and keeps its wider text inset. Nothing of the box reaches the text input.
FocusScope {
    id: root

    property string placeholder: qsTr("Enter Password")
    // The placeholder while an attempt is checked (busy).
    property string busyText: qsTr("Checking…")
    property string accessibleName: qsTr("Password")
    // The name of the return arrow for assistive technologies (showSubmit): what the arrow does.
    property string submitName: qsTr("Unlock")
    property color textColor: Appearance.colors.text
    property color placeholderColor: Appearance.colors.textSecondary
    // The shared field's fill (FieldFrame.fieldFill: the window paper in the light appearance, the text colour at fillOpacity in
    // the dark one), unless the host gives its own.
    property color fillColor: box.fieldFill
    // The shared keyboard focus ring (FocusRing: outside the field, as on every other field) while the field has the focus.
    // Off on the lock, whose field always holds the keyboard: its blinking caret is the cue (UI audit 2026-11-05 U23).
    // Display only: it never changes the field's geometry, focus or input.
    property bool focusRing: true
    // The inset of its text: the shared field's, or the wider one of the lock face's capsule (no ring).
    property real textInset: root.focusRing ? Tokens.spacingSm : Tokens.spacingMd
    // Where the placeholder (and "Checking…") sits: centred in the lock's capsule; leading elsewhere.
    property int placeholderAlignment: Text.AlignLeft
    // Selection (Shift+arrows, Ctrl+A) as in every other text field of the shell, where it follows the
    // accent (highlight) colour: the accent behind the dots, drawn in the text colour made for it (gate A2).
    property color selectionColor: Appearance.colors.accent
    property color selectedTextColor: Appearance.colors.accentText
    property real radius: Tokens.radiusControl
    property int fontSize: Tokens.typographyBodySize
    // Return-arrow button inside the field, shown once something is typed (lock screen).
    property bool showSubmit: false
    // Read-only while an attempt is being checked (the placeholder then says so).
    property bool busy: false
    // Show the typed text (PAM/polkit prompts that are not secret, e.g. a user name; a secret sheet's Show password).
    property bool reveal: false
    // False: while the text is shown (reveal), nothing of it can be selected, copied or cut (keys or mouse), so neither the
    // clipboard nor the primary selection ever gets it; hidden, Qt's password echo copies nothing anyway. True (the default)
    // keeps the TextInput's own behaviour (the polkit sheet's visible answers).
    property bool copyable: true
    readonly property bool guarded: root.reveal && !root.copyable
    // An empty field is handed over too (a secret sheet's new password: gcr's caller then offers to store passwords
    // unencrypted, ADR-0035 D-9). Off for the lock and the authorization sheet: an empty field sends nothing there.
    property bool allowEmpty: false
    // Return hands the text over (submit). False: Return only emits returnPressed and the text stays (a secret sheet's New
    // field, whose Return moves on to Verify: opus review of step 9b, MINOR-1). True for the lock and the authorization
    // sheet.
    property bool submitOnReturn: true
    // A host's first look at a key, before the text input: function(event): bool, true when the host took it (the lock: the key that
    // only woke the displays). null: none.
    property var keyFilter: null

    // The window has the keyboard. The focus inside a window is given before (a sheet shown without the keyboard: a held request):
    // the ring and the caret wait for it, so they never promise a field that takes no key. Display only.
    readonly property bool keyboardHere: root.Window.active

    readonly property bool empty: input.length === 0
    // How many characters are typed (a new password's strength meter reads only this, never the text).
    readonly property int length: input.length
    // Inferred from typed letters (see LockFace.capsLockFromKey); false until known.
    readonly property bool capsLock: priv.caps

    signal submitted(string password)
    // Return was pressed while submitOnReturn is false (nothing is handed over).
    signal returnPressed
    // The user typed something (no text is passed on).
    signal edited

    implicitWidth: Tokens.lockFieldWidth
    implicitHeight: Tokens.panelAlertFieldHeight
    opacity: enabled ? 1 : Tokens.materialDisabledOpacity
    Accessible.role: Accessible.EditableText
    Accessible.name: root.accessibleName
    // Qt gives assistive technologies no name for a password text: the description, which it keeps, says which field it is.
    Accessible.description: root.reveal ? "" : root.accessibleName
    Accessible.passwordEdit: !root.reveal
    Accessible.focusable: true
    // The keyboard is in the text input, which assistive technologies never see (Qt would send them what it holds), and Qt tells nothing of the
    // focus of an item they do not see: told here. Untold, a screen reader stays on the field before and says each letter typed here aloud.
    Accessible.focused: input.activeFocus && root.keyboardHere
    // Tab and Shift+Tab reach the field, in the reading order (R-8.3). On the scope, not on its text input: a host's KeyNavigation
    // (the login screen's) still has the first word.
    activeFocusOnTab: true

    QtObject {
        id: priv
        property bool caps: false
    }

    onGuardedChanged: if (guarded)
        input.deselect()

    function clear(): void {
        input.clear();
    }

    // A letter pressed on another control of the host, which gives the keyboard back to the field (the lock's Change User).
    // Control characters (Esc, Backspace, Tab) are not letters.
    function type(letter: string): void {
        if (root.enabled && !root.busy && !/[\x00-\x1f\x7f]/.test(letter))
            input.insert(input.cursorPosition, letter);
    }

    // What is typed goes on in another field of the same question (the lock's, on the display the keyboard went to): taken out here, then
    // put there, so that one field alone holds it. A field that takes no key gets nothing, and what is typed stays here. Says whether
    // something moved.
    function moveTo(field: PasswordField): bool {
        if (root.empty || field === null || field === root || !field.enabled || field.busy)
            return false;
        const secret = input.text;
        input.clear();
        field.receive(secret);
        return true;
    }

    // The other end of moveTo(): at the caret, which an empty field has at its start.
    function receive(text: string): void {
        if (root.enabled && !root.busy)
            input.insert(input.cursorPosition, text);
    }

    function submit(): void {
        if (!root.enabled || root.busy)
            return;
        const secret = input.text;
        input.clear();
        if (secret.length > 0 || root.allowEmpty)
            root.submitted(secret);
    }

    // The shared field box: fill, edge and the ring outside it (display only).
    FieldFrame {
        id: box
        objectName: "passwordBox"
        anchors.fill: parent
        fieldRadius: root.radius
        color: root.fillColor
        edgeShown: root.focusRing
        ringShown: root.focusRing && input.activeFocus && root.keyboardHere
    }

    // Increase Contrast outlines the lock face's inset too, which has no shared edge: in the field's own text colour, the host's, so
    // nothing here follows the appearance.
    Rectangle {
        objectName: "passwordOutline"
        anchors.fill: parent
        visible: !root.focusRing && Appearance.increaseContrast
        radius: root.radius
        color: "transparent"
        border.width: PixelGrid.stroke(Tokens.controlBorderWidth, box.pixelRatio)
        border.color: Appearance.withAlpha(root.textColor, Tokens.materialBorderOpacity)
    }

    TextInput {
        id: input
        objectName: "passwordText"
        anchors {
            left: parent.left
            right: submitButton.visible ? submitButton.left : parent.right
            leftMargin: root.textInset
            rightMargin: submitButton.visible ? Tokens.spacingXs : root.textInset
            verticalCenter: parent.verticalCenter
        }
        focus: true
        cursorVisible: input.activeFocus && !input.readOnly && root.keyboardHere
        clip: true
        readOnly: root.busy
        echoMode: root.reveal ? TextInput.Normal : TextInput.Password
        // Guarded: no mouse selection (on Wayland a mouse selection fills the primary selection), and a selection made
        // while hidden is dropped as the text shows.
        selectByMouse: !root.guarded
        passwordCharacter: "●"
        passwordMaskDelay: 0
        // "Sensitive" is what tells the process that the text stays in it, shown or not (ui/i18n/inputsecrets.h: the input method gets no
        // text, no position, and always the hint "hidden", which Qt Quick takes back from a field with dots).
        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | (root.reveal ? 0 : Qt.ImhHiddenText)
        color: root.textColor
        selectionColor: root.selectionColor
        selectedTextColor: root.selectedTextColor
        font.family: Appearance.fontFamily
        font.pixelSize: root.fontSize
        // Half a dot between two dots and before the caret (VQ-044: they touched); the shown password keeps the typeface's own.
        font.letterSpacing: root.reveal ? 0 : Tokens.controlPasswordDotGap
        verticalAlignment: TextInput.AlignVCenter
        Accessible.ignored: true

        onAccepted: root.submitOnReturn ? root.submit() : root.returnPressed()
        onTextEdited: root.edited()
        onSelectedTextChanged: if (root.guarded && input.selectedText.length > 0)
            input.deselect()

        Keys.onPressed: event => {
            if (root.keyFilter && root.keyFilter(event)) {
                event.accepted = true;
                return;
            }
            // Guarded: Copy, Cut, Select All and every Shift selection key stop here, before the TextInput sees them.
            if (root.guarded && (event.matches(StandardKey.Copy) || event.matches(StandardKey.Cut) || event.matches(StandardKey.SelectAll)
                    || ((event.modifiers & Qt.ShiftModifier) !== 0 && [Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down, Qt.Key_Home, Qt.Key_End, Qt.Key_PageUp, Qt.Key_PageDown].indexOf(event.key) >= 0))) {
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Escape && input.length > 0) {
                input.clear();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_CapsLock) {
                priv.caps = !priv.caps;
                return;
            }
            const caps = Face.capsLockFromKey(event.text, (event.modifiers & Qt.ShiftModifier) !== 0);
            if (caps !== null)
                priv.caps = caps;
        }
    }

    Text {
        textFormat: Text.PlainText
        anchors.fill: input
        text: root.busy ? root.busyText : root.placeholder
        visible: root.empty
        color: root.placeholderColor
        font.family: Appearance.fontFamily
        font.pixelSize: root.fontSize
        horizontalAlignment: root.placeholderAlignment
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        Accessible.ignored: true
    }

    // Return arrow (lock screen): same action as pressing Return.
    Item {
        id: submitButton
        visible: root.showSubmit && !root.empty
        width: Tokens.lockSubmitSize
        height: Tokens.lockSubmitSize
        anchors {
            right: parent.right
            rightMargin: (root.height - height) / 2
            verticalCenter: parent.verticalCenter
        }
        Accessible.role: Accessible.Button
        Accessible.name: root.submitName
        Accessible.onPressAction: root.submit()

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Appearance.withAlpha(root.textColor, Tokens.lockSubmitFillOpacity)
        }

        // Under the pointer, the same again: at once, and a fade when it goes (docs/design-system.md section 8).
        Rectangle {
            objectName: "submitHover"
            anchors.fill: parent
            radius: width / 2
            color: Appearance.withAlpha(root.textColor, Tokens.lockSubmitFillOpacity)
            opacity: submitMouse.containsMouse ? 1 : 0
            visible: opacity > 0
            HoverFade on opacity {}
        }

        Icon {
            followsText: false
            anchors.centerIn: parent
            name: "chevron-right"
            size: Tokens.menuIconSize
            color: root.textColor
        }

        MouseArea {
            id: submitMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.submit()
        }
    }
}
