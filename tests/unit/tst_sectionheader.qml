import QtQuick
import QtTest
import Grassfield.Ui

// The one caption of a group of rows (docs/design-system.md section 12.21; section 5, Headline; UI audit of 2026-12-09, 8.4):
// 13/600 in the text colour, an optional Callout description in the secondary colour, at the labels' inset; never
// a heading role, never 700, never capitals; a heading for assistive technologies.
TestCase {
    id: tc
    name: "SectionHeader"
    width: 400
    height: 300
    visible: true
    when: windowShown

    SectionHeader {
        id: plain
        width: 320
        text: "Battery"
        inset: Tokens.spacingMd
    }

    SectionHeader {
        id: described
        y: 80
        width: 200
        text: "Displays connected"
        detail: "Arrange the displays by dragging them; the white bar marks the display with the menu bar."
    }

    function find(root, name) {
        for (let i = 0; i < root.children.length; i++) {
            const c = root.children[i];
            if (c.objectName === name)
                return c;
            const r = find(c, name);
            if (r)
                return r;
        }
        return null;
    }

    function test_theHeadlineRole() {
        const title = find(plain, "sectionTitle");
        compare(title.text, "Battery");
        compare(title.font.pixelSize, Tokens.typographyHeadlineSize, "Headline, 13");
        compare(title.font.weight, Tokens.typographyTitleWeight, "600, not 700");
        compare(Tokens.typographyTitleWeight, 600);
        compare(title.font.family, Appearance.fontFamily);
        verify(title.role === undefined, "never a heading role (R-5.3.2)");
        compare(title.font.capitalization, Font.MixedCase, "sentence case, never capitals");
        verify(Qt.colorEqual(title.color, Appearance.colors.text));
    }

    function test_atTheLabelsInset() {
        const title = find(plain, "sectionTitle");
        compare(title.mapToItem(plain, 0, 0).x, Tokens.spacingMd);
        compare(title.width, plain.width - Tokens.spacingMd);
    }

    function test_noDescriptionByDefault() {
        verify(!find(plain, "sectionDetail").visible);
        compare(plain.implicitHeight, Math.ceil(find(plain, "sectionTitle").implicitHeight) + Tokens.spacingSm);
    }

    function test_theDescription() {
        const detail = find(described, "sectionDetail");
        verify(detail.visible);
        compare(detail.font.pixelSize, Tokens.typographyCalloutSize, "Callout, 12");
        compare(detail.font.weight, Tokens.typographySmallWeight);
        verify(Qt.colorEqual(detail.color, Appearance.windowSecondary), "the secondary colour of its surface");
        compare(detail.wrapMode, Text.Wrap, "a long description wraps, in French too");
        compare(detail.lineHeight, Tokens.typographyCalloutLineHeight, "on the line-height scale");
        verify(detail.lineCount > 1, "it wraps in a narrow column");
        verify(described.implicitHeight > plain.implicitHeight);
    }

    function test_aHeadingForAssistiveTechnologies() {
        compare(described.Accessible.role, Accessible.Heading);
        compare(described.Accessible.name, "Displays connected");
        compare(described.Accessible.description, described.detail);
    }

    // Its baseline is the title's first (a host sets a section's first baseline, or anchors.baseline).
    function test_theBaselineIsTheTitles() {
        const title = find(plain, "sectionTitle");
        compare(plain.baselineOffset, title.mapToItem(plain, 0, 0).y + title.baselineOffset);
        verify(plain.baselineOffset > 0);
    }

    // A title too long for its width wraps (French, Text Size: R-8.5), and the header grows with it.
    function test_aLongTitleWraps() {
        const long = createTemporaryObject(longComponent, tc);
        const title = find(long, "sectionTitle");
        compare(title.wrapMode, Text.Wrap);
        verify(title.lineCount > 1, "wrapped, not cut");
        compare(long.implicitHeight, Math.ceil(title.implicitHeight) + Tokens.spacingSm);
    }

    Component {
        id: longComponent
        SectionHeader {
            width: 120
            text: "Réglages du Dock pour l’écran choisi"
        }
    }

    // The headers of a list's groups keep one line of their list's grid, so they are not this component; they have its form (VQ-091).
    function test_theListsGroupHeadersHaveItsForm_data() {
        return [
            {tag: "search", file: "shell/search/SearchPanel.qml", mark: "text: row.header\n"},
            {tag: "emoji", file: "shell/overlay/EmojiPanel.qml", mark: "text: row.header ? row.modelData.title : \"\"\n"},
            {tag: "files list", file: "apps/files/qml/FileList.qml", mark: "text: groupHeader.section\n"},
            {tag: "files icons", file: "apps/files/qml/IconView.qml", mark: "text: section.title\n"},
            {tag: "duplicates", file: "apps/files/qml/DuplicatesWindow.qml", mark: "text: root.duplicates.groupText(header.section)\n"},
        ];
    }
    function test_theListsGroupHeadersHaveItsForm(row) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + row.file), false);
        xhr.send();
        const at = xhr.responseText.indexOf(row.mark);
        verify(at > 0);
        const block = xhr.responseText.slice(at, xhr.responseText.indexOf("}", at));
        for (const part of ["color: Appearance.colors.text\n", "font.pixelSize: Tokens.typographyHeadlineSize\n",
                "font.variableAxes: Appearance.axes(Tokens.typographyHeadlineSize)\n", "font.weight: Tokens.typographyTitleWeight\n"])
            verify(block.indexOf(part) > 0, row.file + ": " + part);
    }

    function test_followsTextSize() {
        const title = find(plain, "sectionTitle");
        Appearance.textScale = 1.3;
        compare(title.font.pixelSize, Math.round(13 * 1.3));
        Appearance.textScale = 1;
        compare(title.font.pixelSize, Tokens.typographyHeadlineSize);
    }
}
