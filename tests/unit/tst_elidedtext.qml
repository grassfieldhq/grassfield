import QtQuick
import QtTest
import QtQuick.Templates as T
import Grassfield.Ui

// ElidedText (R-8.5, docs/design-system.md section 16.1): a cut label ends in an ellipsis and shows its whole text in the
// shared Tooltip on hover and on keyboard focus of its host, and only when it is cut; its accessible name is whole.
TestCase {
    id: tc

    name: "ElidedText"
    width: 400
    height: 260
    visible: true
    when: windowShown

    readonly property string longText: "Confidentialité et sécurité des données personnelles"

    // A row that holds the text: its hover shows the tooltip.
    Rectangle {
        id: row
        x: 10
        y: 10
        width: 120
        height: 24
        color: "transparent"

        ElidedText {
            id: cut
            anchors.fill: parent
            text: tc.longText
        }
    }

    // A text that fits: no tooltip, ever.
    Rectangle {
        id: wideRow
        x: 10
        y: 60
        width: 380
        height: 24
        color: "transparent"

        ElidedText {
            id: whole
            anchors.fill: parent
            text: "Sound"
        }
    }

    // A focusable host whose keyboard focus shows the tooltip at once.
    FocusScope {
        id: focusHost
        x: 10
        y: 110
        width: 100
        height: 24
        activeFocusOnTab: true

        KeyFocus {
            id: keyFocus
        }

        ElidedText {
            id: focused
            anchors.fill: parent
            host: focusHost
            hostFocused: keyFocus.active
            text: tc.longText
        }
    }

    // A button-like control: found as the host, its whole area answers the hover.
    T.AbstractButton {
        id: button
        x: 10
        y: 160
        width: 160
        height: 24
        hoverEnabled: true

        contentItem: ElidedText {
            id: buttonLabel
            leftPadding: 40
            text: tc.longText
        }
    }

    // A row whose MouseArea (hover on) covers the text: the passive handler still sees the pointer.
    Item {
        id: coveredRow
        x: 10
        y: 210
        width: 100
        height: 24

        ElidedText {
            id: covered
            anchors.fill: parent
            text: tc.longText
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
        }
    }

    function init() {
        mouseMove(tc, tc.width - 2, tc.height - 2);
        tryVerify(() => !cut.hostHovered && !whole.hostHovered);
        cut.tipEnabled = true;
    }

    function tipOf(text) {
        for (const child of text.Window.contentItem.children) {
            if (child.hasOwnProperty("maxWidth") && child.text === text.text && child.hasOwnProperty("tailSide"))
                return child;
        }
        return null;
    }

    function test_cutTextEndsInAnEllipsisAndKeepsItsName() {
        verify(cut.truncated);
        compare(cut.elide, Text.ElideRight);
        compare(cut.Accessible.name, tc.longText);
        compare(cut.Accessible.role, Accessible.StaticText);
        verify(!whole.truncated);
        compare(whole.Accessible.name, "Sound");
    }

    function test_hoverOverTheHostShowsTheWholeText() {
        // Over the row, not over the glyphs only.
        mouseMove(tc, row.x + row.width - 2, row.y + row.height / 2);
        tryVerify(() => cut.hostHovered);
        tryVerify(() => cut.tipShown, Tokens.controlTooltipDelay * 4);
        const tip = tipOf(cut);
        verify(tip !== null, "the tooltip lives over the window's content");
        compare(tip.text, tc.longText);
        verify(tip.y >= row.y + row.height, "under its host");
        verify(tip.x >= 0 && tip.x + tip.width <= tc.width, "inside the window");
        mouseMove(tc, tc.width - 2, tc.height - 2);
        tryVerify(() => !cut.tipShown);
    }

    function test_textThatFitsShowsNoTooltip() {
        mouseMove(tc, wideRow.x + 4, wideRow.y + wideRow.height / 2);
        wait(Tokens.controlTooltipDelay * 2);
        verify(!whole.tipShown);
        verify(!whole.hostHovered, "no hover handling on a text that is not cut");
    }

    function test_tipEnabledFalseKeepsItOff() {
        cut.tipEnabled = false;
        mouseMove(tc, row.x + 4, row.y + row.height / 2);
        wait(Tokens.controlTooltipDelay * 2);
        verify(!cut.tipShown);
    }

    function test_keyboardFocusShowsItAtOnceButNotAClick() {
        focusHost.forceActiveFocus();
        verify(keyFocus.active);
        tryVerify(() => focused.tipShown, Tokens.controlTooltipDelay / 2);
        focusHost.focus = false;
        tc.forceActiveFocus();
        tryVerify(() => !focused.tipShown);
        // A click gives the host the pointer's focus: the hover shows the tooltip, not the focus.
        mousePress(focusHost, 4, 4);
        focusHost.forceActiveFocus();
        mouseRelease(focusHost, 4, 4);
        verify(!keyFocus.active);
        compare(focused.hostFocused, false);
    }

    function test_buttonIsFoundAsTheHost() {
        compare(buttonLabel.effectiveHost, button);
        compare(cut.effectiveHost, cut);
        verify(buttonLabel.truncated);
        // The left of the button, outside the label's glyphs, still shows it.
        mouseMove(tc, button.x + 4, button.y + button.height / 2);
        tryVerify(() => buttonLabel.tipShown, Tokens.controlTooltipDelay * 4);
        mouseMove(tc, tc.width - 2, tc.height - 2);
        tryVerify(() => !buttonLabel.tipShown);
    }

    function test_coveringMouseAreaDoesNotHideIt() {
        verify(covered.effectiveHost !== covered && covered.effectiveHost.hoverEnabled, "the covering MouseArea is the host");
        mouseMove(tc, coveredRow.x + 4, coveredRow.y + coveredRow.height / 2);
        tryVerify(() => covered.tipShown, Tokens.controlTooltipDelay * 4);
    }

    function test_growingTheBoxRemovesTheTooltip() {
        mouseMove(tc, row.x + 4, row.y + row.height / 2);
        tryVerify(() => cut.tipShown, Tokens.controlTooltipDelay * 4);
        row.width = 380;
        verify(!cut.truncated);
        tryVerify(() => !cut.tipShown);
        row.width = 120;
    }
}
