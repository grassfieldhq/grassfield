import QtQuick
import QtTest
import Grassfield.Ui
import "../../shell/overlay/controlcenter" as CC

// GF-097, R-8.5: the fixed labels of a 2x1 Quick Settings tile never end in an ellipsis, in English or in French (about 30 %
// longer). A long title wraps to two lines at its own size; a fixed state wraps too. At a larger Text Size a single word wider than
// the tile is drawn as large as the tile lets it, never under its size at 1 (2026-12-25: "Appare…"). The words are the
// lexicon's (R-4.8.5 and Q-42: Calm / Calme, Plateaus / Plateaux).
TestCase {
    name: "CcLabels"
    when: windowShown
    width: 400
    height: 200
    // Shown: the chevron's visibility is read below.
    visible: true

    // The 2x1 tile is 139 wide (Tokens.quicksettingsCell * 2 + gap).
    Component {
        id: rowComponent
        CC.RadioRow {
            width: 139
            inset: 13
        }
    }

    function findTexts(item, out) {
        for (let i = 0; i < item.children.length; i++) {
            const c = item.children[i];
            if (c.hasOwnProperty("truncated") && c.hasOwnProperty("text"))
                out.push(c);
            findTexts(c, out);
        }
        return out;
    }

    function check_row(title, subtitle, expandable) {
        const row = createTemporaryObject(rowComponent, this, {title: title, subtitle: subtitle, iconName: "moon", expandable: expandable === true});
        verify(row);
        wait(50);
        const texts = findTexts(row, []);
        verify(texts.length >= 2);
        for (const t of texts) {
            if (t.text !== "")
                verify(!t.truncated, "\"" + t.text + "\" is truncated");
        }
    }

    function test_appearanceFitsInEnglish() {
        check_row("Appearance", "Auto");
    }

    function test_quietFits() {
        check_row("Calm", "Off");
    }

    function test_airplaneState() {
        check_row("Airplane Mode", "On");
    }

    function chevronOf(item) {
        for (let i = 0; i < item.children.length; i++) {
            const c = item.children[i];
            if (c.objectName === "detailChevron")
                return c;
            const found = chevronOf(c);
            if (found)
                return found;
        }
        return null;
    }

    // A tile with a detail shows its chevron right after its state, never beside the name: the name has the whole width
    // (Bluetooth and Appearance ended in an ellipsis beside a chevron's room), and a state that fills its line keeps it.
    function test_aDetailsChevronLeavesTheNameItsWidth() {
        const row = createTemporaryObject(rowComponent, this, {title: "Bluetooth", subtitle: "Off", iconName: "bluetooth", expandable: true});
        wait(50);
        const chevron = chevronOf(row);
        verify(chevron !== null && chevron.visible, "the chevron follows a short state");
        row.expandable = false;
        verify(!chevron.visible, "only a toggle with a detail has one");
        check_row("Bluetooth", "Off", true);
        check_row("Appearance", "Auto", true);
        check_row("Wi-Fi", "Not connected", true);
        check_row("Apparence", "Automatique", true);
        check_row("Wi-Fi", "Non connecté", true);
        check_row("Stay Awake", "Until turned off", true);
        check_row("Rester éveillé", "Jusqu’à 14:30", true);
    }

    function cleanup() {
        Appearance.textScale = 1;
    }

    function test_aLargerTextCutsNoWord_data() {
        return [
            {tag: "Appearance", title: "Appearance", state: "Automatic"},
            {tag: "Apparence", title: "Apparence", state: "Automatique"},
            {tag: "Éclairage nocturne", title: "Éclairage nocturne", state: "Désactivé"},
            {tag: "Mode avion", title: "Mode avion", state: "Désactivé"},
            {tag: "Bluetooth", title: "Bluetooth", state: "Non connecté"},
            {tag: "Plateaux", title: "Plateaux", state: "Désactivé"}
        ];
    }

    function test_aLargerTextCutsNoWord(row) {
        Appearance.textScale = 1.3;
        check_row(row.title, row.state, true);
        const shown = createTemporaryObject(rowComponent, this, {title: row.title, subtitle: row.state, iconName: "moon"});
        const title = findChild(shown, "toggleTitle");
        verify(title.font.pixelSize >= 13, "never smaller than at Text Size 1: " + title.font.pixelSize);
        const room = Tokens.quicksettingsCell - 2 * Tokens.spacingXs;
        tryVerify(() => title.parent.height > 0, 1000, "laid out");
        verify(title.parent.height <= room, "the lines stay off the tile's edges: " + title.parent.height + " in " + room);
        shown.width = 400;
        compare(title.font.pixelSize, Tokens.typographyHeadlineSize, "the role's own size where the word fits");
    }

    function test_frenchTitles() {
        check_row("Silence", "Désactivé");
        check_row("Plateaux", "Activé");
        check_row("Mode avion", "Activé");
        check_row("Apparence", "Automatique");
    }
}
