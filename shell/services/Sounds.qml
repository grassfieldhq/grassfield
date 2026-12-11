pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import qs.lib
import qs.platform
import "CaptureFile.js" as CaptureFile

// Grassfield's sound effects (ADR-0047 part B and its amendment A-1; cahier des charges R-4.7.1, R-7.4 and section 13, Q-27,
// Q-28, Q-38; docs/design-system.md section 9): the alert on the compositor's bell (GTK 4 apps ring it through
// xdg-system-bell; Hyprland posts `bell`), the notification sound when a banner is posted (Notifications.qml), the interface
// sounds (Empty Trash from the Dock, Search or Files, an item removed from the Dock, power connected; the screenshot's is
// grassfield-capture's) and the volume feedback once the volume keys rest. The gestures (the sprout, the fold, the Overview)
// are silent: nothing here plays for them (tests/unit/tst_soundpalette.qml). What plays, how loud and where is SoundEffects.js
// (Grassfield.Ui), from the sound.* settings; this service only runs `pw-play` with that argument vector (never a shell).
// Calm (Calme, the one mode of Q-42) holds the calls from outside, an application's alert and a banner's sound (Q-28): `calm`
// is the banners' own rule (CaptureFile.silenced: Calm as the person set it, or the Calm a recording asks for); the banner of
// one of Calm's allowed apps keeps its sound (playNotice; a critical banner shows through, silently); the answer to the person's own action
// (the capture, the Trash, the Dock, the volume) stays. Each bell also flashes the active display's edge
// when Settings > Accessibility > Hearing asks for it (VisualAlert, Q-27), even at an alert volume of 0.
// GRASSFIELD_DEV: a nested session runs on the owner's machine, so nothing plays: play() logs, signals devSuppressed and
// returns false (tests/shell/audio_dev_guard.sh counts it); lastArgv still shows what would have run. Nor does it write the
// owner's GNOME keys or bell link.
Singleton {
    id: root

    readonly property bool devSession: Mode.dev
    // The installed theme in a real session; the repository's own files in a dev session (never played there).
    readonly property string themeDir: devSession ? Quickshell.shellDir + "/../branding/sounds/grassfield/stereo" : SoundEffects.THEME_DIR
    // Calm holds the alerts and the notification sound (Q-28), as it holds the banners.
    readonly property bool calm: CaptureFile.silenced(Settings.calmOn, CaptureState.phase, CaptureState.kind, Settings.captureRecordCalm)
    readonly property var settings: ({
            alert: Settings.soundAlert,
            alertVolume: Settings.soundAlertVolume,
            effectsOutput: Settings.soundEffectsOutput,
            uiEffects: Settings.soundUiEffects,
            volumeFeedback: Settings.soundVolumeFeedback,
            notificationSound: Settings.soundNotifications,
            calm: root.calm
        })
    // Test hooks: the last argument vector built (also when the dev guard refused it) and the sounds really started.
    property var lastArgv: null
    property int started: 0
    signal devSuppressed(string what)

    // event -> when it last started (SoundEffects.allowed); the volume feedback's due time (SoundEffects.feedbackStep).
    property var last: ({})
    property var feedback: ({due: null})

    // Plays an event of SoundEffects.EVENTS when its settings allow it, never while its last start still plays (a burst of bells
    // plays one alert at a time). Returns true when a sound was started.
    function play(event: string): bool {
        return root.playWith(event, root.settings);
    }

    // A banner's sound: `through` when Calm let the banner of one of its allowed apps through (never during a recording that
    // asks for Calm), so its sound comes with it.
    function playNotice(event: string, through: bool): bool {
        return root.playWith(event, through ? Object.assign({}, root.settings, {calm: false}) : root.settings);
    }

    function playWith(event: string, settings: var): bool {
        const argv = SoundEffects.argvFor(event, settings, Audio.sinks.map(n => n.name), root.themeDir);
        if (argv === null || !SoundEffects.allowed(root.last, event, Date.now(), SoundEffects.fileFor(event, settings.alert)))
            return false;
        root.lastArgv = argv;
        if (root.devSession) {
            console.info("dev guard: sound " + event + " suppressed");
            root.devSuppressed(event);
            return false;
        }
        root.started++;
        Quickshell.execDetached(argv);
        return true;
    }

    // A volume key (Osd.volumeStep): up and down (re)arm the feedback, mute cancels it.
    function volumeKey(direction: string): void {
        const due = SoundEffects.feedbackStep(root.feedback, direction, Date.now());
        if (due === null) {
            feedbackTimer.stop();
        } else {
            feedbackTimer.interval = Math.max(1, due - Date.now());
            feedbackTimer.restart();
        }
    }

    Timer {
        id: feedbackTimer
        onTriggered: {
            if (SoundEffects.feedbackDue(root.feedback, Date.now()))
                root.play("volume-change");
        }
    }

    // An application's alert: its sound, and the edge flash when it is asked for. Calm holds both: the flash is the
    // alert's visual form.
    function bell(): void {
        root.play("alert");
        if (!root.calm)
            VisualAlert.alert();
    }

    Connections {
        target: Compositor

        function onBell(address: string): void {
            root.bell();
        }
    }

    // Files empties the Trash through KIO, not through the shell: once its job has succeeded it asks for the same sound as the
    // Dock and Search (`qs ipc -p <shell> call sounds trashEmptied`, apps/files/src/filelogic.h trashEmptiedCall). Only that
    // event: the IPC plays nothing else. Answers "played" or "silent" (switched off, a dev session, a repeat).
    IpcHandler {
        target: "sounds"

        function trashEmptied(): string {
            return root.play("trash-empty") ? "played" : "silent";
        }
    }

    // GNOME's sound keys in step with these settings (SoundEffects.gnomeArgvs: libcanberra and GSound applications, their
    // error bell included, play only while event-sounds is on, so never under Calm), written at start and after each
    // change once the settings have rested (the store reads its file after the shell starts). A dev session writes nothing: the
    // owner's dconf is not ours. gnomeWrites counts the gsettings commands really started (a test hook).
    readonly property var gnomeArgvs: SoundEffects.gnomeArgvs(root.settings)
    property string gnomeWritten: ""
    property int gnomeWrites: 0
    onGnomeArgvsChanged: gnomeSync.restart()

    function syncGnome(): void {
        const key = JSON.stringify(root.gnomeArgvs);
        if (key === root.gnomeWritten)
            return;
        root.gnomeWritten = key;
        if (root.devSession) {
            console.info("dev guard: sound gnome settings suppressed");
            return;
        }
        for (const argv of root.gnomeArgvs) {
            root.gnomeWrites++;
            Quickshell.execDetached(argv);
        }
    }

    Timer {
        id: gnomeSync
        interval: 1000
        running: true
        onTriggered: root.syncGnome()
    }

    // Their error bell is the chosen alert (SoundEffects.bellLink): the link bell.wav in the person's data directory, made at
    // start and after each choice once the settings have rested. A dev session makes none: the owner's data directory is not
    // ours. bellWrites counts the links really made (a test hook).
    readonly property var bellArgvs: SoundEffects.bellLinkArgvs(Settings.soundAlert, SoundEffects.dataHome(Quickshell.env("XDG_DATA_HOME"), Quickshell.env("HOME")))
    property string bellWritten: ""
    property int bellWrites: 0
    onBellArgvsChanged: bellSync.restart()

    function syncBell(): void {
        const key = JSON.stringify(root.bellArgvs);
        if (key === root.bellWritten || root.bellArgvs.length !== 2 || bellMaker.running)
            return;
        root.bellWritten = key;
        if (root.devSession) {
            console.info("dev guard: sound bell link suppressed");
            return;
        }
        bellMaker.steps = root.bellArgvs.slice(1);
        bellMaker.command = root.bellArgvs[0];
        bellMaker.running = true;
    }

    Timer {
        id: bellSync
        interval: 1000
        running: true
        onTriggered: root.syncBell()
    }

    // The directory, then the link: the next step only once the previous one succeeded (started on the next turn, once the
    // process has ended). A choice made meanwhile is written next.
    function bellStepDone(exitCode: int): void {
        if (exitCode !== 0) {
            console.warn("sounds: the bell link was not made (" + exitCode + ")");
            bellMaker.steps = [];
            root.bellWritten = "";
            return;
        }
        if (bellMaker.steps.length > 0) {
            bellMaker.command = bellMaker.steps[0];
            bellMaker.steps = bellMaker.steps.slice(1);
            bellMaker.running = true;
            return;
        }
        root.bellWrites++;
        if (JSON.stringify(root.bellArgvs) !== root.bellWritten)
            bellSync.restart();
    }

    Process {
        id: bellMaker
        property var steps: []
        onExited: exitCode => Qt.callLater(() => root.bellStepDone(exitCode))
    }

    // Power connected: on battery, then on the adapter, once the shell has settled (not at start).
    property bool powerArmed: false
    property bool wasOnBattery: false

    Connections {
        target: Battery

        function onOnBatteryChanged(): void {
            if (root.powerArmed && root.wasOnBattery && !Battery.onBattery)
                root.play("power-plug");
            root.wasOnBattery = Battery.onBattery;
        }
    }

    Timer {
        interval: 3000
        running: true
        onTriggered: {
            root.wasOnBattery = Battery.onBattery;
            root.powerArmed = true;
        }
    }
}
