import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml" as SettingsQml

// Settings' finish (ADR-0039 step 15, audit §4.2): the (i) and (…) buttons take ToolButton's hover and pressed states; one
// empty-list style (centred, secondary, inside the group); ErrorNote in the window's secondary colour; the colour well's hex
// field is the shared TextField and its popover the menus' glass; the glass preview draws the glass controls' class tint and
// turns opaque under Reduce Transparency. The toolbar's rule is tst_settingsmain (it needs the window).
TestCase {
    id: tc

    name: "SettingsFinish"
    width: 400
    height: 300
    visible: true
    when: windowShown

    Column {
        spacing: 10

        SettingsQml.InfoButton {
            id: info
            accessibleName: "Details"
        }

        SettingsQml.MoreButton {
            id: more
            accessibleName: "More"
            items: [{id: "a", text: "A"}]
        }

        SettingsQml.EmptyListRow {
            id: empty
            width: 300
            text: "No printers"
        }

        SettingsQml.ColorWell {
            id: well
            accessibleName: "Colour"
            color: "#e5484d"
        }

        SettingsQml.GlassPreview {
            id: preview
        }
    }

    property bool wasReduced: false

    function initTestCase() {
        tc.wasReduced = Appearance.reduceTransparency;
    }

    function cleanup() {
        Appearance.reduceTransparency = tc.wasReduced;
        mouseMove(tc, tc.width - 2, tc.height - 2);
    }

    function find(root, test) {
        const stack = [root];
        while (stack.length > 0) {
            const it = stack.shift();
            if (test(it))
                return it;
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return null;
    }

    // The row buttons are the shared icon button (ToolButton, round; UI audit of 2026-12-12, K3), so they have its states: no
    // fill at rest, the hover fill under the pointer, the pressed fill while pressed.
    function test_theRowButtonsHaveToolButtonsStates_data() {
        return [{tag: "(i)", button: info}, {tag: "(…)", button: more}];
    }

    function test_theRowButtonsHaveToolButtonsStates(data) {
        verify(data.button.glyphColor !== undefined && data.button.capsule, "a round ToolButton");
        const fill = data.button.background;
        compare(fill.radius, data.button.height / 2, "round");
        compare(fill.color.a, 0, "at rest: no fill");
        mouseMove(data.button, data.button.width / 2, data.button.height / 2);
        tryVerify(() => Qt.colorEqual(fill.color, Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity)), 1000, "hovered: the hover fill");
        mousePress(data.button, data.button.width / 2, data.button.height / 2);
        tryVerify(() => Qt.colorEqual(fill.color, Appearance.withAlpha(Appearance.colors.hover, Tokens.controlPressedOpacity)), 1000, "pressed: the pressed fill");
        mouseRelease(data.button, data.button.width / 2, data.button.height / 2);
        keyClick(Qt.Key_Escape);
        mouseMove(tc, 1, 1);
    }

    // The row buttons are hit targets of density.minHit at least (R-5.4.3; UI audit of 2026-12-09, 5.10: 17 to 22), their glyphs
    // one size, centred: the compact icon button's 24 box and 16 symbol (UI audit of 2026-12-12, K14).
    function test_theRowButtonsAreMinimumHitTargets_data() {
        return [{tag: "(i)", button: info}, {tag: "(…)", button: more}];
    }

    function test_theRowButtonsAreMinimumHitTargets(data) {
        verify(data.button.width >= Tokens.densityMinHit && data.button.height >= Tokens.densityMinHit, data.button.width + " x " + data.button.height);
        const glyph = find(data.button, it => it.name !== undefined && it.size !== undefined);
        compare(glyph.size, Tokens.settingsInfoSize);
        compare(Tokens.settingsInfoSize, Tokens.controlToolIconCompactSize, "the compact icon button's symbol");
        compare(data.button.width, Tokens.controlToolButtonCompactSize, "in its box");
        const centre = glyph.mapToItem(data.button, glyph.width / 2, 0).x;
        compare(centre, data.button.width / 2);
    }

    function test_anEmptyListSaysSoCentredAndSecondary() {
        const label = find(empty, it => /^(QQuickText|ElidedText)(?![A-Za-z])/.test(String(it)) && it.text === "No printers");
        verify(label !== null);
        compare(empty.height, Tokens.settingsEmptyListHeight);
        verify(Math.abs(label.mapToItem(empty, label.width / 2, 0).x - empty.width / 2) < 1, "centred");
        verify(Qt.colorEqual(label.color, Appearance.windowSecondary), "in the window's secondary colour");
        compare(empty.Accessible.role, Accessible.StaticText);
    }

    function test_theColourWellsFieldAndPopover() {
        const field = well.hexInput;
        verify(field.fieldRadius !== undefined && field.placeholderText !== undefined, "the hex field is the shared TextField");
        compare(field.accessibleName, "Colour (#rrggbb)");
        // The popover sits on a window-sized layer over the page (the window's content item).
        verify(find(well.Window.contentItem, it => it.mistClass === "panel" && it.elevation === "menu") !== null, "the popover is Mist of the panel class with a popover's shadow (Material)");
    }

    // The material row's picture shows the Mist of the panel class (ADR-0068 lot 4; it showed the glass controls' class before).
    function test_theGlassPreviewDrawsTheControlsClass() {
        const none = Qt.rect(0, 0, 0, 0);
        Appearance.reduceTransparency = false;
        compare(preview.tint, Appearance.mistAlpha("panel", preview.transparency, "", none), "the panel class's Mist");
        verify(find(preview, it => it.mistClass === "panel" && it.fillColor !== undefined) !== null, "drawn by a Material of the panel class");
        Appearance.reduceTransparency = true;
        compare(preview.tint, Tokens.mistLevelOpaque, "Reduce Transparency: the Opaque Mist");
        verify(preview.tint >= Appearance.mistAlpha("panel", preview.transparency, "", none) - 1e-9, "never clearer");
        // Its caption stands in the middle of its band: it sat on the picture's bottom edge (VQ-106).
        const caption = find(preview, it => it.text === "Welcome to Grassfield");
        fuzzyCompare(caption.y + caption.height / 2, caption.parent.height / 2, 1);
    }

    // Software Update's files on the same rules (ADR-0039 step 26): its sheet's lists are groups (radius.group), its page and its
    // status (owner decision Q-40) are built from the shared pieces (Button, Toggle, StateMessage, the shared Spinner,
    // ProgressRing and ProgressBar), no colour or radius of their own, no info button (UI audit 2026-12-09, section 10.5).
    function test_softwareUpdateOnTheSettingsRules() {
        const read = path => {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl("../../apps/settings/qml/" + path), false);
            xhr.send();
            return xhr.responseText;
        };
        const sheet = read("SoftwareUpdateSheet.qml");
        compare(sheet.indexOf("radiusMenu"), -1, "no menu radius on a group");
        compare(sheet.split("radius: Tokens.radiusGroup").length - 1, 2, "both lists are groups");
        const page = read("SoftwareUpdatePage.qml");
        compare(page.indexOf("colors.textSecondary"), -1);
        compare(page.indexOf("radius:"), -1, "no radius of its own");
        compare(page.indexOf("InfoButton"), -1, "no (i) button");
        const status = read("UpdateStatus.qml") + read("UpdateNote.qml");
        compare(status.indexOf("colors.textSecondary"), -1);
        compare(status.indexOf("radius:"), -1, "no radius of their own");
        verify(status.indexOf("Spinner {") > 0 && status.indexOf("ProgressBar {") > 0 && status.indexOf("ProgressRing {") > 0, "the shared indicators");
        verify(status.indexOf("StateMessage {") > 0, "the shared state form");
    }

    function test_errorNoteIsInTheWindowsSecondary() {
        const component = Qt.createComponent(Qt.resolvedUrl("../../apps/settings/qml/ErrorNote.qml"));
        compare(component.status, Component.Ready, component.errorString());
        const note = createTemporaryObject(component, tc, {system: {errors: {"x": "-"}}, tag: "x", what: "The brightness could not be changed"});
        verify(note !== null);
        verify(note.visible, "a failed action shows its line");
        verify(Qt.colorEqual(note.color, Appearance.windowSecondary));
        // What failed, why, and what to do, with one full stop (audit 2, A7-08).
        compare(note.text, "The brightness could not be changed. Try again in a moment.");
        note.system = {errors: {"x": "timed out"}};
        compare(note.text, "The brightness could not be changed: timed out. Try again in a moment.");
        note.system = {errors: {"x": "the system said no."}};
        note.advice = "";
        compare(note.text, "The brightness could not be changed: the system said no.");
    }

    // Text size reaches every app's text (ADR-0039 Q7, step 18): Settings' explanations, legends and charts follow it with their
    // line pitches, and the pane header (its heading and the line under it, the one header form of the UI audit of 2026-12-09,
    // 5.10) never overlaps at 130 %.
    Component {
        id: paneComponent
        SettingsQml.SettingsPage {
            width: 400
            height: 300
            title: "General"
            headingDetail: "Manage your overall setup and preferences, such as software updates and the device's language."
        }
    }

    function test_settingsTextFollowsTextSize() {
        const was = Appearance.textScale;
        Appearance.textScale = 1;
        const base = [Tokens.settingsCaptionDetailSize, Tokens.settingsStorageLegendSize, Tokens.settingsChartLabelSize,
                      Tokens.typographyCalloutLineHeight, Tokens.typographyCalloutSize];
        Appearance.textScale = 1.3;
        const big = [Tokens.settingsCaptionDetailSize, Tokens.settingsStorageLegendSize, Tokens.settingsChartLabelSize,
                     Tokens.typographyCalloutLineHeight, Tokens.typographyCalloutSize];
        for (let i = 0; i < base.length; i++)
            compare(big[i], Math.round(base[i] * 1.3), "token " + i);
        const pane = createTemporaryObject(paneComponent, tc);
        wait(0);
        const texts = [];
        const stack = [pane.contentItem];
        while (stack.length > 0) {
            const it = stack.shift();
            if (it.objectName === "paneHeading" || it.objectName === "paneHeadingDetail")
                texts.push(it);
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        const heading = texts.find(t => t.objectName === "paneHeading");
        const body = texts.find(t => t.objectName === "paneHeadingDetail");
        verify(heading && body);
        verify(body.lineCount > 1, "the line under the heading wraps instead of ending in an ellipsis");
        const headingBottom = heading.mapToItem(pane.contentItem, 0, heading.height).y;
        verify(body.mapToItem(pane.contentItem, 0, 0).y >= headingBottom, "at 130 % the line starts under the heading");
        Appearance.textScale = was;
    }
}
