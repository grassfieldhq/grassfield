import QtQuick

// One line under the lock face's password field (docs/design-system.md section 12.16), shared by the lock screen
// (shell/security/lock/LockView.qml: its error line and its notice line) and the login screen (packaging/greetd/ui), ADR-0071's
// amendment of the shared lock face: the message, else the Caps Lock hint while the field infers Caps Lock is on
// (PasswordField.capsLock), else the host's hint, else an empty line that keeps its place. lock.messageSize, centred, at least as wide as the field.
// Said by a screen reader (AlertMessage). No layer and no effect: a failed effect must never hide an error (R12 review of
// 0513f6e); the Mist under it carries gate A2. Palette-free: the host gives the colour (the lock face is the dark palette whatever
// the appearance, ADR-0041 S4, tests/security/lock_palette.py).
Text {
    id: root

    property string message: ""
    property bool capsLock: false
    // What else one can do, while there is nothing to say (the lock: the fingerprint reader waits): the last in line.
    property string hint: ""
    // 0: one line, as wide as it needs (the lock's own words). Otherwise the line wraps at this width (the login screen shows
    // what PAM says, which can be long).
    property real wrapWidth: 0
    property color textColor: Tokens.colorDark.text

    textFormat: Text.PlainText
    width: root.wrapWidth > 0 ? Math.min(root.wrapWidth, Math.max(Tokens.lockFieldWidth, implicitWidth)) : Math.max(Tokens.lockFieldWidth, implicitWidth)
    wrapMode: root.wrapWidth > 0 ? Text.WordWrap : Text.NoWrap
    // Wrapping, the Caption role's line height (lock.messageSize is Caption; UI audit of 2026-12-12, T7); on one line the font's own.
    lineHeightMode: root.wrapMode === Text.NoWrap ? Text.ProportionalHeight : Text.FixedHeight
    lineHeight: root.wrapMode === Text.NoWrap ? 1 : Tokens.typographyCaptionLineHeight
    horizontalAlignment: Text.AlignHCenter
    text: root.message !== "" ? root.message : (root.capsLock ? qsTr("Caps Lock is on") : root.hint !== "" ? root.hint : " ")
    color: root.textColor
    font.family: Appearance.fontFamily
    font.pixelSize: Tokens.lockMessageSize
    font.weight: Tokens.typographyMenuWeight
    Accessible.role: Accessible.AlertMessage
    Accessible.name: text
}
