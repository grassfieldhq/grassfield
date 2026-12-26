pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui

// The capsule (WindowControls; cahier des charges R-4.1.1 to R-4.1.8, docs/design-system.md, the Capsule component and the
// horizon line) and the unified toolbar (UnifiedToolbar) of grassfield-ui (ADR-0015): one capsule, never three dots; geometry per
// style and side from the window.* tokens; every state (rest, inactive, hover, pressed, disabled, full screen) and the colour
// of the button under the pointer; the xdg-toplevel requests each button makes (a stand-in window records them); Option/Alt =
// true full screen; a long press on zoom never zooms (the layout menu is the compositor plugin's); the side setting, the
// sidebar toolbars and the room they keep; the horizon line of the key window; the double-click setting and the accessibility
// surface (names, roles, press actions that respect disabled buttons).
TestCase {
    id: tc
    name: "WindowControls"
    width: 600
    height: 200
    visible: true
    when: windowShown

    // Stand-in for a QtQuick Window: the same methods and properties WindowActions.js uses, recording each call.
    QtObject {
        id: win
        property int visibility: 2
        property bool active: true
        property var calls: []
        function close() {
            calls.push("close");
        }
        function showMinimized() {
            calls.push("minimize");
        }
        function showMaximized() {
            calls.push("maximize");
        }
        function showNormal() {
            calls.push("normal");
        }
        function showFullScreen() {
            calls.push("fullscreen");
        }
        function startSystemMove() {
            calls.push("move");
        }
    }

    Item {
        id: stage
        anchors.fill: parent
    }

    Component {
        id: controlsComponent
        WindowControls {
            window: win
        }
    }

    Component {
        id: rightControlsComponent
        WindowControls {
            window: win
            side: "right"
        }
    }

    Component {
        id: toolbarComponent
        UnifiedToolbar {
            width: 600
            window: win
            title: "A title"
        }
    }

    function init() {
        win.visibility = 2;
        win.active = true;
        win.calls = [];
    }

    function cleanup() {
        Appearance.controlsSide = "left";
        Appearance.increaseContrast = false;
        Appearance.accentSetting = "multicolor";
        Appearance.dark = false;
    }

    function contrast(a: color, b: color): real {
        const lum = c => {
            const f = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
            return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
        };
        const la = lum(Qt.color(a)), lb = lum(Qt.color(b));
        return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
    }

    function make(component: var, props: var): var {
        const o = component.createObject(stage, props);
        verify(o !== null, component.errorString());
        return o;
    }

    function centre(item: var): var {
        const p = item.mapToItem(null, item.width / 2, item.height / 2);
        return {x: p.x, y: p.y};
    }

    // Tokens: the capsule of the design system --------------------------------------------------------------------------

    // A window's first size fits its screen's free area (UI audit 2026-12-09 § 10.2, R-8.5): at 1366 x 768 the Store (724),
    // Settings (690) and Capture (680) open at 638, what placement.lua's fit leaves below the menu bar, above the Dock and its
    // title-bar margin; on a taller screen they keep their tokens; never under their minimum.
    function test_firstSizeFitsTheScreen() {
        const fit = (want, min) => WindowActions.initialExtent(want, min, 768, Tokens.placementReservedHeight);
        compare(Tokens.placementReservedHeight, Tokens.menubarHeight + Tokens.dockIconSize + 2 * Tokens.dockPadding + Tokens.dockBottomMargin + 32);
        compare(fit(Tokens.storeWindowHeight, Tokens.storeWindowMinHeight), 638);
        compare(fit(Tokens.settingsWindowHeight, Tokens.settingsWindowMinHeight), 638);
        compare(fit(Tokens.screenshotWindowHeight, Tokens.screenshotWindowMinHeight), 638);
        compare(WindowActions.initialExtent(Tokens.storeWindowHeight, Tokens.storeWindowMinHeight, 1080, Tokens.placementReservedHeight), Tokens.storeWindowHeight);
        compare(WindowActions.initialExtent(Tokens.storeWindowHeight, Tokens.storeWindowMinHeight, 600, Tokens.placementReservedHeight), Tokens.storeWindowMinHeight);
        compare(WindowActions.initialExtent(Tokens.storeWindowHeight, Tokens.storeWindowMinHeight, 0, Tokens.placementReservedHeight), Tokens.storeWindowHeight, "no screen known");
    }

    function test_capsuleMetrics() {
        compare(Tokens.windowUnifiedHeight, 52);
        compare(Tokens.windowTitlebarHeight, Tokens.overviewWindowTitlebarHeight);
        compare(Tokens.windowCapsuleHeight, 26);
        compare(Tokens.windowCapsuleRadius, Tokens.windowCapsuleHeight / 2, "a capsule: its radius is half its height");
        compare(Tokens.windowCapsuleButtonSize, 22);
        compare(Tokens.windowCapsulePadding, 2);
        compare(Tokens.windowCapsuleButtonSize + 2 * Tokens.windowCapsulePadding, Tokens.windowCapsuleHeight, "the buttons fill its height");
        compare(Tokens.windowCapsuleGlyphSize, 10);
        compare(Tokens.windowCapsuleGlyphStroke, 1.4);
        // One optical size (the UI audit of 2026-12-09, section 8.1): the cross, the bar and the square each a share of the box, the
        // square never wider than the bar, every symbol inside its box with its stroke.
        compare(Tokens.windowCapsuleCloseSpan, 7);
        compare(Tokens.windowCapsuleMinimizeSpan, 8);
        compare(Tokens.windowCapsuleZoomSpan, 7);
        compare(Tokens.windowCapsuleZoomRadius, 1.25);
        verify(Tokens.windowCapsuleZoomSpan <= Tokens.windowCapsuleMinimizeSpan, "the square no wider than the bar (both with their stroke)");
        verify(Tokens.windowCapsuleMinimizeSpan + Tokens.windowCapsuleGlyphStroke <= Tokens.windowCapsuleGlyphSize, "the bar in its box");
        verify(Tokens.windowCapsuleGlyphSize < Tokens.windowCapsuleButtonSize / 2, "the symbol under half the button: room in the disc");
        compare(Tokens.windowCapsuleMenuDelayMs, 450);
        compare(Tokens.windowActiveLineHeight, 2);
    }

    // Geometry per style and side --------------------------------------------------------------------------------------------

    function test_unifiedGeometry() {
        const c = make(controlsComponent, {});
        const g = c.geometry;
        compare(c.implicitHeight, 52);
        compare(g.y0 + g.height / 2, 26, "centred in the 52 px row");
        compare(g.x0, Tokens.windowCapsuleInsetUnified, "as far from the side as from the top");
        compare(g.width, 2 * Tokens.windowCapsulePadding + 3 * Tokens.windowCapsuleButtonSize + 2 * Tokens.windowCapsuleGap);
        const capsule = findChild(c, "capsule");
        compare(capsule.radius, Tokens.windowCapsuleRadius);
        compare(capsule.height, Tokens.windowCapsuleHeight);
        // One capsule holds the three buttons (R-4.1.1, R-4.1.3): each lies inside it, left to right.
        let last = -1;
        for (const b of [c.closeButton, c.minimizeButton, c.zoomButton]) {
            verify(b.x >= capsule.x && b.x + b.width <= capsule.x + capsule.width, "inside the capsule");
            verify(b.y >= capsule.y && b.y + b.height <= capsule.y + capsule.height);
            verify(b.x > last);
            last = b.x;
        }
        compare(c.minimizeButton.x - c.closeButton.x, Tokens.windowCapsuleButtonSize + Tokens.windowCapsuleGap);
        compare(c.contentStart, g.extent + Tokens.windowTitleGap);
        c.destroy();
    }

    function test_titlebarGeometry() {
        const c = make(controlsComponent, {style: "titlebar"});
        const g = c.geometry;
        compare(c.implicitHeight, Tokens.windowTitlebarHeight);
        compare(g.y0, (Tokens.windowTitlebarHeight - Tokens.windowCapsuleHeight) / 2);
        compare(g.x0, Tokens.windowCapsuleInsetTitlebar);
        // Concentric with the window's corner: the capsule's end stays inside the 17 px rounded corner.
        verify(Tokens.windowCapsuleInsetTitlebar + Tokens.windowCapsuleRadius <= Tokens.radiusSheet);
        c.destroy();
    }

    function test_theRightSide() {
        const c = make(rightControlsComponent, {});
        compare(c.geometry.x0, 0, "the capsule starts at the item's left; the host puts the item at the window's right edge");
        compare(c.implicitWidth, c.geometry.width + Tokens.windowCapsuleInsetUnified, "its inset is on the window's side");
        compare(c.contentStart, 0, "nothing reserved on the left");
        verify(c.reserve > c.geometry.width);
        c.destroy();
    }

    function test_onlyTheCapsuleIsControls() {
        const c = make(controlsComponent, {style: "unified"});
        const g = c.geometry;
        verify(c.overControls(g.x0 + 11, g.y0 + 13), "the close button");
        verify(c.overControls(g.x0 + g.width - 1, g.y0 + 13), "the zoom button's end");
        verify(c.overControls(g.x0 + 2 + 22, g.y0 + 13), "between two buttons, still the capsule");
        verify(!c.overControls(g.x0 + g.width + 1, g.y0 + 13), "right of the capsule");
        verify(!c.overControls(g.x0 + 11, g.y0 + g.height + 1), "below it");
        c.destroy();
    }

    // Actions: plain xdg-toplevel requests -----------------------------------------------------------------------------

    function test_closeAndMinimize() {
        const c = make(controlsComponent, {});
        mouseClick(stage, centre(c.closeButton).x, centre(c.closeButton).y);
        mouseClick(stage, centre(c.minimizeButton).x, centre(c.minimizeButton).y);
        compare(win.calls.join(","), "close,minimize");
        c.destroy();
    }

    function test_zoomTogglesMaximized() {
        const c = make(controlsComponent, {});
        // A normal window asks for maximized; a maximized (or, in the Grassfield session, a floating window Qt believes
        // maximized) goes through showNormal(): the compositor toggles on any request.
        c.zoomWindow(false);
        win.visibility = 4;
        c.zoomWindow(false);
        compare(win.calls.join(","), "maximize,normal");
        c.destroy();
    }

    function test_optionClickIsTrueFullScreen() {
        const c = make(controlsComponent, {});
        const p = centre(c.zoomButton);
        mouseClick(stage, p.x, p.y, Qt.LeftButton, Qt.AltModifier);
        compare(win.calls.join(","), "fullscreen");
        win.visibility = 5;
        c.zoomWindow(true);
        compare(win.calls.join(","), "fullscreen,normal", "a second Option-zoom leaves full screen");
        c.destroy();
    }

    // R-4.1.3: resting on zoom or holding it opens the layout menu (the compositor plugin sees the pointer rest there); a press
    // held that long is the menu's, never a zoom.
    function test_aLongPressOnZoomNeverZooms() {
        const c = make(controlsComponent, {});
        const p = centre(c.zoomButton);
        mousePress(stage, p.x, p.y);
        wait(Tokens.windowCapsuleMenuDelayMs + 100);
        mouseRelease(stage, p.x, p.y);
        compare(win.calls.length, 0, "held past the menu's delay: no zoom");
        mouseClick(stage, p.x, p.y);
        compare(win.calls.join(","), "maximize", "a click still zooms");
        verify(WindowActions.zoomOnRelease(100, 450));
        verify(!WindowActions.zoomOnRelease(450, 450));
        c.destroy();
    }

    function test_handledKeepsTheDefault() {
        const c = make(controlsComponent, {});
        c.closeRequested.connect(() => {
            c.handled = true;
        });
        c.closeWindow();
        compare(win.calls.length, 0);
        c.destroy();
    }

    // States ------------------------------------------------------------------------------------------------------------

    // The capsule's tint and outline change over motion.fast (docs/design-system.md section 8): read them once settled.
    function settle() {
        wait(Tokens.motionFast + 60);
    }

    function test_theStatesOfTheCapsule() {
        const c = make(controlsComponent, {});
        const capsule = findChild(c, "capsule");
        compare(c.capsuleState, "rest");
        fuzzyCompare(Qt.color(capsule.color).a, Tokens.windowCapsuleFillOpacityLight, 0.01, "monochrome at rest: the text colour, lightly");
        compare(Qt.color(capsule.color).r, Qt.color(Appearance.colors.text).r);
        fuzzyCompare(Qt.color(capsule.border.color).a, Tokens.windowCapsuleOutlineOpacity, 0.01);
        win.active = false;
        compare(c.capsuleState, "inactive");
        settle();
        compare(Qt.color(capsule.color).a, 0, "a window that is not key keeps only the outline");
        fuzzyCompare(Qt.color(findChild(c.closeButton, "glyph").ink).a, Tokens.windowCapsuleInactiveGlyphOpacity, 0.01, "its symbols dimmed");
        c.hovered = true;
        compare(c.capsuleState, "hover");
        settle();
        fuzzyCompare(Qt.color(capsule.color).a, Tokens.windowCapsuleHoverTintOpacity, 0.01, "the pointer brings the accent");
        compare(Qt.color(capsule.color).g, Qt.color(Appearance.colors.accent).g);
        fuzzyCompare(Qt.color(capsule.border.color).a, Tokens.windowCapsuleHoverOutlineOpacity, 0.01);
        c.hovered = false;
        win.active = true;
        Appearance.increaseContrast = true;
        settle();
        fuzzyCompare(Qt.color(capsule.border.color).a, 2 * Tokens.windowCapsuleOutlineOpacity, 0.01, "Increase Contrast doubles the outline");
        Appearance.dark = true;
        settle();
        fuzzyCompare(Qt.color(capsule.color).a, Tokens.windowCapsuleFillOpacityDark, 0.01);
        c.destroy();
    }

    function test_thePressedState() {
        const c = make(controlsComponent, {});
        const p = centre(c.closeButton);
        mousePress(stage, p.x, p.y);
        compare(c.capsuleState, "pressed");
        settle();
        fuzzyCompare(Qt.color(findChild(c, "capsule").color).a, Tokens.windowCapsulePressedOpacity, 0.01);
        mouseMove(stage, p.x + 300, p.y);
        mouseRelease(stage, p.x + 300, p.y);
        compare(win.calls.length, 0, "released elsewhere: nothing");
        c.destroy();
    }

    // R-4.1.7: told apart by their symbols, always shown, never by colour alone.
    function test_theSymbolsAreAlwaysShown() {
        const c = make(controlsComponent, {});
        compare(findChild(c.closeButton, "glyph").kind, "close");
        compare(findChild(c.minimizeButton, "glyph").kind, "minimize");
        compare(findChild(c.zoomButton, "glyph").kind, "zoom");
        for (const b of [c.closeButton, c.minimizeButton, c.zoomButton])
            verify(findChild(b, "glyph").visible, "visible at rest");
        c.altHeld = true;
        compare(findChild(c.zoomButton, "glyph").kind, "arrows", "Option held: the full-screen arrows");
        c.destroy();
    }

    // The button under the pointer: Terre with a white symbol for close (6.1:1), the accent for minimize and zoom.
    function test_theButtonUnderThePointer() {
        const c = make(controlsComponent, {});
        const p = centre(c.closeButton);
        mouseMove(stage, p.x, p.y);
        tryVerify(() => c.closeButton.hovered);
        const disc = findChild(c.closeButton, "disc");
        verify(disc.visible);
        compare(Qt.color(disc.color), Qt.color(Tokens.windowCloseColor));
        compare(Qt.color(Tokens.windowCloseColor), Qt.color(Tokens.colorBrand.terre), "close is Terre");
        compare(Qt.color(findChild(c.closeButton, "glyph").ink), Qt.color(Tokens.windowCapsuleCloseGlyph));
        verify(contrast(Tokens.windowCapsuleCloseGlyph, Tokens.windowCloseColor) >= 4.5, "the white symbol on Terre");
        const q = centre(c.minimizeButton);
        mouseMove(stage, q.x, q.y);
        tryVerify(() => c.minimizeButton.hovered && !c.closeButton.hovered);
        compare(Qt.color(findChild(c.minimizeButton, "disc").color), Qt.color(Appearance.colors.accent));
        compare(Qt.color(findChild(c.minimizeButton, "glyph").ink), Qt.color(Appearance.colors.accentText));
        tryVerify(() => !findChild(c.closeButton, "disc").visible, 1000, "the disc of the button left fades out");
        mouseMove(stage, 590, 190);
        c.destroy();
    }

    // The disc fades (motion.fast), and a press shows on the button itself: its disc darkens by window.capsulePressedShade.
    function test_theDiscFadesAndAPressShows() {
        const c = make(controlsComponent, {});
        const p = centre(c.closeButton);
        mouseMove(stage, p.x, p.y);
        tryVerify(() => c.closeButton.hovered);
        const disc = findChild(c.closeButton, "disc");
        verify(disc.visible, "visible as soon as the pointer is on the button");
        tryCompare(disc, "opacity", 1, 1000);
        const shade = findChild(c.closeButton, "pressShade");
        compare(shade.opacity, 0, "no shade at rest");
        mousePress(stage, p.x, p.y);
        compare(shade.opacity, Tokens.windowCapsulePressedShade, "the press darkens the disc");
        compare(Qt.color(shade.color), Qt.color(Appearance.colors.shadow));
        mouseRelease(stage, p.x, p.y);
        compare(shade.opacity, 0);
        mouseMove(stage, 590, 190);
        tryVerify(() => !disc.visible, 1000);
        c.destroy();
    }

    // The symbols: centred in their box, the cross and the bar their spans, the square's sides on the device grid and mirrored.
    function test_theSymbolsShareOneOpticalSize() {
        const c = make(controlsComponent, {});
        const g = findChild(c.minimizeButton, "glyph");
        compare(g.width, Tokens.windowCapsuleGlyphSize);
        compare(g.closeHalf * 2, Tokens.windowCapsuleCloseSpan);
        compare(g.minimizeHalf * 2, Tokens.windowCapsuleMinimizeSpan);
        const px = 1 / g.dpr;
        // A straight stroke of an odd device width sits on a pixel's centre, of an even one on a pixel's edge.
        const off = (v) => Math.abs(v * g.dpr - Math.floor(v * g.dpr));
        fuzzyCompare(off(g.barY), g.deviceStroke % 2 === 1 ? 0.5 : 0, 0.001, "the bar on the device grid");
        fuzzyCompare(off(g.zoomLow), g.deviceStroke % 2 === 1 ? 0.5 : 0, 0.001, "the square's side on the device grid");
        fuzzyCompare(g.zoomLow + g.zoomSide, g.width - g.zoomLow, 0.001, "the square mirrored: centred");
        verify(Math.abs(g.zoomSide - Tokens.windowCapsuleZoomSpan) <= px, "the square its span, within a device pixel");
        c.destroy();
    }

    function test_aDisabledButtonIsDimmedAndInert() {
        const c = make(controlsComponent, {canMinimize: false});
        fuzzyCompare(Qt.color(findChild(c.minimizeButton, "glyph").ink).a, Tokens.windowCapsuleInactiveGlyphOpacity, 0.01);
        const p = centre(c.minimizeButton);
        mouseClick(stage, p.x, p.y);
        c.minimizeButton.Accessible.pressAction();
        compare(win.calls.length, 0);
        c.destroy();
    }

    function test_fullScreenHidesTheCapsule() {
        const c = make(controlsComponent, {});
        verify(c.visible);
        compare(c.contentStart > 0, true);
        win.visibility = 5;
        verify(!c.visible);
        compare(c.contentStart, 0);
        compare(c.implicitWidth, 0);
        c.destroy();
    }

    // Accessibility -----------------------------------------------------------------------------------------------------

    function test_accessibleSurface() {
        const c = make(controlsComponent, {});
        compare(c.closeButton.Accessible.role, Accessible.Button);
        compare(c.minimizeButton.Accessible.role, Accessible.Button);
        compare(c.zoomButton.Accessible.role, Accessible.Button);
        compare(c.closeButton.Accessible.name, "Close");
        compare(c.minimizeButton.Accessible.name, "Minimize");
        compare(c.zoomButton.Accessible.name, "Zoom");
        verify(c.closeButton.Accessible.description !== "");
        verify(c.closeButton.Accessible.focusable);
        verify(!c.closeButton.activeFocusOnTab, "not in the Tab chain; the Window menu is the keyboard route");
        compare(c.Accessible.role, Accessible.Grouping);
        c.closeButton.Accessible.pressAction();
        c.minimizeButton.Accessible.pressAction();
        c.zoomButton.Accessible.pressAction();
        compare(win.calls.join(","), "close,minimize,maximize", "the screen reader's press does what the pointer does");
        c.destroy();
    }

    // The toolbar ---------------------------------------------------------------------------------------------------------

    function test_toolbarHeightsAndRoles() {
        const u = make(toolbarComponent, {});
        compare(u.height, 52);
        compare(u.Accessible.role, Accessible.ToolBar);
        const t = make(toolbarComponent, {style: "titlebar"});
        compare(t.height, Tokens.windowTitlebarHeight);
        u.destroy();
        t.destroy();
    }

    function test_toolbarItemsStartAfterTheCapsule() {
        const v = make(toolbarComponent, {showControls: false});
        compare(v.contentStart, Tokens.windowItemsInset, "no capsule here: the items start at the inset");
        verify(!v.controls.visible);
        v.destroy();
        const w = make(toolbarComponent, {});
        verify(w.contentStart >= w.controls.reserve);
        compare(w.contentEnd, Tokens.windowItemsInset);
        verify(w.controls.visible);
        w.destroy();
    }

    // R-4.1.5: the capsule sits on the right when the setting says so; the trailing items end before it.
    function test_theControlsSideSetting() {
        Appearance.controlsSide = "right";
        const u = make(toolbarComponent, {});
        compare(u.controls.side, "right");
        compare(u.controls.x, u.width - u.controls.implicitWidth, "at the window's right edge");
        compare(u.contentStart, Tokens.windowItemsInset);
        verify(u.contentEnd >= u.controls.reserve, "the right end is kept for it");
        verify(u.titleEnd <= u.width - u.contentEnd);
        const capsule = findChild(u.controls, "capsule");
        const right = u.mapFromItem(capsule, capsule.width, 0).x;
        compare(right, u.width - Tokens.windowCapsuleInsetUnified, "as far from the right edge as from the top");
        u.destroy();
    }

    // A window with a sidebar: the toolbar that touches the capsule's side of the window holds it.
    function test_theSidebarToolbarsShareTheCapsule() {
        const side = make(toolbarComponent, {edges: "left", showTitle: false});
        const content = make(toolbarComponent, {edges: "right"});
        verify(side.holdsControls && !content.holdsControls, "left: over the sidebar");
        Appearance.controlsSide = "right";
        verify(!side.holdsControls && content.holdsControls, "right: over the content");
        compare(side.contentStart, Tokens.windowItemsInset);
        side.destroy();
        content.destroy();
    }

    // R-4.1.8 as amended by Q-44: no window wears a line along its top edge, key or not (the horizon line of the key window
    // is retired); the default green's line colour stays, for the rings.
    function test_noHorizonLineOnTheWindow() {
        const u = make(toolbarComponent, {});
        compare(findChild(u, "horizonLine"), null, "no line object");
        compare(u.horizonLine, undefined, "the property is gone");
        compare(Qt.color(Appearance.colors.accentLine), Qt.color(Tokens.colorLight.accentLine), "the default green's line");
        u.destroy();
    }

    // The accent's line colour (the selection and drop rings) holds 3:1 against the window paper in every accent and
    // appearance (A2, a graphic).
    function test_theAccentLineHoldsOnTheWindowPaper() {
        for (const dark of [false, true]) {
            Appearance.dark = dark;
            for (const accent of ["multicolor", "blue", "purple", "pink", "red", "orange", "yellow", "green", "graphite"]) {
                Appearance.accentSetting = accent;
                const paper = dark ? Tokens.colorDark.windowBackground : Tokens.colorLight.windowBackground;
                verify(contrast(Appearance.colors.accentLine, paper) >= 3, accent + (dark ? " dark: " : " light: ") + contrast(Appearance.colors.accentLine, paper).toFixed(2));
            }
        }
    }

    // The other button on the empty space (A11-41): the window's menu, what this window can do, and nothing on a control.
    function test_windowMenu() {
        const u = make(toolbarComponent, {});
        compare(u.windowMenu, null, "nothing is made before it is asked for");
        mouseClick(u, 300, 20, Qt.RightButton);
        tryVerify(() => u.windowMenu !== null && u.windowMenu.opened);
        const words = {minimize: "m", zoom: "z", fullScreen: "f", close: "c"};
        compare(WindowActions.menuRows(true, true, words).map(i => i.id || "-").join(","), "minimize,zoom,-,fullScreen,-,close");
        compare(WindowActions.menuRows(false, false, words).map(i => i.id || "-").join(","), "minimize,-,close", "a window of fixed size stays as large as it is");
        verify(!WindowActions.menuRows(false, false, words)[0].enabled);
        win.calls = [];
        u.windowMenu.chosen("minimize");
        u.windowMenu.chosen("close");
        compare(win.calls.join(","), "minimize,close");
        u.windowMenu.close();
        u.destroy();
    }

    function test_doubleClickSetting() {
        const u = make(toolbarComponent, {doubleClickAction: "zoom"});
        u.doubleClicked();
        compare(u.lastDoubleClick, "zoom");
        compare(win.calls.join(","), "maximize");
        win.calls = [];
        u.doubleClickAction = "minimize";
        u.doubleClicked();
        compare(win.calls.join(","), "minimize");
        win.calls = [];
        u.doubleClickAction = "none";
        u.doubleClicked();
        compare(u.lastDoubleClick, "none");
        compare(win.calls.length, 0);
        u.doubleClickAction = "bogus";
        u.doubleClicked();
        compare(u.lastDoubleClick, "zoom", "an unknown value counts as the default, like the plugin");
        win.calls = [];
        u.doubleClickAction = "minimize";
        u.canMinimize = false;
        u.doubleClicked();
        compare(win.calls.length, 0, "minimize that the window cannot honour does nothing");
        u.destroy();
    }

    // Qt's synthetic test events carry no real timestamps, so TapHandler never counts two taps here: the double-tap
    // itself is checked in the nested session (tests/compositor/client_chrome.sh). A single click must do nothing.
    function test_singleClickOnEmptySpaceDoesNothing() {
        const u = make(toolbarComponent, {doubleClickAction: "zoom"});
        mouseClick(u, 400, 26);
        compare(win.calls.length, 0);
        u.destroy();
    }

    function test_dragFromEmptySpaceMovesTheWindow() {
        const u = make(toolbarComponent, {});
        mouseDrag(u, 400, 26, 200, 100);
        verify(win.calls.indexOf("move") >= 0, "empty space drags the window: " + win.calls.join(","));
        u.destroy();
    }

    function test_dragFromTheCapsuleNeverMovesTheWindow() {
        const u = make(toolbarComponent, {});
        for (const button of [u.controls.closeButton, u.controls.minimizeButton, u.controls.zoomButton]) {
            win.calls = [];
            const p = u.mapFromItem(button, button.width / 2, button.height / 2);
            mouseDrag(u, p.x, p.y, 200, 100);
            compare(win.calls.indexOf("move"), -1, "a drag from a button: " + win.calls.join(","));
        }
        u.destroy();
    }

    // A drag that starts on a toolbar control is the control's, never a window move that would also cancel its click
    // (Preview's Glance header test, 2026-11-22: Qt's default let the drag area take over).
    Component {
        id: toolbarWithButton
        UnifiedToolbar {
            width: 600
            window: win
            title: "A title"
            trailing: [
                ToolButton {
                    objectName: "trailingButton"
                    capsule: true
                    accessibleName: "Info"
                }
            ]
        }
    }

    function test_dragFromAToolbarButtonNeverMovesTheWindow() {
        const u = make(toolbarWithButton, {});
        const b = findChild(u, "trailingButton");
        verify(b !== null);
        const p = u.mapFromItem(b, b.width / 2, b.height / 2);
        mouseDrag(u, p.x, p.y, -200, 100);
        compare(win.calls.indexOf("move"), -1, "a drag from a button: " + win.calls.join(","));
        win.calls = [];
        mouseDrag(u, 300, 26, 200, 100);
        verify(win.calls.indexOf("move") >= 0, "empty space still moves it: " + win.calls.join(","));
        u.destroy();
    }

    function test_pressOnTheCapsuleDoesNotReachTheDragArea() {
        const u = make(toolbarComponent, {});
        const p = centre(u.controls.closeButton);
        mouseDoubleClickSequence(stage, p.x, p.y);
        compare(win.calls.indexOf("maximize"), -1, "the capsule sits above the drag area");
        u.destroy();
    }

    // ADR-0015 Q4(b): the shell's capabilities file dims the minimize button without the plugin --------------------

    function test_minimizeAvailableFollowsTheShellsCapabilitiesFile() {
        verify(WindowActions.minimizeAvailable('{"v":1,"pluginPresent":true,"features":["decorations","minimize"]}'));
        verify(!WindowActions.minimizeAvailable('{"v":1,"pluginPresent":false,"features":[]}'), "no plugin: dimmed");
        verify(!WindowActions.minimizeAvailable('{"v":1,"pluginPresent":true,"features":["decorations"]}'), "plugin without minimize: dimmed");
        // Unknown state (no file, unreadable, another version, wrong types) leaves the button enabled.
        for (const text of ["", "not json", "[]", "null", '{"v":2,"pluginPresent":false}', '{"v":1,"pluginPresent":"no"}', '{"v":1,"pluginPresent":true}'])
            verify(WindowActions.minimizeAvailable(text), "unknown state keeps it enabled: " + text);
    }

    function test_toolbarDimsAndDisablesMinimizeWhenUnavailable() {
        const u = make(toolbarComponent, {canMinimize: false});
        verify(!u.controls.minimizeButton.buttonEnabled);
        verify(u.controls.closeButton.buttonEnabled);
        u.controls.minimizeButton.Accessible.pressAction();
        compare(win.calls.length, 0);
        u.destroy();
    }
}
