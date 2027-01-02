import QtQuick
import QtTest
import Grassfield.Ui

// One hover rule for every control (owner decision Q-46; UI audit of 2026-12-12, D1 and K2; docs/design-system.md section 8,
// Hover, and 16.1, Interaction): the hover fill shows in the frame the pointer arrives and fades out in motion.fast when it goes.
TestCase {
    id: tc

    name: "HoverRule"
    width: 300
    height: 120
    visible: true
    when: windowShown

    Button {
        id: button
        x: 20
        y: 20
        text: "Hover"
    }

    ToolButton {
        id: tool
        x: 200
        y: 20
        iconName: "plus"
        accessibleName: "Add"
    }

    CheckBox {
        id: check
        x: 20
        y: 70
        text: "Check"
    }

    SegmentedControl {
        id: segments
        x: 120
        y: 70
        model: [{id: "one", text: "One"}, {id: "two", text: "Two"}]
        value: "one"
        accessibleName: "Numbers"
    }

    // What a hover shows that is not ink (a close button): HoverFade.
    Item {
        id: shown
        property bool lit: false
        width: 10
        height: 10
        opacity: shown.lit ? 1 : 0
        HoverFade on opacity {}
    }

    function inks(item, out) {
        for (const c of item.children) {
            if (c.objectName === "hoverInk")
                out.push(c);
            inks(c, out);
        }
        return out;
    }

    // The controls that showed it and dropped it in one frame (VQ-096).
    function test_theOtherControlsToo_data() {
        return [{tag: "a check box", control: check, ink: inks(check, [])[0], x: check.height / 2},
            {tag: "a segment", control: segments, ink: inks(segments, [])[1], x: segments.width * 3 / 4}];
    }

    function test_theOtherControlsToo(data) {
        verify(data.ink, "one shared ink");
        mouseMove(tc, 1, 1);
        tryCompare(data.ink, "opacity", 0, 1000);
        mouseMove(data.control, data.x, data.control.height / 2);
        tryCompare(data.ink, "opacity", 1, 50, "in the frame the pointer arrives");
        mouseMove(tc, 1, 1);
        verify(data.ink.opacity > 0, "it fades out: not gone at once");
        tryCompare(data.ink, "opacity", 0, Tokens.motionFast + 1000, "gone after motion.fast");
    }

    function test_hoverFade() {
        shown.lit = true;
        compare(shown.opacity, 1, "at once");
        shown.lit = false;
        verify(shown.opacity > 0, "and a fade");
        tryCompare(shown, "opacity", 0, Tokens.motionFast + 1000);
    }

    function hoverFill(item) {
        for (let i = 0; i < item.children.length; i++) {
            const c = item.children[i];
            if (c.objectName === "hoverFill")
                return c;
            const deeper = hoverFill(c);
            if (deeper)
                return deeper;
        }
        return null;
    }

    function test_theHoverShowsAtOnceAndFadesOut() {
        const fill = hoverFill(button);
        verify(fill !== null, "the button's hover fill");
        mouseMove(tc, 1, 1);
        tryCompare(fill, "opacity", 0, 1000);
        mouseMove(button, button.width / 2, button.height / 2);
        tryVerify(() => button.hovered, 1000);
        compare(fill.opacity, 1, "in the frame the pointer arrives");
        mouseMove(tc, 1, 1);
        tryVerify(() => !button.hovered, 1000);
        verify(fill.opacity > 0, "it fades out: not gone at once");
        tryCompare(fill, "opacity", 0, Tokens.motionFast + 1000, "gone after motion.fast");
    }

    function test_aToolButtonsHoverShowsAtOnce() {
        mouseMove(tc, 1, 1);
        mouseMove(tool, tool.width / 2, tool.height / 2);
        tryVerify(() => tool.hovered, 1000);
        const plate = tool.background;
        verify(plate !== null);
        verify(plate.color.a > 0, "the hover fill at once");
        mouseMove(tc, 1, 1);
        tryVerify(() => !tool.hovered, 1000);
        verify(plate.color.a > 0, "it fades out");
        tryVerify(() => plate.color.a === 0, Tokens.motionFast + 1000, "gone after motion.fast");
    }

    function source(path) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        verify(xhr.responseText.length > 0, path);
        return xhr.responseText.replace(/\/\/.*$/gm, "");
    }

    // The hovers that were off the scale take the hover role (UI audit of 2026-12-12, K2: Settings' gesture rows at 0.03,
    // Glance's close at 0.42, Files' scope bar without a hover and its buttons at 0.06), at once and fading out (Q-46). Glance's
    // close and the scope bar's Save and + buttons are now the shared buttons (K3): their hover is the shared button's, so the
    // file draws `hovers` hand-made hovers and names the shared buttons it uses (`shared`).
    function test_theOffScaleHoversTakeTheRole_data() {
        return [
            {tag: "a gesture row", path: "apps/settings/qml/GestureRow.qml", off: "settingsGestureHoverOpacity", hovers: 1, shared: []},
            {tag: "Glance's close", path: "apps/preview/qml/Glance.qml", off: "materialHoverActiveFactor * 2", hovers: 0, shared: ["ToolButton {"]},
            {tag: "Files' scope bar", path: "apps/files/qml/ScopeBar.qml", off: "filesScopeButtonOpacity", hovers: 1, shared: ["Button {", "ToolButton {"]},
            {tag: "the Overview's strip", path: "shell/overview/OverviewWindow.qml", off: "mini.focused || miniMouse.containsMouse", hovers: 1, shared: []}
        ];
    }

    function test_theOffScaleHoversTakeTheRole(data) {
        const text = source(data.path);
        verify(text.indexOf(data.off) < 0, data.path + ": no " + data.off);
        verify(text.split("Appearance.withAlpha(Appearance.colors.hover, Tokens.materialHoverOpacity)").length - 1 >= data.hovers, data.path + ": the hover ink at material.hoverOpacity");
        if (data.hovers > 0)
            verify(/duration: \w+\.targetValue(\.a)? > 0 \? 0 : Appearance\.duration\(Tokens\.motionFast\)/.test(text), data.path + ": at once, a fade out in motion.fast");
        for (const s of data.shared)
            verify(text.indexOf(s) >= 0, data.path + ": the shared " + s.replace(" {", ""));
    }

    // The shared buttons that took those hovers over carry the role themselves: the hover ink at material.hoverOpacity, at once,
    // a fade out in motion.fast (Q-46).
    function test_theSharedButtonsCarryTheHoverRole_data() {
        return [
            {tag: "ToolButton", path: "ui/Grassfield/Ui/ToolButton.qml"},
            {tag: "Button", path: "ui/Grassfield/Ui/Button.qml"}
        ];
    }

    function test_theSharedButtonsCarryTheHoverRole(data) {
        const text = source(data.path);
        verify(/Appearance\.withAlpha\(Appearance\.colors\.hover, ([\w.]+ \? Tokens\.controlPressedOpacity : )?Tokens\.materialHoverOpacity\)/.test(text), data.path + ": the hover ink at material.hoverOpacity");
        verify(/duration: \w+\.targetValue(\.a)? > 0 \? 0 : Appearance\.duration\(Tokens\.motionFast\)/.test(text), data.path + ": at once, a fade out in motion.fast");
    }

    // The Overview's minimized strip: the pointer's thumbnail has the hover ink, the keyboard's the selection ring and the
    // neutral selection; they were one form (K2).
    function test_theStripsHoverIsNotItsSelection() {
        const text = source("shell/overview/OverviewWindow.qml");
        verify(/objectName: "minimizedRing"[\s\S]{0,200}visible: mini\.focused\n/.test(text), "the ring for the keyboard's thumbnail only");
        verify(/objectName: "minimizedHover"[\s\S]{0,300}opacity: miniMouse\.containsMouse && !mini\.focused \? 1 : 0/.test(text), "the hover ink for the pointer's");
    }
}
