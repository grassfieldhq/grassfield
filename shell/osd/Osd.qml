pragma ComponentBehavior: Bound
pragma Singleton
import qs.platform
import qs.lib
import qs.platform.shortcuts
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import "../services/BrightnessLogic.js" as BrightnessLogic

// On-screen display state (volume, microphone, brightness, keyboard backlight and input source). Spec: docs/specs/osd.md.
//
// Shown when the default sink volume/mute or the backlight change (by any program), and by the
// IPC targets osd (tests), volume and brightness (real changes).
Singleton {
    id: root

    property string kind: "volume"
    property real level: 0
    // The level the whole line stands for: 1, or the volume's own maximum (Audio.maxVolume).
    readonly property real full: root.kind === "volume" ? Math.max(1, Audio.maxVolume) : 1
    property bool muted: false
    property bool shown: false
    // kind "inputsource": the name of the keyboard layout now active (O9); kind "layout": the desktop's active window layout (TL38); kind
    // "unfit": the app whose window is larger than the place asked for it (O12); kind "notice": a few words on why a key did nothing, with
    // the symbol of what it is about. The card shows it instead of a level.

    property string label: ""
    // The output whose brightness the card shows ("" for the active display): a brightness change shows on the display that
    // changed (ADR-0045 OC-4), everything else on the active display.
    property string output: ""
    // Where the card shows: `output` while it is connected, else the active display (Compositor.activeScreenName).
    readonly property string screenName: root.output !== "" && Screens.list.some(s => s.name === root.output) ? root.output : Compositor.activeScreenName

    readonly property string iconName: kind === "microphone" ? (muted ? "microphone-off" : "microphone") : kind === "charge" ? "battery-charging" : kind === "headset" ? "headphones" : kind === "unfit" ? "window" : kind === "notice" ? noticeSymbol : kind === "layout" ? "overview" : kind === "keyboard" || kind === "inputsource" ? "keyboard" : kind === "brightness" ? "sun" : (muted || level <= 0 ? "volume-mute" : level < 0.34 ? "volume-1" : level < 0.67 ? "volume-2" : "volume-3")


    // Whether it is a level: a line and a number, not words alone.
    readonly property bool leveled: ["inputsource", "layout", "microphone", "unfit", "notice", "headset"].indexOf(root.kind) < 0
    // How much of the line it fills (-1: no line).
    readonly property real share: root.kind === "charge" ? Battery.percent / 100 : !root.leveled ? -1 : root.muted ? 0 : root.level / root.full
    // Its words, and its value at their end ("" for none): the card's and the capsule's.
    readonly property string title: root.kind === "charge" ? (Battery.chargePower !== "" ? qsTranslate("Osd", "Charging") : qsTr("Plugged In")) : root.kind === "headset" ? root.label : root.kind === "unfit" ? qsTr("%1 is too large for that place").arg(root.label) : root.kind === "inputsource" || root.kind === "layout" || root.kind === "notice" ? root.label : root.kind === "microphone" ? qsTranslate("Osd", "Microphone") : root.kind === "keyboard" ? qsTr("Keyboard Brightness") : root.kind === "brightness" ? qsTr("Brightness") : qsTr("Volume")
    readonly property string valueText: {
        if (root.kind === "charge")
            return [Battery.percentText, Battery.chargePower].filter(w => w !== "").join(" · ");
        if (root.kind === "headset") {
            const d = root.headsets.find(h => h.name === root.label);
            return d && d.battery >= 0 ? qsTr("%1%").arg(Math.round(d.battery * 100)) : "";
        }
        if (root.kind === "microphone")
            return root.muted ? qsTranslate("Osd", "Off") : qsTr("On");
        return root.leveled && !root.muted ? qsTr("%1%").arg(Math.round(root.level * 100)) : "";
    }

    // The menu bar's capsule says it instead of the card (ADR-0074 amendment 3): what a key or a cable changed, while the bar of that
    // display can hold it (`barTakes`, which that bar sets). The charger or a headset is said there or not at all, and never in Calm
    // (`quiet`, set with it): nobody waits for it.
    property bool barTakes: false
    property bool quiet: false
    readonly property bool plugged: root.kind === "charge" || root.kind === "headset"
    readonly property bool forCapsule: root.plugged || ["volume", "brightness", "keyboard", "microphone"].indexOf(root.kind) >= 0
    readonly property bool capsuleShown: root.shown && root.forCapsule && root.barTakes
    readonly property bool cardShown: root.shown && !root.capsuleShown && !root.plugged

    // Changes before this are start-up noise (initial volume read), not user actions.
    property bool armed: false
    property bool kbdSeen: false
    // The machine's real backlights (the sysfs files) drive the OSD only in a real session. A development or nested session, and
    // the visual fixtures, run on the owner's machine: its backlight changing there is not what the session under test did, and
    // must not draw a card in a capture or a test. The IPC hooks and the brightness keys still show the OSD (brightnessStep).
    readonly property bool hardwareDrives: !Brightness.devSession && !VisualFixtures.active

    // When the last event was shown: the OSD window is built on an event while it does not exist and destroyed 30 s after the
    // card last hid (shell.qml, ADR-0056 amendment 2); the event that came while it was loading is shown once it exists.
    // Monotonic (ElapsedTimer), not the wall clock, which can step at login: -1 before the first event.
    property real lastEventMs: -1
    readonly property ElapsedTimer clock: ElapsedTimer {}

    function replay(): void {
        if (lastEventMs >= 0 && clock.elapsedMs() - lastEventMs <= Tokens.deferredRequestMaxAgeMs) {
            shown = true;
            hideTimer.restart();
        }
    }

    function showValue(osdKind: string, osdLevel: real, osdMuted: bool): void {
        // NaN or infinite levels (bad IPC input, sensor glitch) are ignored; the rest is clamped.
        if (!isFinite(osdLevel))
            return;
        showOn("", osdKind, osdLevel, osdMuted);
    }

    // The same on display `name` ("" for the active display), set before the card shows so it never shows elsewhere first.
    function showOn(name: string, osdKind: string, osdLevel: real, osdMuted: bool): void {
        if (!isFinite(osdLevel))
            return;
        output = name;
        kind = osdKind === "brightness" || osdKind === "keyboard" ? osdKind : "volume";
        level = Math.max(0, Math.min(root.full, osdLevel));
        muted = osdMuted;
        shown = true;
        lastEventMs = clock.elapsedMs();
        hideTimer.restart();
    }

    // A display's brightness, on that display (`name`; "" for the active display).
    function showBrightnessOf(name: string, osdLevel: real): void {
        showOn(name, "brightness", osdLevel, false);
    }

    // A place on the screen refused to the active window, which cannot be made that small (O12; docs/specs/tiling.md TL8): without a word
    // the key seemed dead (audit of 2026-12-25, A3-37).
    function showUnfit(app: string): void {
        if (app === "")
            return;
        kind = "unfit";
        label = app;
        level = 0;
        muted = false;
        output = "";
        shown = true;
        lastEventMs = clock.elapsedMs();
        hideTimer.restart();
    }

    // The layout changed (InputSource: only a real change of a keyboard that had another layout, so nothing with a single layout).
    function showInputSource(name: string): void {
        if (name === "")
            return;
        kind = "inputsource";
        label = name;
        level = 0;
        muted = false;
        output = "";
        shown = true;
        lastEventMs = clock.elapsedMs();
        hideTimer.restart();
    }

    // The microphone's key (O11): on or off, in words; the light of the key, where the computer has one, follows (Omarchy's command).
    function showMicrophone(): void {
        if (!Audio.sourceReady)
            return;
        kind = "microphone";
        level = 0;
        muted = Audio.sourceMuted;
        output = "";
        shown = true;
        lastEventMs = clock.elapsedMs();
        hideTimer.restart();
    }

    function microphoneKey(): void {
        if (!Audio.sourceReady) {
            console.info("osd: no microphone; its key does nothing");
            return;
        }
        root.microphoneAsked = Audio.keyStep("microphone");
        if (!root.microphoneAsked)
            showMicrophone();
    }
    property bool microphoneAsked: false

    // Show Desktop with Plateaus on: said, never a silent key (S1-15).
    Connections {
        target: Compositor

        function onShowDesktopRefused(): void {
            root.showNotice(qsTr("Not available with Plateaus"));
        }
    }

    // The trackpad, turned off or on by its key, Settings, Search or the last mouse going (Touchpad).
    Connections {
        target: Touchpad

        function onSaid(text: string): void {
            root.showNotice(text, "trackpad");
        }
    }

    // A page that went to another device, or why it did not (ContinuePage).
    Connections {
        target: ContinuePage

        function onSaid(text: string, symbol: string): void {
            root.showNotice(text, symbol);
        }
    }

    // A profile that starts or ends, chosen or by itself (Profiles); the windows sorted by work group (WorkGroups).
    Connections {
        target: Profiles

        function onSaid(text: string, symbol: string): void {
            root.showNotice(text, symbol);
        }
    }

    // A wireless display that went (WirelessDisplay).
    Connections {
        target: WirelessDisplay

        function onSaid(text: string, symbol: string): void {
            root.showNotice(text, symbol);
        }
    }

    Connections {
        target: WorkGroups

        function onSaid(text: string, symbol: string): void {
            root.showNotice(text, symbol);
        }
    }

    // `symbol`: what the words are about.
    property string noticeSymbol: "desktop"
    function showNotice(text: string, symbol = "desktop"): void {
        root.showInputSource(text);
        root.noticeSymbol = symbol;
        root.kind = "notice";
    }

    // The desktop's active layout was changed from the keys (docs/specs/tiling.md TL38): its name, on the display it changed on.
    function showLayout(screenName: string, name: string): void {
        if (name === "")
            return;
        kind = "layout";
        label = name;
        level = 0;
        muted = false;
        output = screenName;
        shown = true;
        lastEventMs = clock.elapsedMs();
        hideTimer.restart();

    }

    // The charger was plugged in ("charge"), or a headset or a speaker came ("headset", `name`).
    function showPlugged(what: string, name: string): void {
        if (root.quiet || !root.barTakes)
            return;
        root.kind = what;
        root.label = name;
        root.level = 0;
        root.muted = false;
        root.output = "";
        root.shown = true;
        root.lastEventMs = root.clock.elapsedMs();
        hideTimer.restart();
    }
    Connections {
        target: Battery

        function onOnBatteryChanged(): void {
            if (root.armed && Battery.present && !Battery.onBattery)
                root.showPlugged("charge", "");
        }
    }
    // The sound devices connected without a wire: one that was not there comes.
    readonly property var headsets: BluetoothState.devices.filter(d => d.connected && d.dev && String(d.dev.icon).startsWith("audio-"))
    property var headsetsKnown: []
    onHeadsetsChanged: {
        const came = root.headsets.find(d => root.headsetsKnown.indexOf(d.dev.address) < 0);
        root.headsetsKnown = root.headsets.map(d => d.dev.address);
        if (came && root.armed)
            root.showPlugged("headset", came.name);
    }

    function showVolume(): void {
        if (Audio.ready)
            showValue("volume", Audio.volume, Audio.muted);
    }

    // The backlight's level, on the built-in display (the active display when none is connected: an all-in-one's panel).
    function showBrightness(): void {
        if (Brightness.available)
            showBrightnessOf(BrightnessLogic.builtIn(Screens.names), Brightness.level);
    }

    function showKeyboard(): void {
        if (Brightness.kbdAvailable)
            showValue("keyboard", Brightness.kbdLevel, false);
    }

    function hide(): void {
        shown = false;
    }

    // Keyboard backlight keys (O8). A step is 1/16 of the range, sixteen steps from dark to full, but at least one device
    // step.
    function keyboardStep(direction: string): void {
        if (!Brightness.kbdAvailable) {
            console.info("osd: no keyboard backlight device; keyboard", direction, "ignored");
            return;
        }
        if (direction !== "up" && direction !== "down") {
            console.warn("osd: unknown keyboard command", direction);
            return;
        }
        const step = Math.max(1 / 16, 1 / Brightness.kbdMax);
        const target = Math.max(0, Math.min(1, Brightness.kbdLevel + (direction === "up" ? step : -step)));
        if (!Brightness.setKbdLevel(target))
            showKeyboard();
    }

    // Real volume change through wpctl (Audio.keyStep; refused in a dev session, nothing runs), then show.
    function volumeStep(direction: string): void {
        Audio.keyStep(direction);
        // Volume feedback (sound.volumeFeedback), once the keys rest (ADR-0047 B-5).
        Sounds.volumeKey(direction);
    }

    // The brightness keys act on the active display (ADR-0045 OC-4, BrightnessLogic.keyTarget): an external display that
    // answers DDC/CI steps by 5 points through Omarchy's command, the built-in panel (or a display that cannot be changed, which
    // leaves the keys to the built-in panel) through the backlight; the OSD shows that display's level on it.
    function brightnessStep(direction: string): void {
        if (direction !== "up" && direction !== "down") {
            console.warn("osd: unknown brightness command", direction);
            return;
        }
        // An active display that did not answer DDC/CI is asked again (the person asks for it); this key still goes where it went.
        Brightness.keyOn(Compositor.activeScreenName);
        const target = BrightnessLogic.keyTarget(Compositor.activeScreenName, Screens.names, Brightness.available, Brightness.ddc);
        if (target.kind === "ddc") {
            const level = Brightness.stepOutput(target.output, direction);
            if (level >= 0)
                showBrightnessOf(target.output, level);
            return;
        }
        if (target.kind !== "backlight") {
            console.info("osd: no backlight device and", Compositor.activeScreenName || "no display", "has no DDC/CI; brightness", direction, "ignored");
            return;
        }
        // In a dev session adjust() only logs; the OSD still shows the current level.
        if (!Brightness.adjust(direction === "up" ? 0.05 : -0.05))
            showBrightness();
    }

    Timer {
        id: hideTimer
        // Words nobody waited for take longer to read than a level.
        interval: root.kind === "unfit" || root.kind === "notice" || root.plugged ? Tokens.osdSentenceDelay : Tokens.osdHideDelay
        onTriggered: root.shown = false
    }

    Timer {
        id: arm
        interval: 1500
        onTriggered: root.armed = true
    }

    // wpctl returned; PipeWire reports the new state a moment later.
    Timer {
        id: settle
        interval: 120
        onTriggered: {
            if (!root.microphoneAsked) {
                root.showVolume();
                return;
            }
            root.microphoneAsked = false;
            root.showMicrophone();
            Quickshell.execDetached(["sh", "-c", "command -v omarchy-brightness-keyboard-mute >/dev/null && exec omarchy-brightness-keyboard-mute \"$1\"", "sh", Audio.sourceMuted ? "on" : "off"]);
        }
    }

    Connections {
        target: Audio

        function onKeyFinished(): void {
            settle.restart();
        }

        function onVolumeChanged(): void {
            if (root.armed)
                root.showVolume();
        }

        function onMutedChanged(): void {
            if (root.armed)
                root.showVolume();
        }

        // A new default output starts with its own volume: not a user change.
        function onLevelSinkChanged(): void {
            root.armed = false;
            arm.restart();
        }
    }

    Connections {
        target: Brightness

        function onValueChanged(): void {
            if (Brightness.loaded && root.armed && root.hardwareDrives)
                root.showBrightness();
        }

        // An external display's command answered: a card showing that display follows its level (the key showed the level
        // expected; the display may have stopped at 1 % or stepped by 1 % near the bottom, as Omarchy's command does).
        function onOutputLevelChanged(name: string): void {
            if (root.shown && root.kind === "brightness" && root.output === name && Brightness.outputAnswers(name))
                root.level = Brightness.outputLevel(name);
        }
    }

    Connections {
        target: Brightness

        // The first value is the initial read, not a user action.
        function onKbdValueChanged(): void {
            if (!root.kbdSeen)
                root.kbdSeen = true;
            else if (root.armed && root.hardwareDrives && Brightness.kbdAvailable)
                root.showKeyboard();
        }
    }

    Connections {
        target: InputSource

        function onLayoutChanged(name: string): void {
            if (root.armed)
                root.showInputSource(name);
        }
    }

    Connections {
        target: Compositor

        function onTilingNotice(notice: var): void {
            const window = Compositor.frontToplevel;
            if (notice.reason === "unfit" && window)
                root.showUnfit(Apps.nameFor(window.appId));
        }
    }

    Component.onCompleted: arm.start()

    IpcHandler {
        target: "osd"

        // Test hooks (dev session only, VisualFixtures.dev, SEC-04: no OSD spoofing by another process).
        // qs ipc call osd display <volume|brightness|keyboard> <0..1> <muted>
        function display(kind: string, level: real, muted: bool): void {
            if (VisualFixtures.dev)
                root.showValue(kind, level, muted);
        }

        // Test hook: a compositor layout event, "keyboard,Layout name" (the first one for a keyboard shows nothing, a different
        // layout after it shows the input source HUD).
        function layout(data: string): void {
            if (VisualFixtures.dev)
                InputSource.feed(data);
        }

        // Test hook: "shown|kind|label" (dev session only).
        function state(): string {
            return VisualFixtures.dev ? [root.shown, root.kind, root.label].join("|") : "";
        }

        function hide(): void {
            if (VisualFixtures.dev)
                root.hide();
        }
    }

    IpcHandler {
        target: "volume"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)

        function up(): void {
            root.volumeStep("up");
        }

        function down(): void {
            root.volumeStep("down");
        }

        function mute(): void {
            root.volumeStep("mute");
        }

        // The microphone's key: off or on.
        function microphone(): void {
            root.microphoneKey();
        }
    }

    IpcHandler {
        target: "brightness"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)

        function up(): void {
            root.brightnessStep("up");
        }

        function down(): void {
            root.brightnessStep("down");
        }
    }

    IpcHandler {
        target: "keyboard"
        // A key binding calls it: it answers the key in-process (platform/shortcuts, CIO-01).
        Component.onCompleted: Shortcuts.attach(this)

        function up(): void {
            root.keyboardStep("up");
        }

        function down(): void {
            root.keyboardStep("down");
        }
    }

    // Ctrl+Space and Ctrl+Alt+Space while an input method (Japanese, Chinese, Korean) is in use: the layouts, then the methods.
    IpcHandler {
        target: "input"
        Component.onCompleted: Shortcuts.attach(this)

        function previous(): void {
            InputSource.stepSource(-1);
        }

        function next(): void {
            InputSource.stepSource(1);
        }
    }
}
