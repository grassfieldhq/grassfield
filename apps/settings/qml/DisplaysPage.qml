pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Dialogs
import Grassfield.Ui
import "Displays.js" as Displays
import "System.js" as System

// Displays (docs/audits/settings-parity-2026-10-26.md § Displays): the band with each display's picture
// and name (a click chooses which one the groups set), the resolution choices (Larger Text … More Space), Brightness for a
// built-in panel, Refresh rate and Rotation, and Arrange… with several displays. The displays come from the state the shell
// publishes (ADR-0031: this app never talks to Hyprland). A change is a trial: the page writes the trial file, the shell applies
// it and takes it back after 15 seconds unless the sheet's Keep came first (Keep writes displays.conf, which the session reads
// at every start). Brightness goes through SystemService (`brightnessctl`, never in a dev session); an external display's
// over DDC/CI (ADR-0045 OC-4) is Omarchy's `omarchy-brightness-display-ddc`, shown only when the display answers it; its
// contrast and its input source (ADR-0079) are `grassfield-display-ddc`'s, each shown only when the display answers for it.
SettingsPage {
    id: root

    required property var backend
    required property var system
    // The settings store (ConfigStore): `displays.main`, the main display's choice (ADR-0044).
    required property var store

    // Main.qml opens the sheets and hands the answers back (keep, revert, arrange).
    signal keepRequested(int until)
    signal trialEnded
    signal arrangeRequested(var monitors)
    // Another input was chosen: Main.qml asks first (InputChangeSheet) and calls changeInput.
    signal inputChangeRequested(string output, string display, string code, string input)

    signal setupRequested(string id)

    title: qsTr("Displays")

    // The built-in panel of a computer with an accelerometer (the kernel's name for its reading; its number changes from one to another).
    readonly property bool canTurn: root.builtIn && root.hasSensor
    property bool hasSensor: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9].some(n => root.backend.readText("/sys/bus/iio/devices/iio:device" + n + "/in_accel_x_raw").exists === true)
    readonly property bool turnsAlone: root.store.value("displays.autoRotate") === true

    property bool answered: false
    // Displays.parseState of the shell's state file, or null.
    property var displayState: null
    // The display connected without wires, {phase, name}, as the shell says it; what is installed for one (cast-helper, doubletake).
    readonly property var wireless: root.displayState ? root.displayState.wireless : null
    property bool castInstalled: false
    property bool airplayInstalled: false
    // What is not installed can be: a package repository of this computer has it.
    property bool castOffered: false
    property bool airplayOffered: false
    // Why the shell did not open its panel, or end the connection ("": it did).
    property string wirelessProblem: ""
    property string selected: ""
    // The kept lines (displays.conf) when the trial was written, the trial's id and lines.
    property string trialId: ""
    property var trialLines: []
    // What the trial changes, shown as chosen until the display says so ({scale}, {hz}, {transform} or {arranged}).
    property var trialChange: null
    // Why the last change did not happen.
    property string notice: ""
    // Keep was taken (only while the shell says the trial is applied: the mode is on screen). The Backend holds it from there
    // (Backend.keepDisplayTrial): displays.conf is written once the shell says it kept it, never before (a Keep that comes too late,
    // after the shell's deadline, writes nothing), and also when this page is gone by then (another pane, the window closed).
    property bool keeping: false
    // A Keep the shell had not answered in time: its answer may still come (Backend.displayKeepSettled), and is said then.
    property string lateKeep: ""
    // The shell has applied the trial being shown: Keep can be taken (DisplayKeepSheet.canKeep).
    readonly property bool trialApplied: root.trialId !== "" && root.displayState !== null && root.displayState.trial !== null
        && root.displayState.trial.id === root.trialId && root.displayState.trial.state === "applied"

    readonly property var monitors: root.displayState ? root.displayState.monitors : []
    readonly property var monitor: root.monitors.find(m => m.name === root.selected) ?? root.monitors[0] ?? null
    readonly property var choices: root.monitor ? Displays.scaleChoices(root.monitor) : []
    readonly property var rates: root.monitor ? Displays.refreshRates(root.monitor) : []
    readonly property bool nameable: root.monitor !== null && Displays.keyOf(root.monitor, root.monitors) !== ""
    readonly property bool settable: root.nameable && root.trialId === ""
    // The backlight as last read. A drag in progress keeps its own value (as Sound's volume does): the reading taken meanwhile
    // would move the knob back under the pointer; the next one follows.
    property var backlight: null
    // The selected external display's brightness over DDC/CI ({output, level}), or null while it has not answered: no slider and
    // no message (nothing to say about a display that cannot be controlled). Read when the display is selected and after a drag, never
    // on the page's refresh (each read is i2c traffic to the display; DDC/CI has no change event).
    property var ddc: null
    // Its contrast ({output, level}) and its inputs ({output, current, codes}), or null while it has not answered for them: no
    // row. Asked once per selection, one after the other, and only of a display that answered for its brightness (one without
    // DDC/CI is not asked three times).
    property var ddcContrast: null
    property var ddcInput: null
    // How far this selection has asked: "", "contrast", then "input".
    property string ddcAsked: ""
    // The change of input that runs, {output, code}, shown as chosen until the display took it or refused it; null otherwise.
    property var pendingInput: null
    readonly property bool builtIn: root.monitor !== null && Displays.isBuiltIn(root.monitor)
    // The selected display's name: `monitor` is a new object at every reading of the state, its name changes only with the
    // selection (or a replug).
    readonly property string monitorName: root.monitor !== null ? root.monitor.name : ""
    // The Brightness row is shown: the built-in panel with a backlight, or an external display that answered.
    readonly property bool hasBrightness: root.monitor !== null
        && (root.builtIn ? root.backlight !== null : root.ddc !== null && root.ddc.output === root.monitor.name)

    // Ask the selected external display its level (the answer comes back tagged with its name).
    function readDdc(): void {
        const name = root.builtIn ? "" : root.monitorName;
        if (root.ddc !== null && root.ddc.output !== name)
            root.ddc = null;
        const argv = System.ddcBrightnessQuery(name);
        if (argv !== null)
            root.system.queryWithin(argv, "display.ddc@" + name, System.DDC_WAIT_MS);
    }

    // Ask the selected external display its contrast ("contrast") or its inputs ("input").
    function askDdc(what: string): void {
        const argv = System.ddcQuery(root.monitorName, what);
        if (argv !== null)
            root.system.queryWithin(argv, "display." + what + "@" + root.monitorName, System.DDC_WAIT_MS);
    }

    // An input of a display by its code: the names the display's own menu uses, from the standard's list of inputs (the VESA
    // Monitor Control Command Set, feature 60). A code outside that list, a maker's own, is shown as it is.
    function inputName(code: string): string {
        const n = parseInt(code, 16);
        if (n >= 0x01 && n <= 0x02)
            return qsTr("VGA %1").arg(n);
        if (n >= 0x03 && n <= 0x04)
            return qsTr("DVI %1").arg(n - 0x02);
        if (n >= 0x05 && n <= 0x06)
            return qsTr("Composite %1").arg(n - 0x04);
        if (n >= 0x07 && n <= 0x08)
            return qsTr("S-Video %1").arg(n - 0x06);
        if (n >= 0x09 && n <= 0x0B)
            return qsTr("Tuner %1").arg(n - 0x08);
        if (n >= 0x0C && n <= 0x0E)
            return qsTr("Component %1").arg(n - 0x0B);
        if (n >= 0x0F && n <= 0x10)
            return qsTr("DisplayPort %1").arg(n - 0x0E);
        if (n >= 0x11 && n <= 0x12)
            return qsTr("HDMI %1").arg(n - 0x10);
        return qsTr("Input %1").arg(code);
    }

    // InputChangeSheet's answer. A display that was unplugged or left for another one meanwhile is not touched.
    function changeInput(output: string, code: string): void {
        if (root.ddcInput === null || root.ddcInput.output !== output || root.monitorName !== output)
            return;
        if (root.pendingInput === null && root.system.act("input source", System.setDdcInput(output, code), "display.input.act"))
            root.pendingInput = {output: output, code: code};
    }

    onMonitorNameChanged: {
        root.ddcContrast = null;
        root.ddcInput = null;
        root.ddcAsked = "";
        root.readDdc();
    }

    // ---- the main display (ADR-0044) ----
    // The outputs as the shell identifies them: Hyprland's make, model and serial from the state the shell publishes (Qt's
    // screens have no serial under Wayland).
    readonly property var connected: root.monitors.map(m => ({name: m.name, make: m.make, model: m.model, serial: m.serial}))
    readonly property var mainEntries: root.store.value("displays.main")
    readonly property string mainName: DisplayRole.resolve(root.mainEntries, root.connected).name
    readonly property bool isMain: root.monitor !== null && root.monitor.name === root.mainName

    // Make the display `name` the main display of the connected set (Use as > Main display).
    function makeMain(name: string): void {
        const key = DisplayRole.keyOf(root.connected, name);
        if (key !== "" && name !== root.mainName)
            root.store.set("displays.main", DisplayRole.withMain(root.mainEntries, root.connected, key));
    }

    // "Use as" (several displays): every display offers Main display and Extended display, the main one too (the
    // owner's rc6 report: the main display's pop-up offered nothing else, so the role could not be moved from the display shown
    // first); then showing what another display shows, and Off (ADR-0081, which replaces ADR-0044 D-4). There is always
    // another lit display to do either with: the ones listed here are the lit ones.
    readonly property var useAsChoices: root.monitors.length > 1 ? [{id: "main", text: qsTr("Main display")}, {id: "extended", text: qsTr("Extended display")}]
        .concat(root.nameable ? root.monitors.filter(m => m.name !== root.monitorName && Displays.useLine(root.monitor, m, root.monitors) !== "")
                                    .map(m => ({id: "mirror:" + m.name, text: qsTr("Mirror of %1").arg(root.nameOf(m))})) : [])
        .concat(root.nameable ? [{id: "off", text: qsTr("Off")}] : []) : []
    readonly property string useAsValue: root.isMain ? "main" : "extended"

    // The selected display's new role: Main display makes it main; Extended display on the main display hands the role to
    // another one (DisplayRole.successor: the built-in panel, else the next display). A mirror and Off are trials, as every
    // change of the picture: taken back unless they are kept. Anything else changes nothing.
    function useAs(role: string): void {
        if (root.monitor === null || root.monitors.length < 2 || role === root.useAsValue)
            return;
        if (role === "off" || role.startsWith("mirror:")) {
            if (!root.settable)
                return;
            const source = role === "off" ? null : root.monitors.find(m => m.name === role.slice(7)) ?? null;
            if (role === "off" || source !== null)
                root.tryLines(root.linesFor([]).concat([Displays.useLine(root.monitor, source, root.monitors)]), {use: role});
            return;
        }
        if (role === "main") {
            root.makeMain(root.monitor.name);
        } else if (role === "extended") {
            const i = DisplayRole.identities(root.connected).indexOf(DisplayRole.successor(root.connected, DisplayRole.keyOf(root.connected, root.monitor.name)));
            if (i >= 0)
                root.makeMain(root.connected[i].name);
        }
    }

    // The displays that are off or mirrors: no state describes them, the kept lines do (or the trial's, while it runs).
    property var unused: []
    // The kept lines, or the trial's while one runs (the colour profile of each display is read there).
    property var kept: []

    function nameOf(m: var): string {
        return Displays.nameFor(m, root.monitors, qsTr("Built-in Display"), qsTr("%1 (%2)", "a display's model (its connector)"));
    }

    // The name of a display a line gives: as the header has it while the display is lit, else what its key says.
    function nameOfKey(key: string): string {
        const m = root.monitors.find(o => Displays.useKeyOf(o, root.monitors) === key);
        return m ? root.nameOf(m) : Displays.labelOfKey(key) || qsTr("Built-in Display");
    }

    // Used again, as a display of its own: a trial too.
    function useAgain(line: string): void {
        if (root.trialId === "")
            root.tryAll(root.backend.displaysConf().filter(l => l !== line), {use: "again"});
    }

    function refresh(): void {
        root.kept = root.trialId !== "" ? root.trialLines : root.backend.displaysConf();
        const unused = Displays.unusedOf(root.kept);
        if (JSON.stringify(unused) !== JSON.stringify(root.unused))
            root.unused = unused;
        // By the whole paths, as the shell runs them.
        root.castInstalled = typeof root.backend.programExists === "function" && root.backend.programExists("/usr/bin/cast-helper");
        root.airplayInstalled = root.castInstalled && root.backend.programExists("/usr/bin/doubletake");
        const path = root.backend.displaysStateFile;
        const r = path !== "" ? root.backend.readText(path) : {ok: false};
        root.displayState = r.ok ? Displays.parseState(r.text) : null;
        if (!brightness.busy)
            root.backlight = root.displayState ? root.displayState.backlight : null;
        root.answered = true;
        // The shell took the trial back (its deadline, or Revert): the sheet goes.
        const t = root.displayState ? root.displayState.trial : null;
        if (!root.keeping && root.trialId !== "" && t && t.id === root.trialId && t.state === "reverted")
            root.endTrial();
    }

    function endTrial(): void {
        root.trialId = "";
        root.trialChange = null;
        root.keeping = false;
        applied.stop();
        root.trialEnded();
    }

    // Try new lines for some displays (the others keep their kept lines).
    function tryLines(fresh: var, change: var): void {
        root.notice = "";
        if (fresh.some(l => l === ""))
            return;
        root.tryAll(Displays.mergeLines(root.backend.displaysConf(), fresh, root.monitors), change);
    }

    // Try `lines` as the whole of the kept choices.
    function tryAll(lines: var, change: var): void {
        root.notice = "";
        root.lateKeep = "";
        const id = Displays.trialId(Math.random);
        const until = Math.floor(Date.now() / 1000) + Tokens.settingsDisplayTrialSeconds;
        const error = root.backend.writeDisplayTrial(id, until, lines);
        if (error !== "") {
            root.notice = qsTr("The change could not be tried: %1").arg(error);
            return;
        }
        root.trialId = id;
        root.trialLines = lines;
        root.trialChange = change;
        applied.restart();
        root.keepRequested(until);
        root.refresh();
    }

    // The lines of `changes` ([{monitor, change}]), then those of every other connected display, as it is now: only what was asked
    // changes. A display without a line of its own is placed by Hyprland, to the right of those that have one: changing one display's
    // resolution sent the other to its other side (audit 2, A2a-15). A display that cannot be named has no line.
    function linesFor(changes: var): var {
        const out = changes.map(c => Displays.lineFor(c.monitor, c.change, root.monitors));
        for (const m of root.monitors) {
            if (!changes.some(c => c.monitor.name === m.name) && Displays.keyOf(m, root.monitors) !== "")
                out.push(Displays.lineFor(m, {}, root.monitors));
        }
        return out;
    }

    function tryChange(change: var): void {
        if (!root.settable)
            return;
        const changes = [{monitor: root.monitor, change: change}];
        // A new scale or rotation changes the display's size: the displays beside it move with its edge in the same trial, or
        // one would end up under it or apart from it (Displays.resized).
        if (change.scale !== undefined || change.transform !== undefined) {
            const at = Displays.resized(root.monitors, root.monitor.name, change);
            for (const m of root.monitors) {
                const p = at[m.name];
                // A display that cannot be named has no line: it stays where the compositor puts it.
                if (m.name !== root.monitor.name && p && (p.x !== Math.round(m.x) || p.y !== Math.round(m.y)) && Displays.keyOf(m, root.monitors) !== "")
                    changes.push({monitor: m, change: {x: p.x, y: p.y}});
            }
        }
        root.tryLines(root.linesFor(changes), change);
    }

    // DisplayKeepSheet's answers. Keep is taken only while the shell says the trial is applied: a Keep pressed before the
    // mode is on screen (Return twice) is not held for later, it is refused (the sheet stays open and says so). A second Keep
    // changes nothing. Returns whether it was taken.
    function keep(): bool {
        if (!root.trialApplied || root.keeping)
            return false;
        const error = root.backend.keepDisplayTrial(root.trialId, root.trialLines, Tokens.settingsDisplayAppliedMs);
        if (error !== "") {
            root.notice = qsTr("The display settings could not be saved for the next login: %1").arg(error);
            return false;
        }
        root.keeping = true;
        return true;
    }

    // The Backend's answer to Keep: the shell kept the trial (displays.conf written, or why not), took it back first (its
    // deadline: nothing written), or did not answer (nothing written).
    function settleKeep(id: string, state: string, error: string): void {
        // The late answer (audit 2, A2a-16): the page then says what the screen shows.
        if (id === root.lateKeep && id !== "") {
            root.lateKeep = "";
            root.notice = state === "kept" ? (error !== "" ? qsTr("The display settings could not be saved for the next login: %1").arg(error) : "")
                : qsTr("The display settings were taken back before they were kept.");
            root.refresh();
            return;
        }
        if (!root.keeping || id !== root.trialId)
            return;
        if (state === "kept") {
            if (error !== "")
                root.notice = qsTr("The display settings could not be saved for the next login: %1").arg(error);
        } else if (state === "reverted") {
            root.notice = qsTr("The display settings were taken back before they were kept.");
        } else {
            root.lateKeep = id;
            root.notice = qsTr("The Grassfield shell has not answered yet: the display settings are kept as soon as it does.");
        }
        root.endTrial();
        root.refresh();
    }

    function revert(): void {
        if (root.trialId === "")
            return;
        root.backend.markDisplayTrial("revert", root.trialId);
        root.endTrial();
        root.refresh();
    }

    // The display's colour profile: a copy of the file chosen, then a trial as any other change.
    readonly property string profile: root.trialChange && root.trialChange.icc !== undefined ? root.trialChange.icc
        : root.monitor && root.kept ? Displays.iccOf(root.monitor, root.kept, root.monitors) : ""

    function setProfile(file: string): void {
        if (!root.settable || root.trialId !== "")
            return;
        const copy = root.backend.installColorProfile(file);
        if (copy.path === "") {
            root.notice = qsTr("“%1” was not used: %2.").arg(file.split("/").pop()).arg(copy.error);
            return;
        }
        root.tryLines(root.linesFor([]).concat([Displays.iccLine(root.monitor, copy.path, root.monitors)]), {icc: copy.path});
    }

    function removeProfile(): void {
        if (!root.settable || root.trialId !== "")
            return;
        root.tryAll(Displays.withoutIcc(root.monitor, Displays.mergeLines(root.backend.displaysConf(), root.linesFor([]), root.monitors), root.monitors), {icc: ""});
    }

    // ArrangeSheet's answer: [{name, x, y}] for the displays that moved.
    function arrange(positions: var): void {
        if (root.trialId !== "")
            return;
        const changes = [];
        for (const p of positions) {
            const m = root.monitors.find(x => x.name === p.name);
            // A display the sheet moved that is not there any more: nothing is tried (as before, an empty line).
            if (!m) {
                root.tryLines([""], {arranged: true});
                return;
            }
            changes.push({monitor: m, change: {x: p.x, y: p.y}});
        }
        root.tryLines(root.linesFor(changes), {arranged: true});
    }

    Connections {
        target: root.backend

        function onFileChanged(path: string): void {
            if (path === root.backend.displaysStateFile)
                root.refresh();
        }

        function onDisplayKeepSettled(id: string, state: string, error: string): void {
            root.settleKeep(id, state, error);
        }

        // The DDC/CI level of the display named in the tag; a display that did not answer has none. A drag in progress keeps
        // its own value.
        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "display.input.act") {
                // Nothing is read again: the display may not answer here any more.
                const taken = root.pendingInput;
                if (ok && taken !== null && root.ddcInput !== null && root.ddcInput.output === taken.output)
                    root.ddcInput = Object.assign({}, root.ddcInput, {current: taken.code});
                root.pendingInput = null;
                return;
            }
            const at = tag.indexOf("@");
            const name = tag.slice(at + 1);
            if (at < 0 || root.builtIn || root.monitorName !== name)
                return;
            switch (tag.slice(0, at)) {
            case "display.ddc":
                if (brightness.busy)
                    return;
                const level = ok ? System.parseDdcLevel(output) : -1;
                root.ddc = level >= 0 ? {output: name, level: level} : null;
                if (root.ddc !== null && root.ddcAsked === "") {
                    root.ddcAsked = "contrast";
                    root.askDdc("contrast");
                }
                return;
            case "display.contrast":
                if (contrast.busy)
                    return;
                const set = ok ? System.parseDdcLevel(output) : -1;
                root.ddcContrast = set >= 0 ? {output: name, level: set} : null;
                if (root.ddcAsked === "contrast") {
                    root.ddcAsked = "input";
                    root.askDdc("input");
                }
                return;
            case "display.input":
                const inputs = ok ? System.parseDdcInputs(output) : null;
                root.ddcInput = inputs !== null ? {output: name, current: inputs.current, codes: inputs.codes} : null;
            }
        }
    }

    // A drag on an external display ended (its last write answered): read the level the display took (the command keeps it
    // within 1..100).
    Connections {
        target: brightness

        function onBusyChanged(): void {
            if (!brightness.busy && !root.builtIn)
                root.readDdc();
        }
    }

    // The same for its contrast.
    Connections {
        target: contrast

        function onBusyChanged(): void {
            if (!contrast.busy && !root.builtIn)
                root.askDdc("contrast");
        }
    }

    Timer {
        interval: Tokens.settingsSystemRefreshMs
        // Only while the person is in the window: nothing is asked behind another one, and once when they come back (ActiveAgain).
        running: root.Window.active
        repeat: true
        onTriggered: root.refresh()
    }

    // The shell says it applied the trial within this long, or the change did not happen (no shell, or a shell without ADR-0031).
    Timer {
        id: applied
        interval: Tokens.settingsDisplayAppliedMs
        onTriggered: {
            const t = root.displayState ? root.displayState.trial : null;
            if (root.trialId !== "" && !(t && t.id === root.trialId)) {
                root.backend.markDisplayTrial("revert", root.trialId);
                root.endTrial();
                root.notice = qsTr("The change was not applied: the Grassfield shell did not answer.");
            }
        }
    }

    ActiveAgain {
        onReturned: root.refresh()
    }

    Component.onCompleted: {
        if (root.backend.displaysStateFile !== "")
            root.backend.watch(root.backend.displaysStateFile);
        root.refresh();
        root.readNightLight();
        root.readOffers();
    }

    // What pacman -S would take for the name, taking nothing (-p). Grassfield's own package for Google Cast, by its name.
    function readOffers(): void {
        const asks = ["pacman", "-Spdd", "--noconfirm", "--print-format", "%n"];
        if (!root.castInstalled)
            root.system.query(asks.concat(["grassfield-cast-helper"]), "display.offered.cast");
        if (!root.airplayInstalled)
            root.system.query(asks.concat(["doubletake"]), "display.offered.airplay");
    }

    // "on" or "off", "" while the helper or hyprsunset is not there (no row then).
    property string nightLight: ""

    function readNightLight(): void {
        if (typeof root.backend.hasCommand === "function" && root.backend.hasCommand("grassfield-nightshift") && root.backend.hasCommand("hyprsunset"))
            root.system.query(["grassfield-nightshift", "status"], "nightlight.state");
    }

    Connections {
        target: root.backend
        ignoreUnknownSignals: true

        function onFinished(tag: string, ok: bool, output: string): void {
            const state = output.trim();
            if (tag === "display.wireless")
                root.wirelessProblem = ok && state === "ok" ? "" : qsTr("Grassfield did not answer. Try again in a moment.");
            else if (tag === "display.offered.cast")
                root.castOffered = ok;
            else if (tag === "display.offered.airplay")
                root.airplayOffered = ok;
            else if (tag === "nightlight.state")
                root.nightLight = ok && (state === "on" || state === "off") ? state : "";
            else if (tag === "nightlight.act")
                root.readNightLight();
        }
    }

    DisplayHeader {
        id: header
        visible: root.monitors.length > 0
        monitors: root.monitors
        selected: root.monitor ? root.monitor.name : ""
        mainName: root.mainName
        paneWidth: root.width
        onPicked: name => root.selected = name
    }

    SettingsGroup {
        visible: root.answered && root.monitors.length === 0
        footnote: qsTr("Display settings are not available: the Grassfield shell has not described the displays.")
    }

    // With several displays, "Use as" is the first of the selected display's settings. The main display holds the
    // Dock, the desktop icons and the notifications (ADR-0044). Applied at once (no trial: nothing about the picture changes).
    SettingsGroup {
        visible: root.monitor !== null && root.useAsChoices.length > 0

        SettingsRow {
            title: qsTr("Use as")
            subtitle: root.isMain ? qsTr("Holds the Dock, the desktop icons and the notifications.") : ""

            ComboBox {
                inline: true
                accessibleName: qsTr("Use as")
                model: root.useAsChoices
                value: root.trialChange && root.trialChange.use !== undefined ? root.trialChange.use : root.useAsValue
                onPicked: id => root.useAs(id)
            }
        }
    }

    // The displays that are off or show another one's picture. The way back is here, whether they are connected now or not.
    SettingsGroup {
        objectName: "unusedDisplays"
        visible: root.unused.length > 0
        caption: qsTr("Off or mirrored")
        footnote: qsTr("A display that is off comes on by itself when no other one is lit.")

        Repeater {
            model: root.unused

            delegate: SettingsRow {
                id: unusedRow
                required property var modelData
                title: root.nameOfKey(unusedRow.modelData.key)
                subtitle: unusedRow.modelData.source === "" ? qsTr("Off") : qsTr("Mirror of %1").arg(root.nameOfKey(unusedRow.modelData.source))

                Button {
                    anchors.verticalCenter: parent.verticalCenter
                    push: true
                    enabled: root.trialId === ""
                    text: qsTr("Use as a Display")
                    Accessible.name: qsTr("Use %1 as a display").arg(unusedRow.title)
                    onClicked: root.useAgain(unusedRow.modelData.line)
                }
            }
        }
    }

    SettingsGroup {
        visible: root.monitor !== null && root.choices.length > 1

        ResolutionChoices {
            choices: root.choices
            current: root.monitor ? Displays.currentChoice(root.choices, root.monitor.scale) : -1
            pending: root.trialChange && root.trialChange.scale !== undefined ? Displays.currentChoice(root.choices, root.trialChange.scale) : -1
            settable: root.settable
            onChosen: index => {
                if (index !== Displays.currentChoice(root.choices, root.monitor.scale))
                    root.tryChange({scale: root.choices[index].scale});
            }
        }
    }

    // The same row for the built-in panel (its backlight) and for an external display that answers DDC/CI (one command at a
    // time: a DDC write takes 50 to 200 ms; the last value of a drag is sent).
    SettingsGroup {
        visible: root.hasBrightness

        LevelRow {
            id: brightness
            system: root.system
            title: qsTr("Brightness")
            lowGlyph: "sun"
            highGlyph: "sun"
            lowGlyphSize: Tokens.settingsSliderRowSmallGlyphSize
            value: root.builtIn ? (root.backlight ? root.backlight.level : 0) : (root.ddc ? root.ddc.level : 0)
            what: "brightness"
            tag: "display.brightness"
            oneAtATime: !root.builtIn
            command: v => root.builtIn ? System.setBrightness(root.backlight ? root.backlight.device : "", v)
                : System.setDdcBrightness(root.ddc ? root.ddc.output : "", v)
        }

        LevelRow {
            id: contrast
            visible: root.ddcContrast !== null
            system: root.system
            title: qsTr("Contrast")
            lowGlyph: "contrast"
            highGlyph: "contrast"
            lowGlyphSize: Tokens.settingsSliderRowSmallGlyphSize
            value: root.ddcContrast ? root.ddcContrast.level : 0
            what: "contrast"
            tag: "display.contrast"
            oneAtATime: true
            command: v => System.setDdcContrast(root.ddcContrast ? root.ddcContrast.output : "", v)
        }

        // The inputs the display lists. Choosing one asks first: the picture leaves the screen (InputChangeSheet).
        SettingsRow {
            visible: root.ddcInput !== null
            title: qsTr("Input source")

            ComboBox {
                inline: true
                enabled: root.pendingInput === null
                accessibleName: qsTr("Input source")
                model: root.ddcInput ? root.ddcInput.codes.map(c => ({id: c, text: root.inputName(c)})) : []
                value: root.ddcInput === null ? "" : root.pendingInput !== null && root.pendingInput.output === root.ddcInput.output ? root.pendingInput.code
                    : root.ddcInput.current
                onPicked: id => {
                    if (id !== root.ddcInput.current)
                        root.inputChangeRequested(root.ddcInput.output, header.nameOf(root.monitor), id, root.inputName(id));
                }
            }
        }
    }

    SettingsGroup {
        visible: root.monitor !== null
        footnote: root.monitor !== null && !root.nameable ? qsTr("Grassfield can’t recognise this display the next time, so its settings aren’t kept.") : root.notice

        SettingsRow {
            place: "refresh"
            visible: root.rates.length > 1
            title: qsTr("Refresh rate")

            ComboBox {
                inline: true
                enabled: root.settable
                accessibleName: qsTr("Refresh rate")
                model: root.rates.map(hz => ({id: hz.toFixed(2), text: Displays.hzLabel(hz)}))
                value: root.trialChange && root.trialChange.hz !== undefined ? root.trialChange.hz.toFixed(2)
                    : root.monitor ? (root.rates.find(hz => Math.abs(hz - root.monitor.refreshRate) < 0.05) ?? root.monitor.refreshRate).toFixed(2) : ""
                onPicked: id => root.tryChange({hz: parseFloat(id)})
            }
        }

        SettingsRow {
            place: "rotation"
            title: qsTr("Rotation")

            ComboBox {
                inline: true
                enabled: root.settable && !(root.canTurn && root.turnsAlone)
                accessibleName: qsTr("Rotation")
                model: [{id: "0", text: qsTr("Standard")}, {id: "1", text: qsTr("90°")}, {id: "2", text: qsTr("180°")}, {id: "3", text: qsTr("270°")}]
                value: String(root.trialChange && root.trialChange.transform !== undefined ? root.trialChange.transform : root.monitor ? root.monitor.transform : 0)
                onPicked: id => root.tryChange({transform: parseInt(id, 10)})
            }
        }

        // Only where a sensor says how the computer is held (a 2-in-1): the shell turns the picture (shell/platform/PanelRotation.qml).
        SettingsRow {
            visible: root.canTurn
            title: qsTr("Turn the picture with the computer")
            subtitle: root.turnsAlone ? qsTr("Quick Settings has Rotation Lock, which keeps the picture as it is.")
                : qsTr("For a computer that is also held as a tablet. Nothing turns while another display is connected.")

            Toggle {
                accessibleName: qsTr("Turn the picture with the computer")
                checked: root.turnsAlone
                onToggled: c => {
                    if (c && !root.backend.hasCommand("monitor-sensor"))
                        root.setupRequested("rotation-setup");
                    else
                        root.store.set("displays.autoRotate", c);
                }
            }
        }
    }

    // The colours a display really has, measured by its maker or by a probe (Hyprland applies the profile to all that is drawn).
    SettingsGroup {
        visible: root.monitor !== null && root.nameable
        footnote: qsTr("For exact colours, with the file the maker of the display or a measuring probe gave you. HDR has no setting here yet.")

        SettingsRow {
            place: "color-profile"
            title: qsTr("Colour profile")
            subtitle: root.profile === "" ? qsTr("None: the display’s own colours") : root.profile.split("/").pop()

            Button {
                visible: root.profile !== ""
                push: true
                enabled: root.settable
                text: qsTr("Remove")
                Accessible.name: qsTr("Remove the colour profile")
                onClicked: root.removeProfile()
            }
            Button {
                push: true
                enabled: root.settable
                text: qsTr("Choose a File…")
                Accessible.name: qsTr("Choose a colour profile")
                onClicked: profiles.open()
            }
        }
    }

    FileDialog {
        id: profiles
        title: qsTr("Choose a colour profile")
        nameFilters: [qsTr("Colour profiles (*.icc *.icm)")]
        onAccepted: root.setProfile(System.localPath(profiles.selectedFile))
    }

    // A display connected without wires (docs/specs/wireless-display.md; ADR-0118): the shell has the list of the televisions and does the
    // work; here it is installed, opened and ended. The name is the television's own word: plain text (SettingsRow).
    SettingsGroup {
        objectName: "wireless"
        visible: root.displayState !== null
        footnote: qsTr("The picture arrives a moment late: right for a film or slides, not for a game. It goes over your network to the television you choose, with all the sound of this computer, calls included, when it speaks Google Cast.")

        SettingsRow {
            place: "wireless"
            title: qsTr("Wireless display")
            subtitle: root.wirelessProblem !== "" ? root.wirelessProblem : root.wireless === null ? (root.castInstalled ? qsTr("Not connected")
                    : root.castOffered ? qsTr("Shows this computer’s picture on a television. It needs one more piece of software.")
                    : qsTr("Shows this computer’s picture on a television. It needs one more piece of software, cast-helper, which cannot be installed from here yet."))
                : root.wireless.phase === "on" ? qsTr("Connected to “%1”").arg(root.wireless.name)
                : root.wireless.phase === "ending" ? qsTr("Disconnecting from “%1”…").arg(root.wireless.name) : qsTr("Connecting to “%1”…").arg(root.wireless.name)

            Button {
                objectName: "wirelessAct"
                visible: root.wireless !== null || root.castInstalled || root.castOffered
                push: true
                enabled: root.wireless === null || root.wireless.phase !== "ending"
                text: root.wireless !== null ? qsTr("Disconnect") : root.castInstalled ? qsTr("Connect…") : qsTr("Install…")
                Accessible.name: root.wireless !== null ? qsTr("Disconnect the wireless display") : root.castInstalled ? qsTr("Connect a wireless display") : qsTr("Install what a wireless display needs")
                onClicked: {
                    root.wirelessProblem = "";
                    if (root.wireless === null && !root.castInstalled)
                        root.setupRequested("wireless-setup");
                    else
                        root.backend.askShellForWirelessDisplay(root.wireless === null, "display.wireless");
                }
            }
        }

        SettingsRow {
            visible: root.castInstalled && !root.airplayInstalled && root.airplayOffered
            title: qsTr("Televisions without Google Cast")
            subtitle: qsTr("Some of them can show this computer’s picture too, with one more piece of software.")

            Button {
                objectName: "airplayInstall"
                push: true
                text: qsTr("Install…")
                Accessible.name: qsTr("Install what televisions without Google Cast need")
                onClicked: root.setupRequested("airplay-setup")
            }
        }
    }

    // Night Light, Quick Settings' switch (packaging/bin/grassfield-nightshift, hyprsunset behind it): only when both are installed.
    SettingsGroup {
        objectName: "nightLight"
        visible: root.nightLight !== ""

        SettingsRow {
            place: "night"
            title: qsTr("Night Light")
            subtitle: qsTr("Warmer colours, easier on the eyes in the evening.")
            symbol: "lightbulb"

            Toggle {
                accessibleName: qsTr("Night Light")
                enabled: !root.system.busy("nightlight.act")
                checked: root.nightLight === "on"
                onToggled: c => root.system.act("night light", ["grassfield-nightshift", c ? "on" : "off"], "nightlight.act")
            }
        }
    }

    ErrorNote {
        system: root.system
        tag: "nightlight.act"
        what: qsTr("Night Light could not be switched")
    }

    // The push buttons under the groups, right-aligned (Advanced…).
    Item {
        visible: root.monitors.length > 1
        width: parent ? parent.width : implicitWidth
        height: Tokens.settingsPushRowGap - Tokens.settingsGroupGap + arrangeButton.height

        Button {
            id: arrangeButton
            push: true
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            enabled: root.trialId === ""
            text: qsTr("Arrange…")
            onClicked: root.arrangeRequested(root.monitors)
        }
    }

    ErrorNote {
        system: root.system
        tag: "display.brightness"
        what: qsTr("The brightness could not be changed")
    }

    ErrorNote {
        system: root.system
        tag: "display.input.act"
    }

    DevNote {
        system: root.system
    }
}
