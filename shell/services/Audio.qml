pragma ComponentBehavior: Bound
pragma Singleton
import QtQuick
import Quickshell
import qs.lib
import Quickshell.Io
import Quickshell.Services.Pipewire
import "AudioRoutingLogic.js" as Routing

// Default output (PipeWire through Quickshell). volume is 0..1 on the cubic scale of wpctl, pavucontrol and the volume
// keys: Quickshell's PwNodeAudio.volume already speaks it (measured nested 2026-10-24: raw channelVolumes 0.007994,
// `wpctl get-volume` 0.20, PwNodeAudio.volume 0.20), so the shell reads and writes it as is (tests/shell/cc_sliders_ipc.sh).
Singleton {
    id: root

    // The output the sound goes to: the one the lists mark and the person chooses.
    readonly property var sink: sinkOverride !== null ? sinkOverride : Pipewire.defaultAudioSink
    // The output whose volume is the loudness: the same one, but behind a processing output (Omarchy's speaker tuning on some
    // laptops, EasyEffects) the device it feeds. The processing output's own volume changes the sound's character, not the
    // loudness: the level moved while the speakers did little (S1-22). feedsName: resolveLevelSink.
    readonly property var levelSink: {
        if (sinkOverride !== null || root.feedsName === "")
            return root.sink;
        const fed = root.sinks.find(n => n.name === root.feedsName);
        return fed !== undefined ? fed : root.sink;
    }
    property string feedsName: ""
    // How far the volume goes: 1, or 1.5 with Settings > Sound > Allow more than 100% (sound.above100).
    readonly property real maxVolume: Settings.soundAbove100 ? Routing.LOUDER_MAX : 1
    // Visual-test fixture (GRASSFIELD_DEV and GRASSFIELD_VISUAL_FIXTURES): an output at 50 percent, not muted.
    readonly property bool ready: VisualFixtures.active || (levelSink !== null && levelSink.audio !== null)
    // The real output on the shown scale (0 without one), whatever the fixtures say: what `wpctl get-volume` prints.
    readonly property bool deviceReady: levelSink !== null && levelSink.audio !== null
    readonly property real deviceVolume: levelSink !== null && levelSink.audio !== null ? levelSink.audio.volume : 0
    readonly property real volume: VisualFixtures.active ? 0.5 : deviceVolume
    readonly property bool muted: VisualFixtures.active ? false : (ready ? levelSink.audio.muted : false)
    readonly property string iconName: !ready || muted || volume <= 0 ? "volume-mute"
        : volume < 0.34 ? "volume-1"
        : volume < 0.67 ? "volume-2"
        : "volume-3"

    // Output devices (not streams).
    readonly property var sinks: {
        const out = [];
        const all = Pipewire.nodes ? Pipewire.nodes.values : [];
        for (let i = 0; i < all.length; i++) {
            if (all[i].isSink && !all[i].isStream && all[i].audio)
                out.push(all[i]);
        }
        return out;
    }

    // Input devices (microphones, not monitors or streams).
    readonly property var sources: {
        const out = [];
        const all = Pipewire.nodes ? Pipewire.nodes.values : [];
        for (let i = 0; i < all.length; i++) {
            if (!all[i].isSink && !all[i].isStream && all[i].audio && !all[i].name.endsWith(".monitor"))
                out.push(all[i]);
        }
        return out;
    }
    readonly property var source: Pipewire.defaultAudioSource
    // The microphone in use: whether there is one, and whether it is off (the key that carries a crossed microphone).
    readonly property bool sourceReady: source !== null && source.audio !== null
    readonly property bool sourceMuted: sourceReady && source.audio.muted

    // GRASSFIELD_DEV: a nested session runs on the owner's machine, so NOTHING here may change the real audio
    // (volume, mute, default output or input, key steps). Every write to the backend goes through
    // backendWrite(), the single exit: in a dev session it logs, signals devSuppressed and returns false
    // before any backend object is touched (no exception path, whatever `ready` is). backendWrites counts the
    // writes that were really made (tests/shell/audio_dev_guard.sh proves it stays 0 in dev).
    readonly property bool devSession: Mode.dev
    property int backendWrites: 0
    signal devSuppressed(string what)

    // Test hook: a stand-in for the default sink (an object with audio.volume and audio.muted). Never set in the shell.
    property var sinkOverride: null

    function backendWrite(what: string, write: var): bool {
        if (devSession) {
            console.info("dev guard: audio " + what + " suppressed");
            devSuppressed(what);
            return false;
        }
        backendWrites++;
        write();
        return true;
    }

    // Returns true when the backend was written (false: refused by the dev guard). A level chosen above 0 gives a muted output its
    // sound back (`unmute` false: only the level): a muted volume went up unseen, and the sound came back louder than it left (S1-21).
    function setVolume(value: real, unmute = true): bool {
        return backendWrite("volume", () => {
            if (!ready || VisualFixtures.active)
                return;
            // Never above maxVolume nor below 0 (a scroll past either end, like the volume keys' `-l`).
            levelSink.audio.volume = Math.max(0, Math.min(root.maxVolume, value));
            if (unmute && value > 0 && levelSink.audio.muted)
                levelSink.audio.muted = false;
        });
    }

    function selectSource(node: var): void {
        backendWrite("input device", () => {
            Pipewire.preferredDefaultAudioSource = node;
        });
    }

    // Up gives the sound back, down leaves a muted output silent.
    function adjust(delta: real): bool {
        return setVolume(volume + delta, delta > 0);
    }

    function toggleMute(): bool {
        return backendWrite("mute", () => {
            if (ready && !VisualFixtures.active)
                levelSink.audio.muted = !levelSink.audio.muted;
        });
    }

    // Volume keys (volume up|down|mute|microphone IPC): wpctl on the output whose level counts, 5 percent steps, never above maxVolume; up
    // gives a muted output its sound back, `microphone` turns the default source off or on (Routing.keyCommands).
    function keyStep(direction: string): bool {
        const node = root.levelSink !== root.sink ? String(root.levelSink.id) : "@DEFAULT_AUDIO_SINK@";
        const steps = Routing.keyCommands(direction, node, root.maxVolume, root.muted || keyProcess.waiting.some(a => a[0] === "set-mute" && a[1] === node));
        if (steps.length === 0) {
            console.warn("audio: unknown volume command", direction);
            return false;
        }
        return backendWrite("key " + direction, () => {
            // Starting a process that still runs does nothing: a key pressed meanwhile waits its turn (a held key repeats
            // faster than wpctl ends). Bounded: past 16 waiting steps the oldest ones are enough.
            if (keyProcess.waiting.length < 16)
                keyProcess.waiting = keyProcess.waiting.concat(steps);
            if (!keyProcess.running)
                keyProcess.next();
        });
    }

    signal keyFinished

    Process {
        id: keyProcess
        // wpctl argument lists asked while a run was going, the first one started when that one is gone.
        property var waiting: []

        function next(): void {
            if (keyProcess.waiting.length === 0)
                return;
            const args = keyProcess.waiting[0];
            keyProcess.waiting = keyProcess.waiting.slice(1);
            keyProcess.command = ["wpctl"].concat(args);
            keyProcess.running = true;
        }

        onRunningChanged: {
            if (running)
                return;
            root.keyFinished();
            keyProcess.next();
        }
    }

    // The device a processing output feeds (feedsName): Omarchy's own tool follows its links down to it. Asked when the output
    // changes and, while it is a processing one, when a node comes or goes (its links are made once something plays); without the
    // tool, or when nothing is behind it, the volume stays on the output itself.
    readonly property string sinkName: root.sinkOverride === null && Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.name : ""
    onSinkNameChanged: {
        root.feedsName = "";
        root.resolveLevelSink();
    }
    readonly property int nodeCount: Pipewire.nodes ? Pipewire.nodes.values.length : 0
    onNodeCountChanged: root.resolveLevelSink()
    function resolveLevelSink(): void {
        if (Routing.processing(root.sinkName))
            feedsAsk.restart();
        else
            feedsAsk.stop();
    }
    Timer {
        id: feedsAsk
        interval: 400
        onTriggered: {
            if (feedsProcess.running) {
                feedsAsk.restart();
                return;
            }
            feedsProcess.asked = root.sinkName;
            feedsProcess.command = ["omarchy-audio-output-sink", root.sinkName];
            feedsProcess.running = true;
        }
    }
    Process {
        id: feedsProcess
        property string asked: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const name = text.trim();
                if (feedsProcess.asked === root.sinkName)
                    root.feedsName = name !== root.sinkName && Routing.nodeName(name) ? name : "";
            }
        }
    }

    // Settings > Sound > Allow more than 100% turned off: a level above it comes down to 100 %. Never at the start: the settings
    // are read after PipeWire answers.
    property bool louderSeen: false
    onMaxVolumeChanged: {
        if (root.maxVolume > 1)
            root.louderSeen = true;
        else if (root.louderSeen && root.deviceReady && root.deviceVolume > 1)
            root.setVolume(1, false);
    }

    function describe(node: var): string {
        return node.nickname !== "" ? node.nickname : (node.description !== "" ? node.description : node.name);
    }

    function select(node: var): void {
        backendWrite("output device", () => {
            Pipewire.preferredDefaultAudioSink = node;
        });
    }

    // Nodes must be tracked to expose their audio properties.
    PwObjectTracker {
        objects: [root.sink, root.source].concat(root.sinks).concat(root.sources)
    }

    // ---- Automatic output routing (ADR-0047 part A) ---------------------------------------------------------------------
    // Headphones, headsets and Bluetooth audio the person connects take the sound; other outputs never do; a person's move
    // away from such a device is remembered per device. The rules are AudioRoutingLogic.js (a pure state machine fed here
    // with timestamps); this part feeds it the sinks once Quickshell has their properties, joins each node's device
    // properties (`pw-dump <device.id>`, read-only), runs one timer to its next deadline, logs its decisions and switches
    // through backendWrite(), the guarded write (a dev session logs and changes nothing). WirePlumber returns the sound to
    // the previous output when a device leaves: nothing is done here then.
    readonly property string routingFile: Mode.stateDir + "/audio-routing.json"
    property var routing: Routing.create(null)
    property bool routingMemoryReady: false
    property bool routingReadOnly: false
    property bool routingStarted: false
    // Node names fed to the router.
    property var routingFed: ({})
    // device.id -> the device's PipeWire properties (pw-dump), or {} when it gave none.
    property var routingDevices: ({})
    // Device ids waiting for pw-dump, the first one asked now.
    property var routingAsk: []

    function routingDeviceId(node: var): int {
        const id = parseInt(node.properties["device.id"], 10);
        return isFinite(id) && id >= 0 ? id : -1;
    }

    function routingDescribe(node: var): var {
        const id = root.routingDeviceId(node);
        return Routing.describe(node.properties, id >= 0 ? (root.routingDevices[id] ?? null) : null);
    }

    // The sinks whose properties Quickshell has read, by node name.
    function routingLive(): var {
        const live = {};
        for (const n of root.sinks) {
            if (n.ready && n.properties["node.name"] !== undefined)
                live[n.name] = n;
        }
        return live;
    }

    function routingApply(actions: var): void {
        for (const a of actions) {
            if (a.type === "note") {
                console.info(Routing.describeNote(a));
            } else if (a.type === "switch") {
                const node = root.sinks.find(n => n.name === a.node);
                // Refused (dev session) or gone: the next default change is not ours, nor is the configured default.
                if (!node || !root.backendWrite("output device", () => {
                        Pipewire.preferredDefaultAudioSink = node;
                    })) {
                    root.routing.expected = "";
                    root.routing.routed = "";
                }
            }
        }
        if (root.routing.dirty) {
            root.routing.dirty = false;
            // A write still running is left to end (starting it again would do nothing): the memory is written once more after.
            if (!root.routingReadOnly) {
                if (routingWriter.running)
                    routingWriter.again = true;
                else
                    routingWriter.store();
            }
        }
        const due = Routing.nextDeadline(root.routing);
        if (due === null) {
            routingTimer.stop();
        } else {
            routingTimer.interval = Math.max(1, due - Date.now());
            routingTimer.restart();
        }
    }

    function routingAskDevice(node: var): void {
        const id = root.routingDeviceId(node);
        if (id < 0 || root.routingDevices[id] !== undefined || root.routingAsk.indexOf(id) >= 0)
            return;
        root.routingAsk = root.routingAsk.concat([id]);
        root.routingNextAsk();
    }

    function routingNextAsk(): void {
        if (deviceDump.running || root.routingAsk.length === 0)
            return;
        deviceDump.deviceId = root.routingAsk[0];
        deviceDump.settled = false;
        deviceDump.command = ["pw-dump", "--no-colors", String(deviceDump.deviceId)];
        deviceDump.running = true;
        dumpTimeout.restart();
    }

    function routingDeviceAnswer(id: int, props: var): void {
        if (root.routingAsk.indexOf(id) < 0)
            return;
        const live = root.routingLive();
        // Kept only while a live sink belongs to the device: one that left meanwhile is not remembered (syncRouting).
        if (Object.keys(live).some(name => root.routingDeviceId(live[name]) === id)) {
            const devices = Object.assign({}, root.routingDevices);
            devices[id] = props ?? {};
            root.routingDevices = devices;
        }
        root.routingAsk = root.routingAsk.filter(x => x !== id);
        if (root.routingStarted) {
            const now = Date.now();
            let actions = [];
            for (const name of Object.keys(root.routingFed)) {
                if (live[name] && root.routingDeviceId(live[name]) === id)
                    actions = actions.concat(Routing.updated(root.routing, root.routingDescribe(live[name]), now));
            }
            root.routingApply(actions);
        }
        root.routingNextAsk();
    }

    function syncRouting(): void {
        if (!root.routingMemoryReady || !Pipewire.ready)
            return;
        const now = Date.now();
        const live = root.routingLive();
        // Forget the properties of the devices no live sink belongs to: PipeWire gives a freed id to another device, which
        // must be asked again and not described as the one that left.
        const used = {};
        for (const name of Object.keys(live))
            used[root.routingDeviceId(live[name])] = true;
        const stale = Object.keys(root.routingDevices).filter(id => used[id] !== true);
        if (stale.length > 0) {
            const devices = Object.assign({}, root.routingDevices);
            for (const id of stale)
                delete devices[id];
            root.routingDevices = devices;
        }
        const fed = Object.assign({}, root.routingFed);
        let actions = [];
        if (!root.routingStarted) {
            const outputs = Object.keys(live).map(name => root.routingDescribe(live[name]));
            for (const name of Object.keys(live))
                fed[name] = true;
            actions = Routing.start(root.routing, outputs, Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.name : "", now);
            root.routingStarted = true;
        } else {
            for (const name of Object.keys(live)) {
                if (fed[name])
                    continue;
                fed[name] = true;
                actions = actions.concat(Routing.added(root.routing, root.routingDescribe(live[name]), now));
            }
            for (const name of Object.keys(fed)) {
                if (live[name])
                    continue;
                delete fed[name];
                // WirePlumber's configured default as Quickshell still resolves it (null once that node is gone: unknown).
                const configured = Pipewire.preferredDefaultAudioSink ? Pipewire.preferredDefaultAudioSink.name : "";
                actions = actions.concat(Routing.removed(root.routing, name, now, configured));
            }
        }
        root.routingFed = fed;
        for (const name of Object.keys(live))
            root.routingAskDevice(live[name]);
        root.routingApply(actions);
    }

    onSinksChanged: syncRouting()

    Connections {
        target: Pipewire

        function onReadyChanged(): void {
            root.syncRouting();
        }

        function onDefaultAudioSinkChanged(): void {
            // The default may be null for a moment while it changes: only real nodes are reported.
            if (!root.routingStarted || !Pipewire.defaultAudioSink)
                return;
            root.syncRouting();
            root.routingApply(Routing.defaultChanged(root.routing, Pipewire.defaultAudioSink.name, Date.now()));
        }
    }

    // A sink becomes known to the router once Quickshell has bound it and read its properties.
    Instantiator {
        model: root.sinks

        delegate: Connections {
            required property var modelData

            target: modelData

            function onReadyChanged(): void {
                root.syncRouting();
            }

            function onPropertiesChanged(): void {
                root.syncRouting();
            }
        }
    }

    Timer {
        id: routingTimer
        onTriggered: root.routingApply(Routing.tick(root.routing, Date.now()))
    }

    // The remembered choices (audio-routing.json, state class): read once; routing starts after it (or its absence).
    FileView {
        id: routingMemory
        path: root.routingFile
        printErrors: false

        function use(text: string): void {
            if (root.routingMemoryReady)
                return;
            const m = Routing.parseMemory(text);
            root.routingReadOnly = m.readOnly;
            root.routing = Routing.create({devices: m.devices});
            root.routingMemoryReady = true;
            root.syncRouting();
        }

        onLoaded: use(text())
        onLoadFailed: use("")
    }

    Process {
        id: routingWriter
        // Set when the memory changed while a write was running: write it once more, as it is then.
        property bool again: false

        function store(): void {
            routingWriter.command = ["sh", Quickshell.shellPath("services/write-private.sh"), Mode.stateDir, root.routingFile, Routing.serializeMemory(root.routing.memory)];
            routingWriter.running = true;
        }

        onRunningChanged: {
            if (!running && again) {
                again = false;
                routingWriter.store();
            }
        }
        onExited: code => {
            if (code !== 0)
                console.warn("audio routing: could not write", root.routingFile);
        }
    }

    Process {
        id: deviceDump
        property int deviceId: -1
        // The run for deviceId gave its answer (its output, a failure or the timeout): what it still reports is not the
        // next device's, and the next device is asked once the process is really gone.
        property bool settled: true
        stdout: StdioCollector {
            onStreamFinished: {
                if (deviceDump.settled)
                    return;
                deviceDump.settled = true;
                dumpTimeout.stop();
                root.routingDeviceAnswer(deviceDump.deviceId, Routing.deviceProps(text, deviceDump.deviceId));
            }
        }
        onExited: code => {
            if (code !== 0 && !deviceDump.settled) {
                deviceDump.settled = true;
                dumpTimeout.stop();
                root.routingDeviceAnswer(deviceDump.deviceId, null);
            }
        }
        // The answer came while the process was still ending (routingNextAsk waited for it): ask the next device now.
        // Only after an answer: a pw-dump that could not start is left to the timeout, never started in a loop.
        onRunningChanged: {
            if (!running && settled)
                root.routingNextAsk();
        }
    }

    // A pw-dump that does not answer: the node's own properties decide.
    Timer {
        id: dumpTimeout
        interval: 2000
        onTriggered: {
            deviceDump.running = false;
            if (deviceDump.settled)
                return;
            deviceDump.settled = true;
            root.routingDeviceAnswer(deviceDump.deviceId, null);
        }
    }
}
