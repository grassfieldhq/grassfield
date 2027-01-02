pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import qs.notifications
import qs.overlay.controlcenter
import qs.services
import QtQuick
import Quickshell
import Grassfield.Ui
import "controlcenter/Model.js" as Model
import "../services/BrightnessLogic.js" as BrightnessLogic
import "../services/ConnectLogic.js" as ConnectLogic
import "../menubar/StatusLogic.js" as StatusLogic

// Quick Settings (cahier des charges § 6.7, R-7.7; docs/design-system.md sections 4.3, 8 and 12.12; spec controlcenter.md): ONE
// panel of Highland Mist (the panel class) under its menu bar item, the tiles laid on it as its near plane (cahier § 5.2, "Deux
// reliefs"). From the top:
//  * the toggles, on the 4-column grid of quicksettings.cell and quicksettings.gap: Wi-Fi, Bluetooth, Calm (calm.on, the one
//    mode of Q-42), Appearance, Connect (with a paired device), Airplane Mode, Plateaus, Night Light, Low Power Mode and Stay Awake, a
//    tile of two cells each, its name and its state in words;
//    a toggle with nothing behind it is not shown and the others close up (a Flow, declared in row order, so Tab follows rows);

//  * the levels: one tile of rows for the display, the keyboard backlight and the sound (mute, volume, the devices);
//  * Now Playing, a strip across the panel;
//  * the battery's line and the dev guard's note, as text on the panel.
// Opening Wi-Fi, Bluetooth, Connect, Sound, Appearance or Stay Awake shows its detail in place, in the same panel (back button in
// its header); Esc goes back, then closes. Values come live from the services.
// Motion (R-7.3, R-7.7, section 8; PanelMotion): the panel comes in from the screen's right edge over motion.panel on the panel
// curve, its slight overshoot included, and leaves back towards that edge over motion.normal on the exit curve; the Overlay keeps
// it loaded and drawn through the exit, with no input (Overlay.qml, leaving). Under Reduce Motion it fades in and out where it
// stands, within motion.reducedMax.
FocusScope {
    id: root

    // "", "wifi", "bluetooth", "connect", "sound", "appearance", "profile" or "stayawake".
    property string expanded: ""
    // The detail this panel was opened on, "" for none (Popups' payload: {section, network}).
    readonly property string wanted: Popups.kind === "controlcenter" && root.titleOf(Popups.data.section ?? "") !== "" ? Popups.data.section : ""
    // Shown while a GRASSFIELD_DEV session suppresses a change to the owner's machine.
    property bool devNote: false
    // Text of the note: "dev: not applied" for the dev guard, or why Airplane Mode used its fallback.
    property string noteText: qsTr("dev: not applied")
    // What the Display levels drive (ADR-0045 OC-4; A11-45): the built-in display's backlight and every external display that answers
    // DDC/CI, the main one first ([{kind, output}]; none: hidden).
    readonly property var brightnessTargets: BrightnessLogic.sliderTargets(Brightness.outputNames, Brightness.available, Brightness.ddc, MainDisplay.screenName)
    // Which level rows exist: each row's own condition (the rows' `visible` is the effective visibility, never read for this).
    readonly property bool levelDisplay: brightnessTargets.length > 0
    readonly property bool levelKeyboard: Brightness.kbdAvailable
    readonly property bool levelSound: Audio.ready

    // The name of the display on `output`, as Settings and the menus name it; two of one model are told apart by their connector.
    function displayLabel(output: string): string {
        if (output === "" || BrightnessLogic.isBuiltIn(output))
            return qsTr("Built-in Display");
        const model = n => String((Screens.list.find(s => s.name === n) ?? {model: ""}).model).trim();
        const mine = model(output);
        if (mine === "")
            return output;
        return Screens.names.filter(n => model(n) === mine).length > 1 ? mine + " (" + output + ")" : mine;
    }

    readonly property real gap: Tokens.quicksettingsGap
    readonly property real pad: Tokens.quicksettingsPadding
    readonly property real gridWidth: Tokens.panelControlCenterWidth

    // The way in and out: how far right of its place the panel is at its edge (off the screen's right edge: its own width and
    // the inset that separates it from that edge). The Overlay sets `panelMotion.shown` (false plays the exit).
    readonly property real entranceTravel: panel.width + Tokens.quicksettingsEdgeMargin
    readonly property PanelMotion panelMotion: PanelMotion {
        enter: "panel"
    }
    // The panel at rest, in its window: its Mist is judged over that area while it slides (Material.backdropRect).
    property rect restRect: Qt.rect(0, 0, 0, 0)

    // Heights glide, one owner per change (UI audit of 2026-12-12, M6): opening or closing a detail swaps the panel's content and
    // the panel's height glides over motion.normal (`swapping`, for that long); inside a detail, a list that gains or loses rows
    // glides its own height and the panel follows it frame by frame. Never both at once, so the panel never trails its content.
    // Under Reduce Motion every height is taken at once. The panel's height is not animated while it comes in (its first layout).
    property bool swapping: false
    onExpandedChanged: {
        root.swapping = true;
        swapTimer.restart();
    }

    Timer {
        id: swapTimer
        interval: Tokens.motionNormal
        onTriggered: root.swapping = false
    }

    // The one Mist surface, for the Overlay's blur region (it follows the panel while it slides).
    readonly property var surfaces: [panel]

    function toggleSection(id: string): void {
        if (expanded === id)
            collapse();
        else
            open(id);
    }

    // The reason to pass on when focus moves after an action: a key (the focused control shows its ring) or a click.
    function focusReason(): int {
        const item = root.Window.window ? root.Window.window.activeFocusItem : null;
        return item && item.visualFocus ? Qt.TabFocusReason : Qt.OtherFocusReason;
    }

    function open(id: string): void {
        expanded = id;
        const reason = focusReason();
        Qt.callLater(() => back.forceActiveFocus(reason));
    }

    function collapse(): void {
        const id = expanded;
        expanded = "";
        const reason = focusReason();
        Qt.callLater(() => {
            const target = id === "wifi" ? wifi.row : id === "bluetooth" ? bluetooth.row : id === "connect" && connectTile.visible ? connectTile.row : id === "sound" ? soundChevron : id === "stayawake" ? stayAwake.row : id === "profile" ? profile.row : appearance.row;
            target.forceActiveFocus(reason);
        });
    }

    // An empty text is the dev guard's. Always given: what a call leaves out of a `string` is the word "undefined".
    function showDevNote(text: string): void {
        noteText = text !== "" ? text : qsTranslate("QuickSettings", "dev: not applied");
        devNote = true;
        noteTimer.restart();
    }

    function titleOf(id: string): string {
        switch (id) {
        case "wifi":
            return qsTr("Wi-Fi");
        case "bluetooth":
            return qsTr("Bluetooth");
        case "connect":
            return qsTranslate("QuickSettings", "Connect");
        case "sound":
            return qsTr("Sound");
        case "appearance":
            return qsTr("Appearance");
        case "profile":
            return qsTr("Profile");
        case "stayawake":
            return qsTr("Stay Awake");
        }
        return "";
    }

    function measureRest(): void {
        const p = root.mapToItem(null, 0, 0);
        // The height it glides to: the Mist is judged once over the panel at rest, not on every frame of a glide.
        root.restRect = Qt.rect(p.x, p.y, panel.width, panel.restHeight);
    }

    width: panel.width
    height: panel.restHeight
    Accessible.role: Accessible.Window
    Accessible.name: qsTr("Quick Settings")

    Component.onCompleted: {
        // Night Light has no event source: its state is read each time Quick Settings opens.
        NightShift.refresh();
        OnScreenKeyboard.refresh();
        WirelessDisplay.refresh();
        // Opened on one of its details (the menu bar's network menu: the Wi-Fi list).
        // A network chosen there keeps the keyboard for its password (WifiList.joinChosen); else the back button has it.
        if (root.wanted !== "" && Popups.data.network)
            root.expanded = root.wanted;
        else if (root.wanted !== "")
            root.open(root.wanted);
        Qt.callLater(root.measureRest);
    }
    onWidthChanged: Qt.callLater(root.measureRest)
    onHeightChanged: Qt.callLater(root.measureRest)

    // Only an instance that asked for scanning stops it: the instance built in the background after start (Overlay's prewarm)
    // must not stop the scan of the Quick Settings the user has open.
    Component.onDestruction: {
        if (scanWanted)
            Connectivity.setScanning(false);
    }

    Keys.onEscapePressed: {
        if (expanded !== "")
            collapse();
        else
            Popups.close();
    }

    // Keyboard: Up/Down move focus to the tile above or below, Left/Right to the control beside; a level changes with Left/Right
    // only while it has focus (verticalKeys is off for them), so walking the panel with Down never changes a value. Keys a
    // control did not handle reach these handlers.
    Keys.onUpPressed: event => event.accepted = gridNavigate(root.Window.window ? root.Window.window.activeFocusItem : null, 0, -1)
    Keys.onDownPressed: event => event.accepted = gridNavigate(root.Window.window ? root.Window.window.activeFocusItem : null, 0, 1)
    // Left/Right: the control beside; at the edge of the panel the menu bar's previous or next status menu opens (the walk along
    // the status menus), and Left in an opened detail goes back first.
    Keys.onLeftPressed: event => {
        if (expanded !== "") {
            collapse();
        } else if (!gridNavigate(root.Window.window ? root.Window.window.activeFocusItem : null, -1, 0)) {
            Popups.stepMenu(-1);
        }
        event.accepted = true;
    }
    Keys.onRightPressed: event => {
        if (expanded === "" && !gridNavigate(root.Window.window ? root.Window.window.activeFocusItem : null, 1, 0))
            Popups.stepMenu(1);
        event.accepted = true;
    }

    function collectTargets(node: Item, out: var): void {
        for (const child of node.children) {
            if (!child.visible)
                continue;
            if (child.activeFocusOnTab && child.enabled)
                out.push(child);
            collectTargets(child, out);
        }
    }

    // Moves focus from `from` towards (dx, dy) over the visible focusable controls (Model.navTarget).
    function gridNavigate(from: Item, dx: int, dy: int): bool {
        const targets = [];
        collectTargets(root, targets);
        const rects = targets.map(t => {
            const p = t.mapToItem(root, 0, 0);
            return {x: p.x, y: p.y, w: t.width, h: t.height};
        });
        const i = Model.navTarget(rects, targets.indexOf(from), dx, dy);
        if (i < 0)
            return false;
        targets[i].forceActiveFocus(Qt.TabFocusReason);
        return true;
    }

    // Scanning only while the list is on screen.
    readonly property bool scanWanted: expanded === "wifi" && Connectivity.wifiEnabled
    onScanWantedChanged: Connectivity.setScanning(scanWanted)

    Timer {
        id: noteTimer
        interval: Tokens.panelCcNoteTimeout
        onTriggered: root.devNote = false
    }

    Connections {
        target: Connectivity
        function onDevSuppressed() {
            root.showDevNote("");
        }
        function onAirplaneFallback(why) {
            root.showDevNote(why);
        }
    }

    Connections {
        target: BluetoothState
        function onDevSuppressed() {
            root.showDevNote("");
        }
    }

    Connections {
        target: Audio
        function onDevSuppressed() {
            root.showDevNote("");
        }
    }

    Connections {
        target: NightShift
        function onDevSuppressed() {
            root.showDevNote("");
        }
    }

    Connections {
        target: Battery
        function onDevSuppressed() {
            root.showDevNote("");
        }
    }

    // One level: a leading glyph (or control), a knobless slider, an optional trailing control. Its height keeps the hit target.
    // Every row keeps the same leading and trailing columns (the mute button's and the devices chevron's widths), so the tracks
    // of all the levels start and end on one vertical (the UI audit of 2026-12-09, 5.4: they started 4 px apart and the sound's
    // ended 26 px short).
    component LevelRow: Row {
        readonly property real leadWidth: Tokens.quicksettingsLevelGlyph + Tokens.spacingXs
        readonly property real trailWidth: Tokens.menuIconSize + Tokens.spacingXs
        readonly property real trackWidth: width - leadWidth - trailWidth - 2 * spacing
        width: parent ? parent.width : 0
        height: Tokens.quicksettingsLevelRowHeight
        spacing: Tokens.spacingSm
    }

    // A level's leading glyph, centred in the leading column.
    component LevelGlyph: Item {
        property alias name: glyph.name
        anchors.verticalCenter: parent.verticalCenter
        width: Tokens.quicksettingsLevelGlyph + Tokens.spacingXs
        height: width

        Icon {
            followsText: false
            id: glyph
            anchors.centerIn: parent
            size: Tokens.quicksettingsLevelGlyph
        }
    }

    // The empty trailing column of a level without a control there.
    component LevelTrail: Item {
        width: Tokens.menuIconSize + Tokens.spacingXs
        height: 1
    }

    Material {
        id: panel
        objectName: "quickSettingsPanel"
        mistClass: "panel"
        elevation: "menu"
        x: root.panelMotion.away * root.entranceTravel
        width: root.gridWidth + 2 * Tokens.quicksettingsPanelPadding
        readonly property real restHeight: body.implicitHeight + 2 * Tokens.quicksettingsPanelPadding
        height: restHeight
        radius: Tokens.radiusPanel
        opacity: root.panelMotion.opacity
        // While it slides, its Mist is judged over its place at rest (the backdrop under it does not change under it).
        backdropRect: root.restRect

        Behavior on height {
            enabled: root.swapping && !Appearance.reduceMotion && root.panelMotion.shown
            NumberAnimation {
                duration: Appearance.duration(Tokens.motionNormal)
                // A resize: the standard curve (docs/design-system.md section 8).
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curve
            }
        }

        // The content is laid out at its final height while the panel's edge glides to it on a swap (M6): it does not draw past
        // the edge (the clip is on the content, never on the Mist, whose shadow lies outside the shape).
        Item {
            x: Tokens.quicksettingsPanelPadding
            y: Tokens.quicksettingsPanelPadding
            width: root.gridWidth
            height: Math.max(0, panel.height - 2 * Tokens.quicksettingsPanelPadding)
            clip: root.swapping

            Column {
                id: body
                width: parent.width
                spacing: root.gap

                Flow {
                    id: toggles
                    objectName: "toggles"
                    width: parent.width
                    spacing: root.gap
                    visible: root.expanded === ""
                    // The grid's cells the shown toggles before Stay Awake take (each tile's own condition, never its `visible`).
                    readonly property int others: 2 * [wifi, bluetooth, calm, appearance, profile, connectTile, airplane, plateaus, nightLight, onScreenKeyboard, rotationLock, lowPower].filter(t => t.available).length
                    readonly property int cells: toggles.others + (wirelessDisplay.available ? wirelessDisplay.cols : 0)

                    ToggleTile {
                        id: wifi
                        iconName: Connectivity.wifiEnabled && Connectivity.wifiIconName === "wifi-off" ? "wifi-3" : Connectivity.wifiIconName
                        title: qsTr("Wi-Fi")
                        subtitle: !Connectivity.wifiEnabled ? qsTranslate("QuickSettings", "Off")
                            : Connectivity.wifiConnected && Connectivity.signInNeeded ? qsTr("Sign-in needed")
                            : Connectivity.wifiConnected ? Connectivity.wifiConnected.name
                            : Connectivity.wiredConnected ? qsTr("Wired network") : qsTranslate("QuickSettings", "Not connected")
                        toggleOn: Connectivity.wifiEnabled && Connectivity.wifiDevice !== null
                        // Without the network service or a Wi-Fi adapter the tile is hidden, never shown dead: Settings › Wi-Fi
                        // explains why (docs/specs/controlcenter.md, States).
                        available: Connectivity.available && Connectivity.wifiDevice !== null
                        expandable: true
                        expanded: root.expanded === "wifi"
                        onToggled: Connectivity.toggleWifi(!Connectivity.wifiEnabled)
                        onExpandToggled: root.toggleSection("wifi")
                    }

                    ToggleTile {
                        id: bluetooth
                        iconName: "bluetooth"
                        title: qsTr("Bluetooth")
                        subtitle: BluetoothState.description
                        toggleOn: BluetoothState.enabled
                        available: BluetoothState.available
                        expandable: true
                        expanded: root.expanded === "bluetooth"
                        onToggled: BluetoothState.setEnabled(!BluetoothState.enabled)
                        onExpandToggled: root.toggleSection("bluetooth")
                    }

                    // Calm (cahier des charges R-4.8.5 and section 13, Q-42: one mode, the former Quiet merged into it): banners are
                    // held back but critical ones and those of its allowed apps (calm.on); its schedule is in Settings > Calm.
                    ToggleTile {
                        id: calm
                        iconName: "moon"
                        title: qsTr("Calm")
                        subtitle: Notifications.calm ? qsTr("On") : qsTranslate("QuickSettings", "Off")
                        toggleOn: Notifications.calm
                        onToggled: Notifications.setCalm(!Notifications.calm)
                    }

                    // Its own symbol, a sun on the horizon line (light and dark at once): the moon is Calm's, and one symbol has one
                    // meaning (UI audit 2026-12-09, 5.4).
                    ToggleTile {
                        id: appearance
                        iconName: "appearance"
                        // Not a switch: the tile opens the Appearance detail and says so (role Button).
                        switches: false
                        title: qsTr("Appearance")
                        subtitle: Model.appearanceLabel(Settings.appearance, {light: qsTranslate("QuickSettings", "Light"), dark: qsTr("Dark"), auto: qsTranslate("QuickSettings", "Auto")})
                        // Not a switch: the disk and the text open the Appearance detail.
                        expandable: true
                        expanded: root.expanded === "appearance"
                        onToggled: root.toggleSection("appearance")
                        onExpandToggled: root.toggleSection("appearance")
                    }

                    // The profile that is on (R-6.18.1, ADR-0115): its own symbol and its name. Not a switch: one is chosen in the detail.
                    ToggleTile {
                        id: profile
                        iconName: ProfileRules.symbolOf(Profiles.profile)
                        switches: false
                        title: qsTr("Profile")
                        subtitle: Profiles.profile !== null ? ProfileRules.nameOf(Profiles.profile) : qsTranslate("QuickSettings", "None", "no profile is on")
                        toggleOn: Profiles.profile !== null
                        available: Profiles.list.length > 0
                        expandable: true
                        expanded: root.expanded === "profile"
                        onToggled: root.toggleSection("profile")
                        onExpandToggled: root.toggleSection("profile")
                    }

                    // The paired phones and computers (ADR-0103): there with the first of them, as Connect is off for most people.
                    // Not a switch: Connect is turned on and off in Settings.
                    ToggleTile {
                        id: connectTile
                        readonly property var here: ConnectLogic.summary(Connect.devices)
                        iconName: "phone"
                        switches: false
                        title: qsTr("Connect")
                        subtitle: here.count === 0 ? qsTranslate("QuickSettings", "Not connected") : here.count === 1 ? here.name : qsTr("%1 devices").arg(here.count)
                        available: Connect.devices.length > 0
                        expandable: true
                        expanded: root.expanded === "connect"
                        // The last one was unpaired, or the service went: nothing is left to show.
                        onAvailableChanged: {
                            if (!available && expanded)
                                root.collapse();
                        }
                        onToggled: root.toggleSection("connect")
                        onExpandToggled: root.toggleSection("connect")
                    }

                    ToggleTile {
                        id: airplane
                        iconName: "airplane"
                        title: qsTr("Airplane Mode")
                        subtitle: Connectivity.airplane ? qsTr("On") : qsTranslate("QuickSettings", "Off")
                        toggleOn: Connectivity.airplane
                        available: Connectivity.airplaneAvailable
                        onToggled: Connectivity.setAirplane(!Connectivity.airplane)
                    }

                    PlateausToggle {
                        id: plateaus
                    }

                    // Night Light: warmer colours (grassfield-nightshift, hyprsunset behind it). Hidden without the helper.
                    ToggleTile {
                        id: nightLight
                        iconName: "lightbulb"
                        title: qsTr("Night Light")
                        subtitle: NightShift.on ? qsTr("On") : qsTranslate("QuickSettings", "Off")
                        toggleOn: NightShift.on
                        available: NightShift.available
                        onToggled: NightShift.setOn(!NightShift.on)
                    }

                    // The keyboard on the screen: shown and put away from here (Settings > Accessibility > Keyboard installs it).
                    ToggleTile {
                        id: onScreenKeyboard
                        iconName: "keyboard"
                        title: qsTr("On-Screen Keyboard")
                        subtitle: Settings.onScreenKeyboard ? qsTr("On") : qsTranslate("QuickSettings", "Off")
                        toggleOn: Settings.onScreenKeyboard
                        available: OnScreenKeyboard.installed
                        onToggled: Settings.setOnScreenKeyboard(!Settings.onScreenKeyboard)
                    }

                    // Rotation Lock: the picture stays as it is when the computer turns. Only where the picture turns by itself
                    // (Settings > Displays; platform/PanelRotation.qml).
                    ToggleTile {
                        id: rotationLock
                        iconName: "rotate-left"
                        title: qsTr("Rotation Lock")
                        subtitle: Settings.rotationLocked ? qsTr("On") : qsTranslate("QuickSettings", "Off")
                        toggleOn: Settings.rotationLocked
                        available: PanelRotation.available
                        onToggled: Settings.setRotationLocked(!Settings.rotationLocked)
                    }

                    // A wireless display (docs/specs/wireless-display.md): not a switch, it opens the panel that lists the televisions. Once its
                    // program is installed, where it has room (Model.spareTile); Search and Settings have it anyway.
                    ToggleTile {
                        id: wirelessDisplay
                        iconName: "display"
                        switches: false
                        title: qsTr("Wireless Display")
                        subtitle: WirelessDisplay.busy ? WirelessDisplay.name : qsTranslate("QuickSettings", "Not connected")
                        toggleOn: WirelessDisplay.on
                        available: WirelessDisplay.installed && Model.spareTile(toggles.others, root.Screen.height >= Tokens.quicksettingsRoomyHeight)
                        onToggled: WirelessDisplay.open()
                    }

                    // Low Power Mode: the power-saver profile of power-profiles-daemon (off returns to Balanced). Only with a battery.
                    ToggleTile {
                        id: lowPower
                        iconName: "battery"
                        title: qsTr("Low Power Mode")
                        subtitle: Battery.lowPower ? qsTr("On") : qsTranslate("QuickSettings", "Off")
                        toggleOn: Battery.lowPower
                        available: Battery.present
                        onToggled: Battery.setLowPower(!Battery.lowPower)
                    }

                    // Stay Awake (R-6.14.8, ADR-0079 section 3.4): the disk turns it on until it is turned off, or off; its detail has
                    // the durations. While it is on the menu bar shows its item. Last, it closes the grid: as wide as what its row has
                    // left, or a row of its own (Model.closingCols).
                    ToggleTile {
                        id: stayAwake
                        cols: Model.closingCols(toggles.cells)
                        iconName: "cup"
                        title: qsTr("Stay Awake")
                        subtitle: StayAwake.stateText
                        toggleOn: StayAwake.on
                        expandable: true
                        expanded: root.expanded === "stayawake"
                        onToggled: StayAwake.setOn(!StayAwake.on)
                        onExpandToggled: root.toggleSection("stayawake")
                    }
                }

                // The levels: one tile, a row each (docs/design-system.md 12.12: the slider radius). The name of each level is its
                // glyph and its accessible name.
                Tile {
                    id: levels
                    objectName: "levels"
                    cols: 4
                    rows: 0
                    radius: Tokens.quicksettingsRadiusSlider
                    contentHeight: levelColumn.implicitHeight + 2 * Tokens.spacingXs
                    // From the rows' own conditions (levelDisplay, levelKeyboard, levelSound), never from their `visible`: that is the
                    // effective visibility, false whenever the panel is hidden (a re-open, or its exit), and it latched the tile off.
                    visible: root.expanded === "" && (root.levelDisplay || root.levelKeyboard || root.levelSound)

                    Column {
                        id: levelColumn
                        x: root.pad
                        y: Tokens.spacingXs
                        width: parent.width - 2 * root.pad

                        // One slider a display; with several, each under the name of its own.
                        Repeater {
                            model: ScriptModel {
                                // Words, not objects: a level that changes does not make the rows again under the pointer.
                                values: root.brightnessTargets.map(t => t.kind + " " + t.output)
                            }

                            Column {
                                id: display
                                required property string modelData
                                readonly property bool ddc: modelData.startsWith("ddc ")
                                readonly property string output: modelData.slice(modelData.indexOf(" ") + 1)
                                readonly property string name: root.displayLabel(output)
                                readonly property bool named: root.brightnessTargets.length > 1
                                width: parent.width

                                Caption {
                                    objectName: "displayName"
                                    visible: display.named
                                    x: displayRow.leadWidth + displayRow.spacing
                                    topPadding: Tokens.spacingXs
                                    width: displayRow.trackWidth
                                    text: display.name
                                    Accessible.ignored: true
                                }

                                LevelRow {
                                    id: displayRow

                                    LevelGlyph {
                                        name: "sun"
                                    }

                                    Slider {
                                        id: displaySlider
                                        trackHeight: Tokens.controlSliderTrackCompact
                                        knobless: true
                                        verticalKeys: false
                                        width: displayRow.trackWidth
                                        anchors.verticalCenter: parent.verticalCenter
                                        accessibleName: display.named ? qsTr("Brightness of %1", "a display's name").arg(display.name) : qsTr("Display brightness")
                                        value: display.ddc ? Math.max(0, Brightness.outputLevel(display.output)) : Brightness.level
                                        onMoved: v => {
                                            // An external display takes the last value of a drag (one DDC/CI command at a time).
                                            const taken = display.ddc ? Brightness.setOutputLevel(display.output, v) : Brightness.setLevel(v);
                                            // A refused change (dev guard, no device) snaps the slider back to the real value.
                                            if (!taken) {
                                                displaySlider.reset();
                                                if (Brightness.devSession)
                                                    root.showDevNote("");
                                            }
                                        }
                                    }

                                    LevelTrail {}
                                }
                            }
                        }

                        LevelRow {
                            id: keyboardRow
                            visible: root.levelKeyboard

                            LevelGlyph {
                                name: "keyboard"
                            }

                            Slider {
                                id: kbdSlider
                                trackHeight: Tokens.controlSliderTrackCompact
                                knobless: true
                                verticalKeys: false
                                width: keyboardRow.trackWidth
                                anchors.verticalCenter: parent.verticalCenter
                                accessibleName: qsTr("Keyboard brightness")
                                value: Brightness.kbdLevel
                                onMoved: v => {
                                    if (!Brightness.setKbdLevel(v)) {
                                        kbdSlider.reset();
                                        if (Brightness.devSession)
                                            root.showDevNote("");
                                    }
                                }
                            }

                            LevelTrail {}
                        }

                        LevelRow {
                            id: soundRow
                            visible: root.levelSound

                            // The sound's glyph is its mute button.
                            NavItem {
                                id: mute
                                anchors.verticalCenter: parent.verticalCenter
                                width: soundRow.leadWidth
                                height: width
                                ringRadius: width / 2
                                accessibleName: Audio.muted ? qsTr("Unmute") : qsTranslate("QuickSettings", "Mute")
                                onActivated: Audio.toggleMute()

                                Icon {
                                    followsText: false
                                    anchors.centerIn: parent
                                    size: Tokens.quicksettingsLevelGlyph
                                    name: Audio.iconName
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.ArrowCursor
                                    onClicked: {
                                        mute.forceActiveFocus();
                                        Audio.toggleMute();
                                    }
                                }
                            }

                            Slider {
                                id: volumeSlider
                                trackHeight: Tokens.controlSliderTrackCompact
                                knobless: true
                                verticalKeys: false
                                width: soundRow.trackWidth
                                anchors.verticalCenter: parent.verticalCenter
                                accessibleName: qsTr("Output volume")
                                to: Audio.maxVolume
                                value: Audio.volume
                                onMoved: v => {
                                    if (!Audio.setVolume(v))
                                        volumeSlider.reset();
                                }
                            }

                            NavItem {
                                id: soundChevron
                                anchors.verticalCenter: parent.verticalCenter
                                width: soundRow.trailWidth
                                height: width
                                ringRadius: width / 2
                                accessibleName: qsTr("Sound devices")
                                Accessible.checkable: true
                                Accessible.checked: root.expanded === "sound"
                                onActivated: root.toggleSection("sound")
                                handlesArrow: true
                                onArrow: direction => {
                                    if (direction > 0)
                                        root.open("sound");
                                    else
                                        soundChevron.navigate(-1, 0);
                                }

                                Icon {
                                    anchors.centerIn: parent
                                    size: Tokens.panelCcChevron
                                    name: "chevron-right"
                                    color: Appearance.colors.textSecondary
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.ArrowCursor
                                    onClicked: {
                                        soundChevron.forceActiveFocus();
                                        root.toggleSection("sound");
                                    }
                                }
                            }
                        }
                    }
                }

                // Only while something plays or a track is paused (the bar's Now Playing item's rule): an empty strip with disabled
                // controls was noise (the UI audit of 2026-12-09, 5.4; cahier des charges R-7.1).
                NowPlaying {
                    id: nowPlaying
                    visible: root.expanded === "" && StatusLogic.nowPlayingShown(true, Media.available, Media.playing, Media.title)
                }

                // The opened detail, in place: Wi-Fi and Bluetooth lists, sound devices, Appearance and Material, Stay Awake's durations.
                Column {
                    id: detail
                    objectName: "detail"
                    visible: root.expanded !== ""
                    width: parent.width
                    spacing: Tokens.spacingSm

                    Item {
                        width: parent.width
                        height: Tokens.quicksettingsBackSize

                        NavItem {
                            id: back
                            width: Tokens.quicksettingsBackSize
                            height: width
                            ringRadius: width / 2
                            accessibleName: qsTr("Back")
                            onActivated: root.collapse()
                            handlesArrow: true
                            onArrow: direction => {
                                if (direction < 0)
                                    root.collapse();
                            }

                            Icon {
                                anchors.centerIn: parent
                                size: Tokens.panelCcChevron
                                name: "chevron-right"
                                rotation: 180
                                color: Appearance.colors.textSecondary
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.ArrowCursor
                                onClicked: root.collapse()
                            }
                        }

                        // The detail's title: 15/600, the title role (docs/design-system.md section 5).
                        Label {
                            anchors.left: back.right
                            anchors.leftMargin: Tokens.spacingSm
                            anchors.right: headerToggle.left
                            anchors.rightMargin: Tokens.spacingSm
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.titleOf(root.expanded)
                            font.pixelSize: Tokens.typographyTitleSize
                            font.weight: Tokens.typographyTitleWeight
                            Accessible.role: Accessible.Heading
                            Accessible.name: text
                        }

                        Toggle {
                            id: headerToggle
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: root.expanded === "wifi" || root.expanded === "bluetooth" || root.expanded === "stayawake"
                            checked: root.expanded === "wifi" ? Connectivity.wifiEnabled : root.expanded === "stayawake" ? StayAwake.on : BluetoothState.enabled
                            accessibleName: root.titleOf(root.expanded)
                            onToggled: value => {
                                if (root.expanded === "wifi")
                                    Connectivity.toggleWifi(value);
                                else if (root.expanded === "stayawake")
                                    StayAwake.setOn(value);
                                else
                                    BluetoothState.setEnabled(value);
                            }
                        }
                    }

                    // Each section is made when it is opened and let go when it closes: the panel opens without building the lists
                    // it does not show.
                    Loader {
                        width: parent.width
                        active: root.expanded === "wifi"
                        visible: active
                        sourceComponent: WifiList {
                            glide: !root.swapping
                            joinWanted: Popups.kind === "controlcenter" ? (Popups.data.network ?? "") : ""
                        }
                    }

                    Loader {
                        width: parent.width
                        active: root.expanded === "bluetooth"
                        visible: active
                        sourceComponent: BluetoothList {
                            glide: !root.swapping
                        }
                    }

                    Loader {
                        width: parent.width
                        active: root.expanded === "connect"
                        visible: active
                        sourceComponent: ConnectList {}
                    }

                    Loader {
                        width: parent.width
                        active: root.expanded === "sound"
                        visible: active
                        sourceComponent: SoundList {}
                    }

                    Loader {
                        width: parent.width
                        active: root.expanded === "appearance"
                        visible: active
                        sourceComponent: AppearanceSection {}
                    }

                    Loader {
                        width: parent.width
                        active: root.expanded === "profile"
                        visible: active
                        sourceComponent: ProfileList {}
                    }

                    Loader {
                        width: parent.width
                        active: root.expanded === "stayawake"
                        visible: active
                        sourceComponent: StayAwakeList {}
                    }
                }

                // The battery, as a line on the panel: its glyph, the charge and where the power comes from. Only with a battery.
                Row {
                    id: batteryLine
                    objectName: "batteryLine"
                    visible: root.expanded === "" && Battery.present
                    x: root.pad
                    width: parent.width - 2 * root.pad
                    spacing: Tokens.spacingSm
                    Accessible.role: Accessible.StaticText
                    // One sentence: the charge, its level in words and the state (the source follows from the state).
                    Accessible.name: Battery.spoken

                    Icon {
                        id: batteryGlyph
                        anchors.verticalCenter: parent.verticalCenter
                        size: Tokens.menuIconSize
                        name: Battery.glyphName
                    }

                    Label {
                        id: batteryPercent
                        anchors.verticalCenter: parent.verticalCenter
                        text: Battery.percentText
                        // Tabular figures: a changing number keeps its width and does not move what stands beside it (UI audit of 2026-12-12, T4).
                        font.features: {"tnum": 1}
                        font.weight: Tokens.typographyTitleWeight
                    }

                    // A long French line wraps to a second line rather than ending in an ellipsis (R-8.5).
                    Caption {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - batteryGlyph.width - batteryPercent.width - 2 * parent.spacing
                        text: Battery.description
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                    }
                }

                // The dev guard's note (or why Airplane Mode used its fallback), as a line on the panel.
                Caption {
                    id: note
                    visible: root.devNote
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: root.noteText
                }
            }
        }
    }
}
