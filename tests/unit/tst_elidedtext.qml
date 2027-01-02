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

    // A styled body in two lines at most (a notification's): cut after its last line, the tooltip in plain words.
    Item {
        id: styledRow
        x: 200
        y: 10
        width: 120
        height: 60

        ElidedText {
            id: styled
            width: parent.width
            textFormat: Text.StyledText
            wrapMode: Text.Wrap
            maximumLineCount: 2
            text: "<b>Backup</b> finished &amp; verified on the external drive, three folders skipped<br>See the log"
        }
    }

    function init() {
        mouseMove(tc, tc.width - 2, tc.height - 2);
        tryVerify(() => !cut.hostHovered && !whole.hostHovered);
        cut.tipEnabled = true;
    }

    // The tooltip over the window's content (its Loader's item), null while there is none.
    function tipOf(text) {
        for (const child of text.Window.contentItem.children) {
            const tip = child.item ?? null;
            if (tip && tip.hasOwnProperty("maxWidth") && tip.hasOwnProperty("tailSide") && tip.text === text.tipText)
                return tip;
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
        const at = tip.mapToItem(tc, 0, 0);
        verify(at.y >= row.y + row.height, "under its host");
        verify(at.x >= 0 && at.x + tip.width <= tc.width, "inside the window");
        mouseMove(tc, tc.width - 2, tc.height - 2);
        tryVerify(() => !cut.tipShown);
        tryVerify(() => tipOf(cut) === null, 1000, "gone after its fade: no tooltip at rest");
    }

    // A long text (a notification of six sentences, What's New) is a column one reads, not a line as wide as the display, and whole
    // (audit of 2026-12-24, A4-43).
    function test_aLongTextIsAColumnInTheTooltip() {
        const shown = cut.text;
        cut.text = tc.longText + ". " + tc.longText + ". " + tc.longText + ". " + tc.longText + ".";
        mouseMove(tc, row.x + 20, row.y + 12);
        tryVerify(() => cut.tipShown, Tokens.controlTooltipDelay * 4);
        const t = tipOf(cut);
        verify(t.width <= Tokens.controlTooltipMaxWidth, "a column: " + t.width);
        const label = labelOf(t);
        verify(label.lineCount > 1, "on several lines");
        verify(!label.truncated, "the whole text");
        cut.text = shown;
    }

    // The text item of a tooltip.
    function labelOf(item) {
        const stack = [item];
        while (stack.length > 0) {
            const it = stack.shift();
            if (it.lineCount !== undefined)
                return it;
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return null;
    }

    function test_noTooltipExistsAtRest() {
        // (after an earlier test's hover, its fade first)
        tryVerify(() => tipOf(cut) === null, 1000);
        compare(tipOf(focused), null);
        compare(tipOf(whole), null);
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

    // A list makes a few of these for each row: the search among the rows is for a text that is cut, and no other.
    function test_onlyACutTextLooksForItsHost() {
        verify(!whole.truncated);
        compare(whole.foundHost, null);
        button.width = 800;
        verify(!buttonLabel.truncated);
        button.width = 160;
        verify(buttonLabel.truncated);
        compare(buttonLabel.effectiveHost, button);
    }

    function test_coveringMouseAreaDoesNotHideIt() {
        verify(String(covered.effectiveHost).indexOf("QQuickMouseArea") === 0, "the covering MouseArea is the host");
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

    function test_aStyledTextCutAfterItsLinesShowsItsWordsInTheTooltip() {
        verify(styled.truncated, "two lines, then cut");
        compare(styled.lineCount, 2);
        compare(styled.tipText, "Backup finished & verified on the external drive, three folders skipped\nSee the log");
        compare(styled.Accessible.name, styled.tipText, "the screen reader hears the words, not the markup");
        mouseMove(tc, styledRow.x + 4, styledRow.y + 4);
        tryVerify(() => styled.tipShown, Tokens.controlTooltipDelay * 4);
        const tip = tipOf(styled);
        verify(tip !== null);
        compare(tip.text, styled.tipText);
        compare(cut.tipText, cut.text, "a plain text shows itself");
    }

    // The three places the UI audit of 2026-12-12 (T11) found cut without a tooltip: the Apps grid's names, Show Card's labels,
    // a notification's body.
    function test_theAuditsCutTextsAreElidedText() {
        const read = path => {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl(path), false);
            xhr.send();
            return xhr.responseText;
        };
        const cases = [
            ["../../shell/apps/AppsCell.qml", "text: root.info.name"],
            ["../../apps/files/qml/CardRow.qml", "id: labelText"],
            ["../../shell/notifications/NotificationContent.qml", "text: root.body"],
            // VQ-092: the last five.
            ["../../shell/notifications/NotificationContent.qml", "objectName: \"origin\""],
            ["../../shell/overlay/ConfirmDialog.qml", "text: modelData"],
            ["../../apps/messages/qml/MessageRow.qml", "objectName: \"writer\""],
            ["../../apps/settings/qml/AddAgendaAccountSheet.qml", "id: chosen"],
            ["../../apps/settings/qml/AddBackupPlaceSheet.qml", "id: label"],
        ];
        for (const [path, marker] of cases) {
            const src = read(path);
            const at = src.indexOf(marker);
            verify(at > 0, marker + " in " + path);
            const open = src.lastIndexOf("{", at);
            const head = src.slice(src.lastIndexOf("\n", open) + 1, open).trim();
            compare(head, "ElidedText", path + ": the cut text is ElidedText");
        }
    }

    // A12-02: a name in Arabic or Hebrew starts where the others start, beside its icon, in the shared text and in a menu's row.
    function test_everyScriptStartsAtTheSameEdge_data() {
        return [{tag: "latin", name: "Maison"}, {tag: "arabic", name: "واي فاي العائلة"}, {tag: "hebrew", name: "בית"}, {tag: "chinese", name: "家"}];
    }
    function test_everyScriptStartsAtTheSameEdge(data) {
        for (const file of ["ElidedText.qml", "MenuItem.qml"]) {
            const component = Qt.createComponent(Qt.resolvedUrl("../../ui/Grassfield/Ui/" + file));
            verify(component.status === Component.Ready, component.errorString());
            const item = component.createObject(null, {text: data.name, width: 300});
            const label = file === "ElidedText.qml" ? item : findLabel(item, data.name);
            verify(label !== null, file);
            compare(label.effectiveHorizontalAlignment, Text.AlignLeft, file);
            item.destroy();
        }
    }
    function findLabel(item, text) {
        for (const c of item.children) {
            if (c.text === text && c.effectiveHorizontalAlignment !== undefined)
                return c;
            const inner = findLabel(c, text);
            if (inner !== null)
                return inner;
        }
        return null;
    }
}
