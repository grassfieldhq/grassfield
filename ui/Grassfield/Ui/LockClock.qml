import QtQuick
import "LockFace.js" as Face

// The date and the clock of the lock face (cahier des charges § 6.8, R-5.3.2, R-5.3.4, R-5.3.5; docs/design-system.md section
// 12.16), shared by the lock screen (shell/security/lock/LockView.qml) and the login screen (packaging/greetd/ui), ADR-0071's
// amendment of the shared lock face: the date in Inter Display at lock.dateSize in the region's order (LockFace.datePattern on the
// translated "dddd d MMMM", UI audit 2026-11-05 U24), the clock in the heading face's clock role (ClockText: Fraunces 96/400,
// digits in fixed cells) without AM/PM, 12 or 24 h by the menu bar's own setting (`hours`, LockFace.clockFormat; UI audit
// 2026-12-09, 5.9: the two clocks could differ).
// Display only and palette-free: the host gives the time (`date`; the lock its WallClock through FixedTime, the login screen its
// own timer) and the text colour (the lock face is the dark palette whatever the appearance, ADR-0041 S4,
// tests/security/lock_palette.py). The host draws the text shadow (a layer on this item) and places it.
Column {
    id: root

    // The time shown (a JS Date).
    property var date: new Date()
    // 12 or 24 h: the menu bar clock's setting (menubar.clockHours: "auto", "12", "24"), given by the host; the login screen,
    // which has no user settings, keeps "auto" (the locale's).
    property string hours: "auto"
    property color textColor: Tokens.colorDark.text

    Text {
        textFormat: Text.PlainText
        anchors.horizontalCenter: parent.horizontalCenter
        // The region's order: "Wednesday, November 5" where the month comes first (LockFace.datePattern).
        text: Qt.locale().toString(root.date, Face.datePattern(qsTr("dddd d MMMM"), Qt.locale().dateFormat(Locale.ShortFormat)))
        color: root.textColor
        // Inter Display at display sizes, with its tracking, as every display text (Appearance.fontFamilyFor; U24).
        font.family: Appearance.fontFamilyFor(Tokens.lockDateSize)
        font.pixelSize: Tokens.lockDateSize
        font.weight: Tokens.lockDateWeight
        font.letterSpacing: Appearance.trackingFor(Tokens.lockDateSize)
        Accessible.role: Accessible.StaticText
        Accessible.name: text
    }

    // The clock role of the heading face (R-5.3.2, R-5.3.5: Fraunces 96/400, following Text Size): ClockText sets its digits
    // in cells of one width, so the time never moves sideways as it changes (R-5.3.4).
    ClockText {
        anchors.horizontalCenter: parent.horizontalCenter
        text: Qt.formatTime(root.date, Face.clockFormat(Qt.locale().timeFormat(Locale.ShortFormat), root.hours))
        color: root.textColor
        Accessible.role: Accessible.StaticText
        Accessible.name: qsTr("Time: %1").arg(text)
    }
}
