import QtQuick
import QtTest
import Grassfield.Ui

// Hover and selection roles (ADR-0039 step 12, G6; docs/audits/design-polish-2026-10-29.md § 3.10): one token per role where
// eight fills stood in for three: a light hover on a control, a neutral selection of an item on the Mist and the accent in
// menus. The surfaces that carried multipliers of the panel fill or a rim token (the stack popup, the Overview's minimized
// windows, the tiling suggestions) need Quickshell: their sources are read here, the token is measured. The Switcher left the
// neutral selection for the horizon ring (UI audit of 2026-12-09, 5.8; owner decision Q-35).
TestCase {
    name: "SelectionRoles"
    width: 400
    height: 100
    visible: true
    when: windowShown

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText.replace(/\/\/.*$/gm, "");
    }

    readonly property string selection: "Appearance.withAlpha(Appearance.colors.hover, Tokens.materialSelectionOpacity)"

    function channel(v) {
        return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
    }

    function lum(c) {
        return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
    }

    // `ink` at `alpha` over the opaque `base`.
    function over(ink, alpha, base) {
        const a = Qt.color(ink), b = Qt.color(base);
        return Qt.rgba(a.r * alpha + b.r * (1 - alpha), a.g * alpha + b.g * (1 - alpha), a.b * alpha + b.b * (1 - alpha), 1);
    }

    function ratio(a, b) {
        const la = lum(a), lb = lum(b);
        return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
    }

    function test_theSelectionToken() {
        compare(Tokens.materialSelectionOpacity, 0.25, "the neutral selection on the Mist");
        verify(Tokens.materialSelectionOpacity > Tokens.materialHoverOpacity, "a selection reads stronger than a hover");
        // On the opaque material tint of each appearance the role reads at least as much.
        for (const palette of [Tokens.colorLight, Tokens.colorDark]) {
            const r = ratio(over(palette.hover, Tokens.materialSelectionOpacity, palette.materialTint), Qt.color(palette.materialTint));
            verify(r >= 1.7, palette.materialTint + ": " + r.toFixed(2));
        }
    }

    Component {
        id: accentFills
        Row {
            property alias button: button
            property alias box: box
            property alias row: row
            property alias menuRow: menuRow
            Button { id: button; text: "OK"; push: true; primary: true }
            CheckBox { id: box; checked: true }
            SidebarRow { id: row; width: 120; selected: true }
            MenuItem { id: menuRow; text: "Sleep"; highlighted: true }
        }
    }

    // Every colour a shown item and its children fill with.
    function fills(item, out) {
        if ("border" in item && "gradient" in item && item.visible && item.color.a > 0.99)
            out.push(String(item.color));
        for (const c of item.children)
            fills(c, out);
        return out;
    }

    // The two fills of the accent (docs/design-system.md section 12.7; owner's answer to Q4 of ADR-0039; GF-RQ-002): what is chosen, on or
    // the default is the selection's, a menu's row under the pointer is the accent's. In dark they are two greens; the page said one.
    function test_theTwoFillsOfTheAccent() {
        const p = Tokens.colorDark;
        verify(!Qt.colorEqual(Tokens.colorSelectionDark.multicolor, p.accent), "two greens in dark");
        verify(ratio(Qt.color(Tokens.colorSelectionDark.multicolor), Qt.color("white")) >= 4.5, "white reads on the selection's");
        verify(ratio(Qt.color(p.accent), Qt.color("white")) < 4.5, "and not on the accent's");
        const c = createTemporaryObject(accentFills, this);
        const chosen = String(Qt.color(Appearance.colors.selection)), pointed = String(Qt.color(Appearance.colors.accent));
        verify(chosen !== pointed, "drawn in the dark appearance");
        for (const it of [c.button, c.box, c.row])
            verify(fills(it, []).indexOf(chosen) >= 0 && fills(it, []).indexOf(pointed) < 0, String(it) + " " + fills(it, []));
        verify(fills(c.menuRow, []).indexOf(pointed) >= 0, "a menu's row");
        const page = source("docs/design-system.md");
        verify(page.indexOf("Primary: `selection` fill, `selectionText`") >= 0, "the page says so");
        verify(page.indexOf("selection in `accent`") < 0, "nowhere the other fill");
    }

    function test_theSurfacesTakeTheRole_data() {
        return [
            {tag: "the switcher's tile wears the horizon ring instead", path: "shell/switcher/SwitcherWindow.qml", count: 0},
            {tag: "the stack grid's cell", path: "shell/overlay/StackPopup.qml", count: 1},
            {tag: "an Overview minimized window", path: "shell/overview/OverviewWindow.qml", count: 1},
            {tag: "the tiling suggestions' window wears the selection ring instead (A11-52)", path: "shell/overlay/TilingSuggestions.qml", count: 0}
        ];
    }

    function test_theSurfacesTakeTheRole(data) {
        const text = source(data.path);
        compare(text.split(tc_selection()).length - 1, data.count, data.tag + " takes the neutral selection");
        verify(!/Tokens\.materialFillOpacity \*/.test(text), data.path + " multiplies the panel fill no more");
        verify(text.indexOf("Tokens.materialHighlightOpacity") < 0, data.path + " borrows the rim token no more");
        verify(text.indexOf("withAlpha(Appearance.colors.text, Tokens.materialHoverOpacity)") < 0, data.path + ": no text-coloured highlight");
    }

    function tc_selection() {
        return selection;
    }

    // The Switcher's own form (UI audit of 2026-12-09, 5.8; owner decision Q-35): the floating corner, the horizon ring round the
    // chosen app (the Overview's selection ring, in the horizon line's colour with the text colour as its fallback) and the
    // name in the headline role, 13/600; no neutral plate, no ring kept for Increase Contrast alone.
    function test_theSwitcherWearsTheHorizonRing() {
        compare(Tokens.switcherPanelRadius, Tokens.radiusPanel, "the floating role");
        compare(Tokens.switcherRingWidth, Tokens.overviewSelectionWidth, "the Overview's ring");
        compare(Tokens.switcherRingGap, Tokens.overviewRingGap);
        compare(Tokens.switcherNameSize, Tokens.typographyHeadlineSize, "the headline role");
        // Two neighbouring rings never touch: the card and its ring fit in a tile with room to spare.
        const ring = Tokens.switcherSelectionSize + 2 * (Tokens.switcherRingWidth + Tokens.switcherRingGap);
        verify(ring < Tokens.switcherPitch, ring + " in " + Tokens.switcherPitch);
        verify(Tokens.switcherIconSize < Tokens.switcherSelectionSize, "the card holds the icon");
        const text = source("shell/switcher/SwitcherWindow.qml");
        verify(/SelectionRing \{\s*objectName: "switcherRing"[\s\S]{0,200}shapeRadius: Tokens\.switcherSelectionRadius[\s\S]{0,120}ringColor: win\.ringColor/.test(text), "the one selection ring, round the card");
        verify(!/border\.width: Tokens\.switcherRingWidth/.test(text), "not redrawn by hand");
        verify(text.indexOf("Accent.focusRing(Appearance.colors.accentLine, Appearance.colors.materialTint, Appearance.colors.text, Tokens.controlFocusRingMinContrast)") >= 0, "the horizon line's colour, the text colour where it falls short");
        verify(/font\.pixelSize: Tokens\.switcherNameSize[\s\S]{0,120}font\.weight: Tokens\.typographyTitleWeight/.test(text), "13/600");
        verify(!/\bFocusRing \{/.test(text), "no second ring for Increase Contrast alone");
        verify(text.indexOf("Tokens.materialSelectionOpacity") < 0, "no neutral plate");
        verify(!/macOS/.test(text), "no macOS justification");
    }

    // Search's selected row wears the one selection ring (UI audit 5.7: the neutral fill alone was about 1.14:1), inside the row.
    function test_theSearchSelectionWearsTheRing() {
        compare(Tokens.searchSelectionRingWidth, Tokens.overviewSelectionWidth, "the Overview's ring");
        const text = source("shell/search/SearchPanel.qml");
        verify(/objectName: "searchSelection"[\s\S]{0,600}SelectionRing \{\s*visible: root\.controller\.detail === null\s*inside: true\s*shapeRadius: Tokens\.searchRowRadius\s*\}/.test(text),
               "the one selection ring, inside the row, in the horizon line's colour or the text colour where it falls short on the Mist; it goes only while the detail view has the keys (P11)");
        verify(!/border\.width: Tokens\.searchSelectionRingWidth/.test(text), "not redrawn by hand");
        // Inside the row: two neighbouring rows' rings never overlap (the ring is the row's own border).
        verify(Tokens.searchSelectionRingWidth * 2 < Tokens.searchRowHeight);
    }

    // The grids a keyboard moves through wear the one selection ring for the keyboard's item, and the pointer's item a plate of
    // the hover ink, so the two read apart by their form (UI audit of 2026-12-12, K11: Apps had the hover plate with a focus
    // ring, Emoji & Characters a full accent square, the Plateaus their hover drawn as a focus ring).
    function test_theGridsWearTheSelectionRing_data() {
        return [
            {tag: "Apps", path: "shell/apps/AppsCell.qml", hover: "appsHoverPlate"},
            {tag: "Emoji & Characters", path: "shell/overlay/EmojiPanel.qml", hover: "emojiHover"},
            {tag: "Plateaus", path: "shell/plateaus/Tier.qml", hover: "tierHover"}
        ];
    }

    function test_theGridsWearTheSelectionRing(data) {
        const text = source(data.path);
        compare((text.match(/\bSelectionRing \{/g) ?? []).length, 1, data.path + ": the one selection ring");
        verify(!/\bFocusRing \{/.test(text), data.path + ": the selection is no focus ring");
        verify(text.indexOf("color: Appearance.colors.selection\n") < 0, data.path + ": no accent square");
        verify(!/border\.color: Appearance\.focusRingColor/.test(text), data.path + ": the hover is no ring in the focus colour");
        const at = text.indexOf("objectName: \"" + data.hover + "\"");
        verify(at >= 0, data.path + ": a hover plate");
        const plate = text.slice(at, at + 1400);
        verify(plate.indexOf("color: Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity)") >= 0, data.path + ": the hover ink");
        const opacity = plate.match(/\bopacity: ([^\n]*)/);
        verify(opacity !== null && !/selected/.test(opacity[1]), data.path + ": the hover does not hide behind the selection");
    }

    function test_theStacksBackRowIsAControl() {
        const text = source("shell/overlay/StackPopup.qml");
        const start = text.indexOf("id: backRow");
        const end = text.indexOf("Icon {", start);
        verify(start >= 0 && end > start);
        const row = text.slice(start, end);
        verify(row.indexOf("color: Appearance.buttonFill") >= 0, "the control fill");
        verify(row.indexOf("color: Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity)") >= 0, "the control hover");
        // Under the pointer: at once, a fade out when it goes (owner decision Q-46; UI audit of 2026-12-12, K2).
        verify(row.indexOf("opacity: (backMouse.containsMouse) ? 1 : 0") >= 0, "under the pointer");
    }
}
