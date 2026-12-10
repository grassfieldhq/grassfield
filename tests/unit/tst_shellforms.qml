import QtQuick
import QtTest
import Grassfield.Ui

// The shell's forms recomposed by owner decision Q-35 (cahier des charges section 13) along the UI audit's directions
// (docs/testing/ui-audit-2026-12-09.md, 5.7 and 5.8): the OSD, the capture toolbar, the Apps panel's delete mode and Search's
// field. Each was the copy of another system's form; each now keeps its habit (what it does, its keys, its names for a screen
// reader) in Grassfield's own form. These surfaces need Quickshell and a compositor, so their sources are read and their tokens
// measured; the Switcher's form is tests/unit/tst_selectionroles.qml. Run with QML_XHR_ALLOW_FILE_READ=1.
TestCase {
    name: "ShellForms"

    // The file without its comments: a rule is what the code does, not what a comment says.
    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText.replace(/\/\/.*$/gm, "");
    }

    function raw(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        return xhr.responseText;
    }

    // ---- The OSD (UI audit 5.8: the former top-right pill was a copy) ----

    // The first card of the Feed's column: a banner's width, the column's inset, the floating corner (not a pill: no corner of
    // half its height), the gap of two banners to the one under it.
    function test_theOsdIsACardOfTheFeedsColumn() {
        compare(Tokens.osdWidth, Tokens.notificationBannerWidth, "a banner's width");
        compare(Tokens.osdTopInset, Tokens.notificationCenterInset, "the column's inset");
        compare(Tokens.osdGap, Tokens.notificationBannerGap, "the banners' gap");
        compare(Tokens.osdRadius, Tokens.radiusBanner, "the floating role");
        verify(Tokens.osdRadius < Tokens.osdHeight / 2, "a card, not a pill");
        const text = source("shell/osd/OsdWindow.qml");
        verify(!/radius: (card\.height|Tokens\.osdHeight) \/ 2/.test(text), "no corner of half the card's height");
        verify(/Material \{\s*mistClass: "panel"\s*anchors\.fill: parent\s*radius: Tokens\.osdRadius/.test(text), "the panel class, the floating corner");
        verify(/Region \{\s*id: blur\s*item: card\s*radius: Tokens\.osdRadius/.test(text), "its blur region, the same corner");
        verify(text.indexOf("y: Tokens.menubarHeight + Tokens.osdTopInset") >= 0, "the column's inset under the bar");
        // The banners still make room for it by its height and its gap (shell/notifications/Banners.qml).
        verify(source("shell/notifications/Banners.qml").indexOf("Tokens.osdHeight + Tokens.osdGap") >= 0);
        // The row, the gaps and the level line fit in the card.
        verify(Tokens.spacingMd + Tokens.osdRowHeight + Tokens.spacingSm + Tokens.osdLevelThickness + Tokens.spacingMd <= Tokens.osdHeight);
    }

    // The level drawn as the horizon line: the Dock's 2 px line over the whole range, thickening to 4 px over the level, in the
    // horizon line's colour (the text colour where it falls short on the Mist); the thickness tells the level, and so do the
    // words at the row's end (R-8.4).
    function test_theLevelIsTheHorizonLine() {
        compare(Tokens.osdLineThickness, Tokens.dockLineThickness, "the Dock's line");
        compare(Tokens.osdLevelThickness, Tokens.dockIndicatorThickness, "the Dock's thickened line");
        verify(Tokens.osdLevelThickness > Tokens.osdLineThickness, "the level is a shape");
        const text = source("shell/osd/OsdWindow.qml");
        verify(text.indexOf("Accent.focusRing(Appearance.colors.accentLine, Appearance.colors.materialTint, Appearance.colors.text, Tokens.controlFocusRingMinContrast)") >= 0, "the horizon line's colour");
        verify(/objectName: "osdLine"[\s\S]{0,300}height: Tokens\.osdLineThickness[\s\S]{0,120}color: win\.lineColor/.test(text), "the line");
        verify(/objectName: "osdLevel"[\s\S]{0,900}width: parent\.width \* \(Osd\.muted \? 0 : Osd\.level\)\s*height: Tokens\.osdLevelThickness[\s\S]{0,160}color: win\.lineColor/.test(text), "the level");
        verify(/objectName: "osdValue"[\s\S]{0,400}text: qsTr\("%1%"\)\.arg\(Math\.round\(Osd\.level \* 100\)\)/.test(text), "the level in words");
        verify(/font\.features: \{"tnum": 1\}/.test(text), "in tabular figures");
        verify(text.indexOf("osdBarHeight") < 0 && text.indexOf("id: track") < 0, "no bar");
        // Its names for a screen reader are kept, and the level still jumps under Reduce Motion.
        verify(text.indexOf('qsTr("Volume %1%")') >= 0 && text.indexOf('qsTr("Brightness %1%")') >= 0);
        verify(text.indexOf('qsTr("Keyboard brightness %1%")') >= 0 && text.indexOf('qsTr("Input source %1")') >= 0);
        verify(/Behavior on width \{\s*enabled: !Appearance\.reduceMotion && level\.steady/.test(text));
        verify(!/macOS|pill/.test(raw("shell/osd/OsdWindow.qml")), "no copied form named or justified");
    }
}
