pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import qs.services
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import "CaptureModel.js" as Model

// The capture toolbar's window (spec docs/specs/system-dialogs.md "Capture toolbar", ADR-0045 OC-1), one per screen, mapped
// only on the controller's screen while open. As Search, a full-screen transparent overlay that holds the keyboard (exclusive)
// and swallows the clicks around the bar (the display is in capture mode while the toolbar shows). Grassfield's own bar (UI
// audit of 2026-12-09, 5.8; owner decision Q-35): a floating plate of Highland Mist (the panel class, the floating corner, not a
// capsule), centred over the Dock's band, built of the toolbar's one grammar (docs/design-system.md section 12.9: ToolbarGroup):
//   [Close]  [Picture | Video]  [Whole Screen | One Window | An Area | Text in an Area]  [Options]  Capture or Record
// What is made (a picture or a video) and of what (an area of the display) are two choices, each a group of radio buttons whose
// selected one shows its plate; together they are one mode (CaptureModel.modeFor). A video is of the whole screen or an area. The action is the shared primary
// Button, and Options opens the shared PopupMenu (section headers, check marks) above itself, inside this window. Without
// gpu-screen-recorder the Picture | Video group is not shown (OC-0 rule 3).
// The modes act on this surface (the design review of OC-1, H1):
// - An area (a picture, a video, the text of an area): a frame over the dimmed display (capture.frameVeil around it, capture.border on it, eight handles), opened on
//   the display's last frame (capture.lastSelection) or centred; a drag on a handle resizes it, inside moves it, outside draws a
//   new one, with the size readout beside the pointer; Capture/Record and Return act on its geometry.
// - One window: the window under the pointer is tinted with the accent (every display's surface takes input then); a click
//   captures it. The pointer is the camera of Grassfield's cursor theme, drawn by the plugin (capture-suite.md C2b; the
//   crosshair without it); the bar keeps the arrow.
// With Options > Freeze the Screen First (CaptureModel.freezes), an area and one window are chosen on the frozen screen instead
// (CaptureFrozen), once Capture was pressed: no frame and no tint here.
// - The whole screen: a click on a display captures or records that display; Capture keeps every display, Record this one.
// The geometry goes to grassfield-capture (--geometry, --output); its crosshair stays the fallback (Return on One Window with no
// window known).
Variants {
    id: root

    required property var controller

    // The display that has held the keyboard since the toolbar opened ("" before the first); see the windows' holdsKeyboard.
    property string holder: ""
    readonly property bool isOpen: controller.open
    onIsOpenChanged: {
        if (!isOpen)
            holder = "";
        else
            Compositor.requestWindowRefresh(); // the focus order is only re-read on request
    }

    // The display whose pointer shows the camera of the window pick ("" none): the camera follows the pointer between
    // displays, so a display that lets go after another took it changes nothing.
    property string cameraHolder: ""
    function camera(name: string, on: bool): void {
        if (on) {
            if (root.cameraHolder !== name) // also after a display that held it went away
                Compositor.capturePointer(true);
            root.cameraHolder = name;
        } else if (root.cameraHolder === name) {
            root.cameraHolder = "";
            Compositor.capturePointer(false);
        }
    }

    model: Screens.list

    // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: win

        required property ShellScreen modelData

        readonly property string name: modelData ? modelData.name : ""
        // The toolbar's display: the bar, the keyboard (exclusive) and the frame of the Selected Portion modes are here.
        readonly property bool shown: root.controller.open && root.controller.screenName === win.name
        // This display's surface takes input: the toolbar's display, and every display in the modes that take a click anywhere
        // (an Entire Screen mode: the display clicked; Capture Selected Window: the window clicked).
        readonly property bool covered: win.shown || root.controller.coversAll
        // The display that holds the keyboard. A layer surface with Exclusive keyboard keeps the pointer on its own display in
        // the compositor: a click on another display never reaches that display's surface. In the modes that take a click on
        // any display (coversAll) the keyboard therefore follows the pointer's display (the focused monitor), so the display the
        // pointer is on is always the one that is Exclusive; otherwise it is the toolbar's.
        readonly property bool wantsKeyboard: win.covered && win.name === (root.controller.coversAll ? Compositor.activeScreenName : root.controller.screenName)
        // What the surface asks the compositor for. Exclusive keyboard is taken when the layer is mapped: a layer that is already
        // mapped and changes to Exclusive is not given the focus (Escape and Return reached nothing on the display the pointer
        // moved to). The hand-over between displays is therefore a new mapping: the old holder drops to None at once, the new
        // one unmaps, then maps again as Exclusive. `root.holder` names the display that held it since the toolbar opened.
        // While a security sheet may hold the keyboard (the polkit sheet or a secret sheet, or its key sink still lingering after
        // a request ended under the user's typing: SessionState.securityKeyboard) nothing here is mapped as Exclusive, neither a
        // hand-over nor the toolbar opening: the surface mapped last with Exclusive takes the keyboard, so the rest of a password
        // would reach the toolbar, where Return captures (opus re-reviews of the ADR-0045 security fixes, MINOR).
        // The hand-over waits for the sheet to go, and then always maps again (a mapped layer turned Exclusive gets no focus).
        property bool holdsKeyboard: false
        property bool remapping: false
        onWantsKeyboardChanged: win.followKeyboard(false)
        readonly property bool sheetOpen: SessionState.securityKeyboard
        onSheetOpenChanged: {
            if (sheetOpen) {
                // A hand-over under way stays unmapped no longer, and maps without the keyboard (keyHandover checks too).
                keyHandover.stop();
                if (win.remapping) {
                    win.remapping = false;
                    win.holdsKeyboard = false;
                }
            } else {
                win.followKeyboard(true);
            }
        }

        // `afterSheet`: a security sheet just went; a display that wants the keyboard and was kept from it takes it now.
        function followKeyboard(afterSheet: bool): void {
            keyHandover.stop();
            win.remapping = false;
            if (!win.wantsKeyboard) {
                win.holdsKeyboard = false;
                return;
            }
            if (win.sheetOpen) {
                win.holdsKeyboard = false;
                return;
            }
            if (afterSheet && win.holdsKeyboard)
                return;
            if (!afterSheet && (root.holder === "" || !win.visible)) {
                win.holdsKeyboard = true;
            } else {
                // Taken over from another display, or after a sheet: unmap, then map as Exclusive.
                win.holdsKeyboard = false;
                win.remapping = true;
                keyHandover.restart();
            }
            root.holder = win.name;
        }
        readonly property bool recordMode: Model.isRecord(root.controller.mode)
        readonly property bool framing: win.shown && Model.isFrame(root.controller.mode) && !root.controller.freezes
        readonly property bool windowMode: win.covered && root.controller.mode === "window" && !root.controller.freezes
        // The display's logical size: the window's once mapped, else the screen's (the window is 0x0 when the frame is first made).
        readonly property var bounds: Model.displayBounds(win.width, win.height, win.modelData ? win.modelData.width : 0, win.modelData ? win.modelData.height : 0)
        // The output's real scale (the size readout's pixels), not the layer surface's integer ratio.
        readonly property real outputScale: Compositor.outputScale(win.name)
        // The frame of the Selected Portion modes ({x, y, w, h}, this display's logical coordinates, CaptureModel.js), the part a
        // press took ("" none, a handle, "inside", "outside", "click"), the pointer, and whether a drag is under way.
        property var frame: ({x: 0, y: 0, w: 0, h: 0})
        property string part: ""
        property string hoverPart: "outside"
        property point pointer: Qt.point(0, 0)
        property bool dragging: false
        // Capture Selected Window: the window under the pointer on this display ({x, y, w, h}, clipped to it) or null.
        property var hovered: null

        onFramingChanged: {
            if (framing)
                win.frame = root.controller.frameFor(win.name, win.bounds);
            win.dragging = false;
        }
        onWidthChanged: win.keepFrame()
        onHeightChanged: win.keepFrame()
        onWindowModeChanged: win.hovered = null
        // The camera pointer (capture-suite.md C2b): the window pick, the pointer on this display, not on the bar or a menu.
        readonly property bool camera: win.windowMode && surface.containsMouse && !barHover.hovered && !win.menuOpen
        onCameraChanged: root.camera(win.name, win.camera)

        // The display changed size (a new mode or scale): the frame stays on it.
        function keepFrame(): void {
            if (win.framing)
                win.frame = Model.clampFrame(win.frame, win.bounds, Tokens.captureFrameMinSize);
        }

        // The window drawn on top under the point (this display's coordinates), clipped to the display; null when none.
        function windowUnder(x: real, y: real): var {
            const hit = Model.windowAt(root.controller.windowsOn(win.name), x, y);
            const box = hit ? Model.clip(hit, win.bounds) : null;
            if (box)
                box.address = hit.address;
            return box;

        }

        function origin(): var {
            return {x: win.modelData ? win.modelData.x : 0, y: win.modelData ? win.modelData.y : 0};
        }

        // Capture or Record (the button, Return): the frame in the Selected Portion modes, the window under the pointer in
        // Capture Selected Window (none known: the helper's crosshair), every display (Record: this one) in the Entire Screen modes.
        function act(): void {
            const mode = root.controller.mode;
            if (win.framing)
                root.controller.trigger("", Model.geometryText(win.frame, win.origin()), "");
            else if (mode === "window")
                root.controller.trigger("", win.hovered ? Model.geometryText(win.hovered, win.origin()) : "", win.hovered ? win.hovered.address : "");
            else
                root.controller.trigger("", "", "");
        }

        // A click on the display (outside the bar): in an Entire Screen mode it captures or records this display, in Capture
        // Selected Window the window under it (nothing there: nothing happens).
        function clickAt(x: real, y: real): void {
            const mode = root.controller.mode;
            if (root.controller.freezes)
                return;
            if (mode === "screen" || mode === "recordScreen") {
                root.controller.trigger(win.name, "", "");
            } else if (mode === "window") {
                const hit = win.windowUnder(x, y);
                if (hit)
                    root.controller.trigger("", Model.geometryText(hit, win.origin()), hit.address);
            }
        }

        function cursorShapeOf(kind: string): int {
            switch (kind) {
            case "sizeFDiag":
                return Qt.SizeFDiagCursor;
            case "sizeBDiag":
                return Qt.SizeBDiagCursor;
            case "sizeHor":
                return Qt.SizeHorCursor;
            case "sizeVer":
                return Qt.SizeVerCursor;
            case "sizeAll":
                return Qt.SizeAllCursor;
            case "cross":
                return Qt.CrossCursor;
            }
            return Qt.ArrowCursor;
        }
        // The Options menu is open, and where it hangs from (its bottom left: over the Options button, above the bar).
        property bool menuOpen: false
        property point menuAt: Qt.point(0, 0)
        readonly property var menuModel: menuOpen ? Model.menuModel(root.controller.mode, root.controller.options, {
            saveTo: qsTr("Destination"),
            // The default places by their folders' names (grassfield-capture makes "Screenshots" in Pictures, translated).
            screenshots: qsTr("Screenshots"),
            videos: qsTr("Videos"),
            desktop: qsTr("Desktop"),
            documents: qsTr("Documents"),
            // The folder that was chosen, by its own name.
            folder: String(root.controller.options.folder).replace(/^.*\//, ""),
            otherFolder: qsTr("Other Folder…"),
            clipboard: qsTr("Clipboard"),
            preview: qsTr("Viewer"),
            timer: qsTr("Delay"),
            none: qsTranslate("CaptureToolbar", "None"),
            three: qsTr("3 Seconds"),
            five: qsTr("5 Seconds"),
            ten: qsTr("10 Seconds"),
            microphone: qsTranslate("CaptureToolbar", "Microphone"),
            micNone: qsTranslate("CaptureToolbar", "None"),
            // The default input by the name the sound settings give it.
            micDefault: Audio.source ? (Audio.sources.length > 1 ? qsTr("Default Input (%1)").arg(Audio.describe(Audio.source)) : Audio.describe(Audio.source)) : qsTr("Default Input"),
            options: qsTr("Options"),
            showThumbnail: qsTr("Show a Thumbnail Afterwards"),
            rememberSelection: qsTr("Keep the Last Area"),
            showPointer: qsTr("Include the Pointer"),
            freeze: qsTr("Freeze the Screen First"),
            hideDesktopIcons: qsTr("Hide Icons on the Desktop"),
            recordCalm: qsTr("Calm While Recording"),
            showClicks: qsTr("Show Clicks"),
            previousArea: qsTr("Capture the Last Area Again")
        }) : []
        // The areas by their names: each area button's name for a screen reader and its tooltip.
        readonly property var areaNames: ({
                "screen": qsTr("Whole Screen"),
                "window": qsTr("One Window"),
                "area": qsTr("An Area"),
                "text": qsTr("Text in an Area")
            })
        // What the bar makes now, and of what (CaptureModel: a mode is one kind and one area).
        readonly property string kind: Model.kindOf(root.controller.mode)
        readonly property string area: Model.areaOf(root.controller.mode)

        screen: modelData
        // Mapped a moment longer than it holds the keyboard: a layer destroyed while Exclusive leaves the compositor with no
        // keyboard focus. The other displays' surfaces (input only) hold it while the pointer is on them (holdsKeyboard).
        visible: (release.mapped || win.covered) && !win.remapping
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: holdsKeyboard ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "grassfield-capture"
        // qmllint disable missing-type
        // The whole display takes input while covered; nothing once closed: the surface stays mapped a moment for the keyboard
        // release, and a click in that moment belongs to the window under it.
        mask: win.covered ? null : passThrough
        BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && win.shown ? blur : null
        // qmllint enable missing-type

        Region {
            id: blur
            item: bar
            radius: Tokens.captureToolbarRadius

            // Only while the menu is open: a Loader keeps its last size once it unloads.
            Region {
                item: win.menuOpen ? menuLoader : null
                radius: Tokens.radiusMenu
            }

            // The size readout's plate, while it shows.
            Region {
                item: readout.visible ? readout : null
                radius: Tokens.captureReadoutRadius
            }
        }

        Region {
            id: passThrough
        }

        Timer {
            id: keyHandover

            interval: Tokens.focusReturnMenuActionSettleMs
            onTriggered: {
                win.holdsKeyboard = win.wantsKeyboard && !win.sheetOpen;
                win.remapping = false;
            }
        }

        KeyboardRelease {
            id: release
            shown: win.holdsKeyboard
        }

        onHoldsKeyboardChanged: {
            if (holdsKeyboard)
                keys.forceActiveFocus();
        }

        onShownChanged: {
            win.menuOpen = false;
            if (shown)
                keys.forceActiveFocus();
        }

        function openMenu(): void {
            const at = optionsButton.mapToItem(win.contentItem, 0, 0);
            win.menuAt = Qt.point(at.x, bar.y - Tokens.spacingSm);
            win.menuOpen = true;
        }

        function closeMenu(): void {
            if (!win.menuOpen)
                return;
            win.menuOpen = false;
            if (win.shown)
                keys.forceActiveFocus();
        }

        function applyMenu(id: string): void {
            win.closeMenu();
            root.controller.setOption(id);
        }

        // Closed but still mapped (the hold): a press the compositor delivered before the empty mask landed is swallowed here,
        // never handled by what lies under it.
        MouseArea {
            anchors.fill: parent
            z: 1000
            visible: !win.covered
            acceptedButtons: Qt.AllButtons
        }

        // The display around the bar (the display is in capture mode). In the Selected Portion modes a drag on a
        // handle resizes the frame, inside it moves it, outside it draws a new one; in Capture Selected Window the window under
        // the pointer is highlighted and a click captures it; in an Entire Screen mode a click captures or records this display.
        // Other presses go nowhere.
        MouseArea {
            id: surface

            property point pressedAt: Qt.point(0, 0)
            property var pressedFrame: null

            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            hoverEnabled: win.covered
            // The upright plus over the display in every mode (Shift-Super-4's pointer): the frame's handles and its inside take
            // their own in the Selected Portion modes.
            cursorShape: win.framing ? win.cursorShapeOf(Model.cursorFor(win.dragging ? win.part : win.hoverPart)) : Qt.CrossCursor
            onPressed: mouse => {
                win.part = "";
                if (mouse.button !== Qt.LeftButton)
                    return;
                surface.pressedAt = Qt.point(mouse.x, mouse.y);
                surface.pressedFrame = win.frame;
                win.part = win.framing ? Model.hitTest(win.frame, mouse.x, mouse.y, Tokens.captureHandleHitSize) : "click";
            }
            onPositionChanged: mouse => {
                win.pointer = Qt.point(mouse.x, mouse.y);
                if (!surface.pressed) {
                    if (win.framing)
                        win.hoverPart = Model.hitTest(win.frame, mouse.x, mouse.y, Tokens.captureHandleHitSize);
                    else if (win.windowMode) {
                        // Assigned only when the rectangle changed: a new object on every move over the same window rebuilt
                        // the highlight's outline each time.
                        const under = win.windowUnder(mouse.x, mouse.y);
                        const was = win.hovered;
                        if (!under || !was || under.x !== was.x || under.y !== was.y || under.w !== was.w || under.h !== was.h
                                || under.address !== was.address)
                            win.hovered = under;
                    }
                    return;
                }
                if (!win.framing || win.part === "" || win.part === "click")
                    return;
                const dx = mouse.x - surface.pressedAt.x;
                const dy = mouse.y - surface.pressedAt.y;
                // A press that has not moved yet is no drag (a click outside the frame leaves it as it is).
                if (!win.dragging && Math.abs(dx) < 2 && Math.abs(dy) < 2)
                    return;
                win.dragging = true;
                if (win.part === "inside")
                    win.frame = Model.move(surface.pressedFrame, dx, dy, win.bounds);
                else if (win.part === "outside")
                    win.frame = Model.drawn(surface.pressedAt.x, surface.pressedAt.y, mouse.x, mouse.y, win.bounds, Tokens.captureFrameMinSize);
                else
                    win.frame = Model.resize(surface.pressedFrame, win.part, dx, dy, win.bounds, Tokens.captureFrameMinSize);
            }
            onReleased: mouse => {
                const part = win.part;
                win.part = "";
                if (win.dragging) {
                    win.dragging = false;
                    root.controller.rememberFrame(win.name, win.frame);
                    win.hoverPart = Model.hitTest(win.frame, mouse.x, mouse.y, Tokens.captureHandleHitSize);
                    return;
                }
                if (part === "click" && mouse.button === Qt.LeftButton)
                    win.clickAt(mouse.x, mouse.y);
            }
            onExited: win.hovered = null
        }

        // Capture Selected Window: the window under the pointer, tinted with the accent, its outline the window's own
        // (Hyprland's superellipse corners, CaptureModel.windowOutline): a circular corner would leave notches at the title bar.
        Shape {
            visible: win.windowMode && win.hovered !== null
            x: win.hovered ? win.hovered.x : 0
            y: win.hovered ? win.hovered.y : 0
            width: win.hovered ? win.hovered.w : 0
            height: win.hovered ? win.hovered.h : 0
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: Appearance.withAlpha(Appearance.colors.accent, Tokens.captureWindowHighlightOpacity)
                strokeColor: "transparent"

                PathPolyline {
                    path: win.hovered ? Model.windowOutline(win.hovered.w, win.hovered.h, Tokens.captureWindowHighlightRadius, Tokens.captureWindowHighlightPower, 12).map(q => Qt.point(q.x, q.y)) : []
                }
            }
        }

        // The Selected Portion modes: the display dimmed around the frame (capture.frameVeil), the frame's hairline (capture.border)
        // and its eight handles.
        Item {
            id: frameLayer

            anchors.fill: parent
            visible: win.framing

            // The dimmed display around the frame and the frame's line. They are in this window, so under the Options menu its Mist
            // would show them unblurred (the compositor blurs only what is behind the window): while the menu is open the group is
            // cut with the menu's own rounded shape (the one its blur region has), so no pixel is neither dimmed nor blurred.
            Item {
                id: dimmed

                anchors.fill: parent
                layer.enabled: win.menuOpen
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskInverted: true
                    maskSource: menuHole
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }

                Rectangle {
                    width: parent.width
                    height: win.frame.y
                    color: Model.qtColor(Tokens.captureFrameVeil)
                }

                Rectangle {
                    y: win.frame.y + win.frame.h
                    width: parent.width
                    height: parent.height - y
                    color: Model.qtColor(Tokens.captureFrameVeil)
                }

                Rectangle {
                    y: win.frame.y
                    width: win.frame.x
                    height: win.frame.h
                    color: Model.qtColor(Tokens.captureFrameVeil)
                }

                Rectangle {
                    x: win.frame.x + win.frame.w
                    y: win.frame.y
                    width: parent.width - x
                    height: win.frame.h
                    color: Model.qtColor(Tokens.captureFrameVeil)
                }

                Rectangle {
                    x: win.frame.x
                    y: win.frame.y
                    width: win.frame.w
                    height: win.frame.h
                    color: "transparent"
                    border.width: Tokens.captureBorderWidth
                    border.color: Model.qtColor(Tokens.captureBorder)
                }
            }

            // The menu's shape, the mask that cuts the group above.
            Item {
                id: menuHole

                width: frameLayer.width
                height: frameLayer.height
                visible: false
                layer.enabled: win.menuOpen

                Rectangle {
                    x: win.menuRect.x
                    y: win.menuRect.y
                    width: win.menuRect.w
                    height: win.menuRect.h
                    radius: Tokens.radiusMenu
                }
            }

            // Eight handles made once, each bound to its place on the frame: a model of fresh points destroyed and made the eight
            // items again on every pointer move of a frame move (audit B-15).
            Repeater {
                model: 8

                delegate: Rectangle {
                    required property int index
                    readonly property var centre: Model.handleCentres(win.frame)[index]

                    x: Math.round(centre.x - width / 2)
                    y: Math.round(centre.y - height / 2)
                    visible: !Model.touches({
                        x: x,
                        y: y,
                        w: width,
                        h: height
                    }, win.menuRect)
                    width: Tokens.captureHandleSize
                    height: Tokens.captureHandleSize
                    radius: width / 2
                    color: Model.qtColor(Tokens.captureBorder)
                    border.width: Tokens.captureBorderWidth
                    border.color: Model.qtColor(Tokens.captureFrameVeil)
                }
            }

            // The size readout beside the pointer while the frame is drawn, moved or resized: the picture's size in pixels.
            Item {
                id: readout

                visible: win.dragging
                width: readoutText.implicitWidth + 2 * Tokens.captureReadoutPaddingX
                height: readoutText.implicitHeight + 2 * Tokens.captureReadoutPaddingY
                x: Math.min(parent.width - width, win.pointer.x + Tokens.captureReadoutOffset)
                y: Math.min(parent.height - height, win.pointer.y + Tokens.captureReadoutOffset)
                Accessible.role: Accessible.StaticText
                Accessible.name: readoutText.text

                // A small text plate of Mist that follows the pointer, as a tooltip: the menu class (docs/design-system.md section 4.3).
                Material {
                    mistClass: "menu"
                    anchors.fill: parent
                    radius: Tokens.captureReadoutRadius
                    shadowEnabled: false
                    // Judged over the whole output (the window covers it), once: the readout follows the pointer, and its rect
                    // measured on each move judged the floor again on each move (audit B-15).
                    backdropRect: Qt.rect(0, 0, readout.parent.width, readout.parent.height)
                }

                Text {
                    id: readoutText

                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: Model.readout(win.frame, win.outputScale)
                    color: Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.captureReadoutTextSize
                    font.features: {"tnum": 1}
                }
            }
        }

        Item {
            id: keys

            focus: true
            Keys.onPressed: event => {
                event.accepted = true;
                switch (event.key) {
                case Qt.Key_Escape:
                    root.controller.hide();
                    break;
                case Qt.Key_Return:
                case Qt.Key_Enter:
                    win.act();
                    break;
                case Qt.Key_Left:
                    root.controller.step(-1);
                    break;
                case Qt.Key_Right:
                    root.controller.step(1);
                    break;
                default:
                    event.accepted = false;
                }
            }
        }

        // One area: a radio button of the areas' group (the toolbar's one grammar), its glyph, named for a screen reader and in its
        // tooltip. Every area stays in the group whatever the kind, so the bar keeps its width and nothing moves under the pointer
        // when the kind changes: an area the kind does not offer (a video of one window, or of a text) is disabled, and so is
        // every video's area while a recording runs (the helper refuses a second one too).
        Component {
            id: areaButton

            ToolButton {
                id: button

                required property var modelData

                objectName: "area_" + button.modelData.id
                capsule: true
                radio: true
                checkable: true
                checked: win.area === button.modelData.id
                enabled: Model.areasFor(win.kind).some(a => a.id === button.modelData.id) && (win.kind !== "video" || root.controller.canRecord)
                iconName: button.modelData.glyph
                accessibleName: win.areaNames[button.modelData.id]
                onClicked: root.controller.choose(Model.modeFor(win.kind, button.modelData.id))
            }
        }

        Item {
            id: bar

            visible: win.shown
            width: row.implicitWidth + 2 * Tokens.captureToolbarPadding
            height: Tokens.captureToolbarHeight
            x: Math.round((win.width - width) / 2)
            // Above the Dock's band (where the Dock lies at the bottom), else above the display's bottom edge.
            y: win.height - Settings.dockFootprintFor(win.name, false).bottom - Tokens.captureToolbarBottomGap - height
            Accessible.role: Accessible.ToolBar
            Accessible.name: qsTr("Capture")
            // Esc from a control of the bar (Tab puts the keyboard there): `keys`, beside the bar, hears only the keys given to it.
            Keys.onEscapePressed: root.controller.hide()

            // The pointer over the bar keeps the arrow, never the window pick's camera.
            HoverHandler {
                id: barHover
            }

            // Swallows presses on the bar itself (between its groups).
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                cursorShape: Qt.ArrowCursor // the bar keeps the arrow over the display's plus
                onPressed: win.closeMenu()
            }

            // The bar's Mist: a floating plate of controls, the panel class (docs/design-system.md section 4.3) with the floating
            // corner (section 6.1), not a capsule.
            Material {
                mistClass: "panel"
                anchors.fill: parent
                radius: Tokens.captureToolbarRadius
            }

            Row {
                id: row

                anchors.centerIn: parent
                spacing: Tokens.captureToolbarGroupGap

                // Close: a single action is a single-button group, the one close symbol (CloseGlyph, R-4.9.2).
                ToolbarGroup {
                    objectName: "closeGroup"

                    ToolButton {
                        capsule: true
                        iconName: "close-glyph"
                        accessibleName: qsTr("Close")
                        onClicked: root.controller.hide()
                    }
                }

                // What is made: a picture or a video (only with the recorder). A video is disabled while a recording runs.
                ToolbarGroup {
                    objectName: "kindGroup"
                    visible: root.controller.recorder

                    ToolButton {
                        objectName: "kind_picture"
                        capsule: true
                        radio: true
                        checkable: true
                        checked: win.kind === "picture"
                        text: qsTr("Picture")
                        onClicked: root.controller.choose(Model.modeFor("picture", win.area))
                    }

                    ToolButton {
                        objectName: "kind_video"
                        capsule: true
                        radio: true
                        checkable: true
                        checked: win.kind === "video"
                        enabled: root.controller.canRecord
                        text: qsTr("Video")
                        onClicked: root.controller.choose(Model.modeFor("video", win.area))
                    }
                }

                // Of what: the whole screen, one window, an area, the text of an area (a video: the whole screen or an area).
                ToolbarGroup {
                    objectName: "areaGroup"

                    Repeater {
                        model: Model.AREAS
                        delegate: areaButton
                    }
                }

                // The tools (ADR-0079 sections 3.2 and 5): each closes the toolbar and starts. Those of the frozen screen not while the
                // helper is busy.
                ToolbarGroup {
                    objectName: "toolsGroup"

                    ToolButton {
                        objectName: "tool_color"
                        capsule: true
                        enabled: CaptureState.phase === "idle"
                        iconName: "eyedropper"
                        accessibleName: qsTr("Pick Colour")
                        onClicked: root.controller.startTool("color")
                    }

                    ToolButton {
                        objectName: "tool_ruler"
                        capsule: true
                        enabled: CaptureState.phase === "idle"
                        iconName: "ruler"
                        accessibleName: qsTr("Ruler")
                        onClicked: root.controller.startTool("ruler")
                    }

                    // Over the live screen: it needs no helper, so a recording does not stop it.
                    ToolButton {
                        objectName: "tool_draw"
                        capsule: true
                        iconName: "draw-screen"
                        accessibleName: qsTr("Draw on Screen")
                        onClicked: root.controller.startTool("draw")
                    }
                }

                // Options: its menu above it; pressed in while the menu is open. Its name is its label (no tooltip).
                ToolbarGroup {
                    objectName: "optionsGroup"

                    ToolButton {
                        id: optionsButton

                        width: optionsLabel.implicitWidth + 2 * Tokens.captureToolbarTextPadding
                        capsule: true
                        checked: win.menuOpen
                        accessibleName: qsTr("Options")
                        tooltip: ""
                        onClicked: {
                            if (win.menuOpen)
                                win.closeMenu();
                            else
                                win.openMenu();
                        }

                        Row {
                            id: optionsLabel

                            anchors.centerIn: parent
                            spacing: Tokens.captureToolbarChevronGap

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: qsTr("Options")
                                color: optionsButton.foreground
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyBodySize
                                font.variableAxes: Appearance.axes(Tokens.typographyBodySize)
                            }

                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "chevron-down"
                                size: Tokens.captureToolbarChevronSize
                                color: optionsButton.glyphColor
                            }
                        }
                    }
                }

                // The action: Capture, or Record for a video (the default button), on the groups' middle line.
                Item {
                    width: action.width
                    height: Tokens.toolbarCapsule

                    Button {
                        id: action
                        objectName: "captureAction"
                        anchors.centerIn: parent
                        primary: true
                        push: true
                        focusPolicy: Qt.NoFocus
                        text: win.recordMode ? qsTr("Record") : qsTranslate("CaptureToolbar", "Capture")
                        enabled: !win.recordMode || root.controller.canRecord
                        onClicked: win.act()
                    }
                }
            }
        }

        // The Options menu, inside this window: it already covers the display and holds the keyboard. A press outside the
        // menu closes it and is swallowed.
        MouseArea {
            anchors.fill: parent
            z: 900
            visible: win.menuOpen
            acceptedButtons: Qt.AllButtons
            onPressed: mouse => {
                const menu = menuLoader.item as PopupMenu;
                if (!menu || !menu.containsPoint(mouse.x, mouse.y))
                    win.closeMenu();
            }
        }

        // Where the Options menu is while it is open ({x, y, w, h}, empty otherwise).
        readonly property var menuRect: win.menuOpen && menuLoader.item !== null ? ({
                x: menuLoader.x,
                y: menuLoader.y,
                w: menuLoader.width,
                h: menuLoader.height
            }) : ({
                x: 0,
                y: 0,
                w: 0,
                h: 0
            })

        Loader {
            id: menuLoader

            readonly property real menuWidth: (item as Item)?.width ?? 0
            readonly property real menuHeight: (item as Item)?.height ?? 0
            // Above the Options button, its left edge under the button's (kept inside the display).
            readonly property point placed: MenuPlace.place({x: win.menuAt.x, y: win.menuAt.y - menuHeight}, {w: menuWidth, h: menuHeight}, {w: win.width, h: win.height}, Tokens.panelPopupMargin)

            z: 901
            x: placed.x
            y: placed.y
            active: win.menuOpen
            sourceComponent: PopupMenu {
                bounds: win.contentItem
                model: win.menuModel
                accessibleName: qsTr("Options")
                onActivated: item => win.applyMenu(item.id)
                onCloseRequested: win.closeMenu()
            }
            onLoaded: (item as Item).forceActiveFocus()
        }
    }
}
