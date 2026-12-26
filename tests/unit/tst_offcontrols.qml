import QtQuick
import QtTest
import Grassfield.Ui

// What a person sees and reaches of a control that is off (audit 2 of 2026-12-24): its edge reads at 3:1 on the surface around it in
// both appearances (A2, control.offEdgeOpacity), judged on what is drawn; the pointer over it and a press show at once
// (docs/design-system.md section 8, Hover); a switch answers in a target of 24 px in height (R-5.4.3); a disabled menu row is dimmed whole.
TestCase {
    id: tc

    name: "OffControls"
    width: 400
    height: 300
    visible: true
    when: windowShown

    Rectangle {
        id: ground
        anchors.fill: parent
        color: Appearance.colors.windowBackground
    }

    Toggle {
        id: toggle
        x: 20
        y: 20
        pixelRatio: 1
        onToggled: value => toggle.checked = value
    }
    Switch {
        id: plainSwitch
        x: 20
        y: 60
        pixelRatio: 1
    }
    CheckBox {
        id: box
        x: 20
        y: 100
        pixelRatio: 1
        text: "Box"
    }
    RadioButton {
        id: radio
        x: 20
        y: 140
        pixelRatio: 1
        text: "Radio"
    }
    Slider {
        id: slider
        x: 20
        y: 180
        width: 200
        value: 0.5
        pixelRatio: 1
    }
    ComboBox {
        id: rowPopUp
        x: 240
        y: 20
        inline: true
        pixelRatio: 1
        model: [{id: "a", text: "Automatic"}, {id: "b", text: "Always"}]
        value: "a"
    }
    MenuItem {
        id: row
        x: 20
        y: 220
        width: 300
        text: "Paste"
        shortcut: "Super+V"
        detail: "3"
    }

    property bool wasDark: true

    function initTestCase() {
        tc.wasDark = Appearance.dark;
    }

    function cleanup() {
        Appearance.dark = tc.wasDark;
        toggle.checked = false;
        toggle.enabled = true;
        row.enabled = true;
        mouseMove(tc, 380, 290);
    }

    function luminance(colour) {
        const c = Qt.lighter(colour, 1); // a palette's colour is a string
        const lin = v => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
    }

    function contrast(a, b) {
        const la = luminance(a);
        const lb = luminance(b);
        return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
    }

    function test_theEdgeOfWhatIsOffReads_data() {
        const rows = [];
        for (const dark of [false, true]) {
            const ap = dark ? ", dark" : ", light";
            rows.push({tag: "toggle" + ap, dark: dark, x: toggle.x + toggle.width / 2, y: toggle.y});
            rows.push({tag: "switch" + ap, dark: dark, x: plainSwitch.x + plainSwitch.width / 2, y: plainSwitch.y});
            rows.push({tag: "check box" + ap, dark: dark, x: box.x + Tokens.controlCheckBoxSize / 2, y: box.y + (box.height - Tokens.controlCheckBoxSize) / 2});
            rows.push({tag: "radio button" + ap, dark: dark, x: radio.x + Tokens.controlCheckBoxSize / 2, y: radio.y + (radio.height - Tokens.controlCheckBoxSize) / 2});
        }
        return rows;
    }

    function test_theEdgeOfWhatIsOffReads(data) {
        Appearance.dark = data.dark;
        wait(Tokens.motionSlow);
        const image = grabImage(tc);
        // The edge's own pixels, at the middle of the shape's top.
        const ratio = contrast(image.pixel(Math.floor(data.x), Math.round(data.y)), Appearance.colors.windowBackground);
        verify(ratio >= 3, data.tag + ": " + ratio.toFixed(2) + ":1");
    }

    function test_theOffKnobReadsInLight() {
        Appearance.dark = false;
        wait(Tokens.motionSlow);
        const image = grabImage(tc);
        const x = Math.round(toggle.x + (toggle.height - Tokens.controlToggleKnobHeight) / 2 + Tokens.controlToggleKnobWidth / 2);
        const y = Math.round(toggle.y + (toggle.height - Tokens.controlToggleKnobHeight) / 2);
        const ratio = contrast(image.pixel(x, y), Appearance.colors.knob);
        verify(ratio >= 3, "the knob's edge against the knob: " + ratio.toFixed(2) + ":1");
    }

    function ink(control) {
        return findChild(control, "hoverInk");
    }

    function test_thePointerShows_data() {
        return [{tag: "toggle", control: toggle}, {tag: "switch", control: plainSwitch}, {tag: "slider", control: slider}];
    }

    function test_thePointerShows(data) {
        const own = data.control === slider ? inkOfTheKnob() : ink(data.control);
        verify(own !== null);
        tryCompare(own, "opacity", 0);
        mouseMove(data.control, data.control.width / 2, data.control.height / 2);
        compare(own.opacity, 1, "in the frame the pointer arrives");
        fuzzyCompare(own.color.a, Tokens.materialHoverOpacity, 0.01);
        if (data.control !== slider) {
            mousePress(data.control);
            fuzzyCompare(own.color.a, Tokens.controlPressedOpacity, 0.01, "a press shows too");
            mouseRelease(data.control);
        }
        mouseMove(tc, 380, 290);
        tryCompare(own, "opacity", 0, 1000, "and it fades out");
    }

    // The slider has one over its knob, and one over the track that only a knobless level shows.
    function inkOfTheKnob() {
        for (const child of slider.children) {
            if (child.width === Tokens.controlSliderKnobWidth && child.height === Tokens.controlSliderKnob)
                return findChild(child, "hoverInk");
        }
        return null;
    }

    function test_aDisabledSwitchShowsNoPointer() {
        toggle.enabled = false;
        mouseMove(toggle, toggle.width / 2, toggle.height / 2);
        compare(ink(toggle).opacity, 0);
    }

    // The room above and under the track, up to density.minHit, answers as the track does; past it nothing does.
    function test_aSwitchAnswersAboveAndUnderItsTrack() {
        const room = (Tokens.densityMinHit - toggle.height) / 2;
        verify(room > 0);
        mouseClick(tc, toggle.x + toggle.width / 2, toggle.y - room + 1);
        compare(toggle.checked, true, "above");
        mouseClick(tc, toggle.x + toggle.width / 2, toggle.y + toggle.height + room - 1);
        compare(toggle.checked, false, "under");
        mouseClick(tc, toggle.x + toggle.width / 2, toggle.y + toggle.height + room + 2);
        compare(toggle.checked, false, "not past it");
    }

    // The same for the self-toggling switch, and a pop-up of a row (20 px tall).
    function test_everySmallControlHasItsRoom() {
        plainSwitch.checked = false;
        const above = item => tc.mapFromItem(item, item.width / 2, -(Tokens.densityMinHit - item.height) / 2 + 1);
        let p = above(plainSwitch);
        verify(p.y < plainSwitch.y);
        mouseClick(tc, p.x, p.y);
        compare(plainSwitch.checked, true, "switch");
        plainSwitch.checked = false;
        p = above(rowPopUp);
        verify(p.y < rowPopUp.y);
        mouseClick(tc, p.x, p.y);
        tryCompare(rowPopUp, "open", true, 1000, "pop-up");
        rowPopUp.popup.close();
        tryCompare(rowPopUp, "open", false);
    }

    // The shortcut of a command that is not available is as dim as its name.
    function test_aDisabledRowIsDimmedWhole() {
        verify(Qt.colorEqual(row.trailColor, Appearance.colors.textSecondary));
        row.enabled = false;
        verify(Qt.colorEqual(row.trailColor, row.foreground), "the shortcut and the detail");
        fuzzyCompare(row.trailColor.a, Tokens.materialDisabledOpacity, 0.01);
    }
}
