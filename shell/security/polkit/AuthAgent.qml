pragma ComponentBehavior: Bound
pragma Translator: "AuthAgent" // docs/specs/i18n.md
// Portions adapted from Omarchy shell/plugins/polkit/PolkitAgent.qml (omacom/omarchy, branch
// quattro): PolkitAgent/AuthFlow wiring. Copyright (c) David Heinemeier Hansson, MIT License (upstream LICENSE,
// basecamp/omarchy v4.0.4; notice shipped as packaging/licenses/omarchy-MIT.txt).
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit
import Quickshell.Wayland
import Grassfield.Ui
import qs.security
import "../../lib/RunMode.js" as RunMode

// The session's polkit authentication agent (SEC6, ADR-0010): Quickshell.Services.Polkit,
// one instance per session. polkit allows one agent per session; when another one already owns
// the session (expected in the nested dev session, where the owner's shell has it), registration
// fails: that is logged once, no dialog is ever shown and nothing is approved — requests keep
// going to the other agent.
// Process (ADR-0041 step 1, S3): instantiated in the security process only (../host/SheetHost.qml, made by SecurityHost.qml),
// beside the lock it reads in process (SheetSession, fed there by Lock and Idle); the UI never instantiates it, so the
// session has one agent, and a crash of the UI leaves it registered. The sheet is drawn with Grassfield.Ui and qs.security
// only.
Scope {
    id: root

    readonly property bool registered: root.agent !== null && root.agent.isRegistered
    // A request is open: its sheet shown, or held (behind the lock or the screen saver, or queued). Published by the host with
    // the lock state for the UI's SessionState.authorizing (the clipboard history records nothing while it is true and 2 s
    // after, ADR-0034 Q11; the UI closes its menus when a sheet opens).
    readonly property bool requestActive: dialogModel.active

    // The one queue of the polkit sheet and the secret sheets (ADR-0035 D-9, step 9b; SheetQueue), given by the host; null
    // outside it (this agent's own harness), where nothing waits.
    property SheetQueue queue: null
    // A secret sheet came first: the request waits (ADR-0035 D-9: no sheet takes the keyboard from another). The model is
    // handed no request meanwhile (`flow` below), so nothing of it is mapped, focused or held until the queue lets it; it
    // then arrives as a request right after another one ended (SheetQueue.sheetEnded, below): held, its notice "right after
    // another one", without the keyboard until a click past the guard.
    readonly property bool waiting: root.queue !== null && root.queue.polkitWaits
    // The polkit sheet's place in the queue: from a request's arrival (while it waits too) until its sheet is gone, the key
    // sink's linger included (the host binds SheetQueue.polkitPresent to it).
    readonly property bool queuePresent: root.agentActive || root.requestOpen || root.sinkingKeys
    // The URL of a plain theme icon name for the sheet ("" for none: the sheet shows its lock alone). The host gives the
    // security process's lookup (the system theme only, whose directories the user cannot change); a harness gives none.
    property var iconSource: name => ""
    // The session's own account (its login name), given by the host: the sheet then says whose password it asks for. Display only:
    // what polkit checks is the chosen identity.
    property string sessionUser: ""
    // function(login name): how long pam_faillock refuses every password of that account now, in seconds (0: it does not, or it is
    // not known), given by the host. Asked after a refusal, only to say so.
    property var lockoutSeconds: null

    // Registration (ADR-0041 S3; the opus review of S3, MINOR-3, its delta review, MAJOR-1, and its round 2, MINOR-A). polkit
    // takes one agent per session, and Quickshell's PolkitAgent asks once, when it is made: a refusal only warns, and its
    // path is set once (a later path is refused with "cannot change path after it has been set.", so a new path never asks
    // again). After an upgrade, or a restart in the wrong order, the UI's earlier agent may still hold the session when this
    // one asks. While it is not registered, the agent is made again after registrationRetryMs, doubling: the Loader lets the
    // old one go, and makes the next one an event-loop turn later (agentRemake), once the old one is destroyed (the Loader
    // deletes it later; made in the same turn, the next one would find it still there and stay inert, measured on
    // Quickshell 0.3.2). Quickshell keeps one agent per process (a second one made while the first lives never registers),
    // and the Loader holds one, so two never live. A registered agent, or one with a request, is never let go. It only ever
    // asks to be the session's agent; it never answers a request by itself, and while none is made polkitd has no agent here
    // to ask (it answers "not authorized"). Never in a dev session: the nested agent must not take the owner's session when
    // the owner's own agent restarts (it asks once, as before).
    // Bounded (round 2, MINOR-A): Quickshell asks polkitd with a synchronous D-Bus call on this process's main thread, so a
    // hung polkitd blocks the lock here for up to D-Bus's 25 s, and a sleep asked meanwhile waits out logind's delay
    // without the lock. So the agent is made again only while the session is unlocked, the displays on and no sleep under
    // way (`quiet` otherwise: a try due then is dropped, and the agent made in that turn too), at most registrationTriesMax
    // times per unlock period (3, 6, 12 and 24 s), and never again in that period once an attempt coincided with a stall of
    // the event loop longer than stallLimitMs (stallBeat, a monotonic ElapsedTimer). A real unlock starts a new period. The one
    // attempt at the start is made whatever the session's state (S3's accepted residual). tests/security/authagent_flows.d
    // test_36 to test_46; tests/security/authagent_registration.sh counts the attempts on a real Quickshell.
    readonly property string agentPath: "/org/grassfield/PolkitAgent"
    readonly property bool devSession: RunMode.dev(Quickshell.env("GRASSFIELD_DEV"), Quickshell.env("GRASSFIELD_SESSION"))
    property int registrationRetryMs: 3000
    readonly property int registrationRetryMaxMs: 60000
    readonly property int registrationTriesMax: 4
    // Made again this many times since the start (the log's count), and since the last unlock (the cap's).
    property int registrationTries: 0
    property int periodTries: 0
    // An attempt coincided with a stall: no more until the next unlock.
    property bool registrationStalled: false
    // The wait before the next one: registrationRetryMs, doubled at each try of the period, at most registrationRetryMaxMs.
    readonly property int registrationRetryInterval: Math.min(root.registrationRetryMaxMs, root.registrationRetryMs * Math.pow(2, Math.min(root.periodTries, 10)))
    // No attempt now: locked (or the start-up stranded-lock probe), displays off, or a sleep under way.
    readonly property bool quiet: SheetSession.locked || SheetSession.displaysOff || SheetSession.sleeping
    readonly property bool retryArmed: !root.registered && !root.devSession && !root.quiet && !root.registrationStalled && root.periodTries < root.registrationTriesMax
    // The agent now: null in the turn between letting one go and making the next.
    readonly property PolkitAgent agent: agentHolder.item as PolkitAgent
    readonly property bool agentActive: root.agent !== null && root.agent.isActive

    function retryRegistration(): void {
        if (!root.retryArmed || root.agentActive)
            return;
        root.registrationTries += 1;
        root.periodTries += 1;
        if (root.registrationTries <= 5 || root.registrationTries % 10 === 0)
            console.warn("grassfield-polkit: not registered (another authentication agent owns this session); asking again (" + root.registrationTries + ")");
        if (root.periodTries === root.registrationTriesMax)
            console.warn("grassfield-polkit: the last try until the next unlock");
        agentHolder.active = false;
        agentRemake.restart();
    }

    // An unlock starts a new period: the tries and a stall are forgotten.
    function rearmRegistration(): void {
        root.periodTries = 0;
        root.registrationStalled = false;
    }

    // A real unlock only: the session locked while this agent ran, then was unlocked. SheetSession.locked also covers the
    // start-up probe of a stranded lock, which Lock starts before the host makes the sheets, so the agent is made with
    // `locked` already true and the probe's end ("unlocked") is no unlock: a stall of the start's attempt is not forgotten
    // then, and no second blocking try follows (the opus review of S3, round 3, MINOR-1). A session already locked when the
    // agent is made is not re-armed at its first unlock either: the tries stay as they were, never more.
    property bool sawLock: false

    Connections {
        target: SheetSession

        function onLockedChanged(): void {
            if (SheetSession.locked) {
                root.sawLock = true;
            } else if (root.sawLock) {
                root.sawLock = false;
                root.rearmRegistration();
            }
        }
    }

    Timer {
        id: registrationRetry
        interval: root.registrationRetryInterval
        running: root.retryArmed
        repeat: true
        onTriggered: root.retryRegistration()
    }

    // The next agent, an event-loop turn after the last one was let go; dropped when the session went quiet or a stall was
    // seen in that turn (the next period makes it).
    Timer {
        id: agentRemake
        interval: 0
        onTriggered: {
            if (root.quiet || root.registrationStalled)
                return;
            root.watchAttempt();
            agentHolder.active = true;
        }
    }

    // The stall watch: from an agent's making (the start's included) for stallWatchMs, or until it registers, a beat every
    // 200 ms reads the time since the last one on a monotonic clock (no wall clock in shell/security). A beat later than
    // stallLimitMs means the event loop stood still, Quickshell's registration call the likely cause: no more tries until the
    // next unlock, logged once.
    readonly property int stallLimitMs: 1000
    readonly property int stallWatchMs: 3000
    property bool stallWatching: true
    property real stallWatchedMs: 0

    function watchAttempt(): void {
        stallClock.restart();
        root.stallWatchedMs = 0;
        root.stallWatching = true;
    }

    function stallBeat(sinceMs: real): void {
        root.stallWatchedMs += sinceMs;
        if (sinceMs > root.stallLimitMs && !root.registered && !root.registrationStalled && !root.devSession) {
            root.registrationStalled = true;
            console.warn("grassfield-polkit: registering stopped this process for " + Math.round(sinceMs) + " ms (polkitd not answering?); not asking again until the next unlock");
        }
        if (root.registered || root.stallWatchedMs >= root.stallWatchMs)
            root.stallWatching = false;
    }

    ElapsedTimer {
        id: stallClock
    }

    Timer {
        id: stallBeatTimer
        interval: 200
        repeat: true
        running: root.stallWatching && !root.devSession
        onTriggered: root.stallBeat(stallClock.restartMs())
    }

    Component.onCompleted: stallClock.restart()

    Loader {
        id: agentHolder

        sourceComponent: PolkitAgent {
            path: root.agentPath

            onIsRegisteredChanged: {
                if (isRegistered)
                    console.info("grassfield-polkit: authentication agent registered");
                else
                    console.warn("grassfield-polkit: authentication agent unregistered");
            }
        }
    }

    AuthDialogModel {
        id: dialogModel
        sessionUser: root.sessionUser
        lockoutSeconds: root.lockoutSeconds
        // Quickshell qmltypes name the AuthFlow property type without exporting it (metadata quirk).
        // qmllint disable unresolved-type
        flow: root.agentActive && !root.waiting ? root.agent.flow : null
        // The request Quickshell has open, handed over or not, and whether the user sees it now: its sheet is on screen and in
        // front (no lock, no screen saver, displays on, not waiting behind another sheet, in the sheet). Otherwise a device must
        // not answer it: it is refused as soon as PAM talks without asking (AuthDialogModel.refusesUnseen; ADR-0045 OC-6,
        // security review of e3542510, MAJOR-2). A held request may be answered by a touch only when it is held as "right
        // after another one" (integrator decision after the re-review, the macOS model: Settings' Remote Login and Add Printer
        // ask two or three times in a row) or once the user clicked past its guard. Held for any other reason (it arrived just
        // after an unlock, or while locked or under the saver) it may not: a finger left on the reader after unlocking would
        // answer it, and the lock marker tells any process of the user's when to ask (opus re-review, MINOR-1).
        request: root.agent !== null ? root.agent.flow : null
        // qmllint enable unresolved-type
        answerable: !SheetSession.locked && !SheetSession.saverShown && !SheetSession.displaysOff && !root.waiting && root.requestOpen
                    && (!root.heldByLock || root.userFocused || root.heldWhy === "queued")

        // A request arrived, or none is left.
        onActiveChanged: root.arrive(false)
        // Another request replaces the one in the sheet: Quickshell 0.3.1 activates a new request at once, abandoning the open
        // one (agentimpl.cpp initiateAuthentication; re-check of b5d7657), so `active` does not change. It is a new arrival,
        // held (review of f513b3b, MEDIUM-2): keys typed for the first must not land in its field. One that arrives after the
        // first ended passes through no request and is held by AuthDialogModel.afterRequest. Whether a request was in the sheet
        // is a plain flag: Quickshell may destroy the flow it abandons before it hands over the next one, and a reference to a
        // destroyed flow reads null (the next one then passed for a first request, not held; review of 9ad4307..b38618f).
        onFlowChanged: {
            const follows = root.flowShown && flow !== null && flow !== root.shownFlow;
            root.flowShown = flow !== null;
            root.shownFlow = flow;
            if (follows)
                root.arrive(true);
        }
    }

    // A request is in the sheet; the last flow seen (null once destroyed), to tell the same one handed over again from the next.
    property bool flowShown: false
    property var shownFlow: null

    // A request arrives (`follows`: it replaced the one in the sheet) or none is left: whether it is held and why, the
    // keyboard not given yet, the time its notice prints. One that follows starts empty and its click guard starts over. The
    // keys keep going to the key sink when the request replaced the one that had the keyboard (the user was typing its
    // password; re-check of b5d7657, MEDIUM-2), when the request ended unanswered while the window had the keyboard (its
    // requester gave up, or Quickshell ended it, under the user's typing; security counter-review of f9e24e1, LOW-1: the rest
    // of the password went to the window underneath), and whenever the sink already had them: a request that ends meanwhile
    // leaves the sink lingering (`lingering`; check of 38dbfe8, MEDIUM-B), and one that arrives meanwhile keeps it and is
    // held, as right after another (only a click past its guard gives it the keyboard). So the rest of what is typed reaches
    // neither a field nor the window underneath. A request the user answered (sent or cancelled: AuthDialogModel.answered)
    // gives the keyboard back at once, as on macOS. `typing` is read first, before this function changes what takesKeys
    // reads: takesKeys and `visible` read `requestOpen`, which only this function writes, never `active`, so at a request's
    // end they still say whether the window had the keyboard, whichever binding saw the end first. The writes keep the window
    // mapped and its keyboard steady: the sink first (at an end the window keeps the keys through it before `requestOpen` lets
    // go), `requestOpen` false before the hold changes at an end and true only after it at an arrival (a held request never
    // asks for the keyboard on the way). No request left: the next one within heldAfterUnlockMs is held (noteEnded).
    function arrive(follows: bool): void {
        const typing = (follows && win.takesKeys) || root.sinkingKeys || (!dialogModel.active && win.takesKeys && !dialogModel.answered);
        const queued = follows || typing || (dialogModel.active && dialogModel.followsAnother());
        root.sinkingKeys = typing;
        if (!dialogModel.active)
            root.requestOpen = false;
        root.heldWhy = SheetSession.locked ? "locked" : SheetSession.saverShown ? (SheetSession.starting ? "starting" : "saver") : queued ? "queued" : "unlock";
        root.heldByLock = dialogModel.active && (follows || typing || dialogModel.arrivesHeld(SheetSession.locked || SheetSession.saverShown));
        root.userFocused = false;
        if (dialogModel.active)
            root.requestOpen = true;
        root.requestStartedAt = dialogModel.active ? new Date() : null;
        if (!dialogModel.active)
            dialogModel.noteEnded();
        // The linger starts: from the base state, never `lingering`, whose binding may not have seen this change of `active`
        // yet (check of c1ca44f: its timers then never started, and with no key after the end the linger never ended).
        if (typing && !dialogModel.active && !SheetSession.locked) {
            sinkIdle.restart();
            sinkCap.restart();
        }
        if (follows) {
            dialogModel.clearRequested();
            dialogModel.noteShown();
        }
    }

    // A secret sheet left the screen: a polkit request handed over now comes right after another one ended, and is held as
    // such (AuthDialogModel.followsAnother). The queue says so before it changes, so before the request can be handed over.
    Connections {
        target: root.queue

        function onSheetEnded(kind: string): void {
            if (kind === "secret")
                dialogModel.noteEnded();
        }
    }

    // The request arrived, or was open, while the session was locked (review of 1d2c856) or the screen saver showed (ADR-0032,
    // owner decision 2026-10-26: over the opaque saver the sheet looked like the lock's prompt and took the keys at once),
    // arrived within AuthDialogModel.heldAfterUnlockMs after an unlock (review of d8e654c), or followed another request in the
    // same sheet: the sheet is shown without the keyboard until the user clicks it (AuthDialogModel.heldGuardMs after it
    // appeared, after the saver ended or after the request before it), so keys typed right after the unlock, the wake or the
    // previous answer never reach its field; it says when the request arrived and why it waited (`heldWhy`). Both delays are timed by the model's Timers (monotonic, review of 6e24d36); requestStartedAt is only the
    // wall-clock time the notice prints (display, never compared).
    property bool heldByLock: false
    property string heldWhy: "unlock"
    // A request is in the sheet, as arrive last saw it (written only there): what the window's `visible` and `takesKeys`
    // read instead of the model's `active` (see arrive). False at the start: the agent has no request when it is made (it
    // registers asynchronously; the first request is an `active` change, so it goes through arrive).
    property bool requestOpen: false
    // The window keeps the keyboard on the key sink: a held request that replaced the one being typed into, or no request
    // left after one ended unanswered while the window had the keys or the sink had them (`lingering`).
    property bool sinkingKeys: false
    onSinkingKeysChanged: if (sinkingKeys)
        keySink.forceActiveFocus()
    // The request ended while the sink had the keys, or unanswered while the sheet had them (its requester gave up, or the
    // request it replaced completed): the window stays mapped, with the keyboard on the sink and a notice where the sheet was
    // (endedNotice), until no key came for heldAfterUnlockMs (sinkIdle), at most sinkLingerMaxMs (sinkCap), or a click, the
    // lock or the screen saver ends it (check of 38dbfe8, MEDIUM-B; security counter-review of f9e24e1, LOW-1 and LOW-3).
    readonly property bool lingering: root.sinkingKeys && !dialogModel.active && !SheetSession.locked
    property bool userFocused: false
    property var requestStartedAt: null

    Connections {
        target: SheetSession

        // The lock has the keyboard now: the sink lets go (a linger ends), and an open request is held.
        function onLockedChanged(): void {
            if (!SheetSession.locked) {
                dialogModel.noteUnlock();
                root.holdKeys();
                return;
            }
            root.sinkingKeys = false;
            if (dialogModel.active) {
                root.heldByLock = true;
                root.heldWhy = "locked";
                root.userFocused = false;
            }
        }

        // The screen saver came up: it holds the keyboard, so the sink lets go (a linger ends); an open request is held as by
        // the lock, its field emptied. It ended over a held one: the click guard starts over, so no click in the next
        // heldGuardMs gives the sheet the keyboard (such a click still reaches the control it hits, as after an unlock: Cancel
        // at worst).
        function onSaverShownChanged(): void {
            if (SheetSession.saverShown)
                root.sinkingKeys = false;
            if (!dialogModel.active || SheetSession.locked)
                return;
            if (SheetSession.saverShown) {
                if (!root.heldByLock || root.userFocused)
                    root.heldWhy = SheetSession.starting ? "starting" : "saver";
                root.heldByLock = true;
                root.userFocused = false;
                dialogModel.clearRequested();
            } else if (root.heldByLock) {
                dialogModel.noteUncovered();
                root.holdKeys();
            }
        }
    }

    // A request that waited behind the lock or the screen saver is on screen again, over everything, and still held: its keys go to
    // the sink, not to the window underneath, so Esc refuses it (R12: a request can always be refused with the keyboard); every other
    // key goes nowhere, and only a click past the guard gives the sheet its field, as before.
    function holdKeys(): void {
        if (dialogModel.active && root.heldByLock && !root.userFocused)
            root.sinkingKeys = true;
    }

    // The sink's linger ends when no key came for heldAfterUnlockMs, and at the latest sinkLingerMaxMs after the request
    // ended (both restarted by arrive; a key restarts sinkIdle). Neither touches a sink that holds a request's keys.
    Timer {
        id: sinkIdle
        interval: dialogModel.heldAfterUnlockMs
        onTriggered: if (root.lingering)
            root.sinkingKeys = false
    }
    Timer {
        id: sinkCap
        interval: dialogModel.sinkLingerMaxMs
        onTriggered: if (root.lingering)
            root.sinkingKeys = false
    }

    // Registration is asynchronous; report a refusal once, after it had time to complete.
    Timer {
        running: true
        interval: 3000
        onTriggered: {
            if (!root.registered)
                console.warn("grassfield-polkit: not registered (another authentication agent owns this session); no dialog will be shown, nothing is approved");
        }
    }

    // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: win

        // A request that arrives while the session is locked waits behind the lock: the sheet is mapped, and takes the
        // keyboard, only after the unlock (GF-116). The request
        // itself stays pending; nothing is answered or approved meanwhile.
        readonly property bool shown: dialogModel.active && !SheetSession.locked
        // The window holds the keyboard: the sheet is shown and not a held request the user has not clicked yet, or the keys
        // are on the sink (a held request's, or lingering after the request ended). Both this and `visible` read the base
        // state only, never `shown` or `lingering`: when a request ends while the sink has the keys, an intermediate binding
        // updated before the other went false for a moment, and a hidden PanelWindow is destroyed and made again, handing
        // the keyboard to the window underneath meanwhile (check of c1ca44f, M1). The request is `requestOpen`, not the
        // model's `active`: arrive alone moves it, after the sink, so a request that ends unanswered under the user's typing
        // never unmaps the window before the sink holds the keys (security counter-review of f9e24e1, LOW-1).
        readonly property bool takesKeys: !SheetSession.locked && ((root.requestOpen && (!root.heldByLock || root.userFocused)) || root.sinkingKeys)

        // Mapped with the sheet, and while the sink lingers (no sheet then, no dimming: the notice below says why).
        visible: !SheetSession.locked && (root.requestOpen || root.sinkingKeys)
        // Hidden by the lock: whatever was typed is dropped (as after every attempt). Shown again: a request that was not
        // held takes the keys at once; a held one waits for a click (takesKeys) with an empty field.
        onShownChanged: {
            if (shown)
                dialogModel.noteShown();
            const dialog = holder.item as AuthDialog;
            if (!dialog)
                return;
            if (shown && !root.heldByLock)
                dialog.focusField();
            else if (dialogModel.active)
                dialogModel.clearRequested();
        }
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: win.shown ? Appearance.withAlpha(Appearance.colors.shadow, Tokens.shadowOpacity) : "transparent"
        // The dim comes with the sheet, on the alert's entrance (motion.normal, the enter curve; a fade within motion.reducedMax
        // under Reduce Motion: docs/design-system.md section 8, Alert). Display only: the window's mapping and keyboard
        // (visible, takesKeys) never read the colour.
        Behavior on color {
            ColorAnimation {
                duration: Appearance.duration(Tokens.motionNormal)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curveEnter
            }
        }
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: win.takesKeys ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "grassfield-polkit"
        // qmllint disable missing-type
        // The blur from the middle of the sheet's entrance fade (owner decision Q-47; UI audit of 2026-12-12, C3): a full-size frosted
        // rectangle no longer shows under a sheet that is not drawn yet.
        BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && (root.lingering || (win.shown && Appearance.blurShown(((holder.item as AuthDialog)?.frameOpacity ?? 0)))) ? blurRegion : null
        // qmllint enable missing-type

        // The sheet as drawn: it grows from motion.alertFrom about its centre, and a Region that follows an item ignores the item's
        // scale (UI audit of 2026-12-12, O6). The sheet's parent fills the window: its coordinates are the window's.
        Region {
            id: blurRegion
            readonly property Item follows: root.lingering ? endedNotice : holder
            readonly property real k: root.lingering ? 1 : ((holder.item as AuthDialog)?.frameScale ?? 1)
            x: follows.x + follows.width * (1 - k) / 2
            y: follows.y + follows.height * (1 - k) / 2
            width: follows.width * k
            height: follows.height * k
            radius: Tokens.radiusAlert * k
        }

        // The keys the window keeps (sinkingKeys) stop here: no field, nothing underneath, until a click past the guard gives
        // the sheet its field, or the linger ends. Esc cancels a held request (it fails closed; check of 38dbfe8, LOW-1); a
        // key while the sink lingers keeps it a while longer. The sheet's items are the only others in this window that take
        // the focus: while the sink has the keys its field and identity rows are disabled, and the sheet hands any focus it
        // gets back to the sink (the Loader below; check of 38dbfe8, MEDIUM-A, and of c1ca44f, M2).
        Item {
            id: keySink
            Keys.onPressed: event => {
                event.accepted = true;
                if (root.lingering)
                    sinkIdle.restart();
                else if (event.key === Qt.Key_Escape)
                    dialogModel.cancel();
            }
            Keys.onReleased: event => event.accepted = true
        }

        // Clicks outside the sheet do nothing (no click-outside cancel for authentication) but give the field the focus when
        // the sheet has the keyboard for it; one while the sink lingers ends the linger.
        MouseArea {
            anchors.fill: parent
            onPressed: {
                if (root.lingering) {
                    root.sinkingKeys = false;
                    return;
                }
                const dialog = holder.item as AuthDialog;
                if (dialog && win.takesKeys && !root.sinkingKeys)
                    dialog.focusField();
            }
        }

        // A little above the middle, as every alert (panel.dialogRaise); the sheet's own frame runs the alert's entrance
        // (AlertFrame: from motion.alertFrom, faded in, motion.normal). Display only: the sheet takes its focus and keys at once
        // whatever its scale or opacity (neither stops input, and no focus call waits for the entrance).
        Loader {
            id: holder
            active: dialogModel.active
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -win.height * Tokens.panelDialogRaise

            sourceComponent: AuthDialog {
                model: dialogModel
                // The action's theme icon (sanitized by the model), only when the system theme has it (no broken image;
                // the host's lookup, review of 2dfd992).
                appIconSource: root.iconSource(dialogModel.iconName)
                heldNotice: root.heldByLock && !root.userFocused ? dialogModel.heldNotice(root.requestStartedAt, root.heldWhy) : ""
                inputEnabled: !root.sinkingKeys
                // The sheet got the focus while the sink has the keys (a press on one of its controls within the guard, its
                // own focusField, or its window activated with the sheet's scope focused): the sink takes it back. A focus
                // given while the window has no keyboard arrives here when the window gets it.
                onActiveFocusChanged: if (activeFocus && root.sinkingKeys)
                    keySink.forceActiveFocus()
            }
        }

        // The linger made visible (security counter-review of f9e24e1, LOW-3): while the window keeps the keyboard after a
        // request ended, a notice where the sheet was says the request is gone and typing goes nowhere, so the user stops typing
        // and knows why keys do nothing for a moment. The alert's form (AlertFrame: radius.alert, the panel Mist, its entrance
        // each time it shows), no footer. Fixed text, nothing of the requester's; no control and no focus: a press on it goes
        // through to the backdrop, which ends the linger, and the keys stay on the sink.
        AlertFrame {
            id: endedNotice
            objectName: "polkitEndedNotice"
            visible: root.lingering
            // Where the sheet was (holder).
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -win.height * Tokens.panelDialogRaise

            Text {
                width: parent.width
                textFormat: Text.PlainText
                text: qsTr("Request cancelled")
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.weight: Tokens.typographyTitleWeight
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                Accessible.role: Accessible.AlertMessage
                Accessible.name: text
            }

            Text {
                width: parent.width
                textFormat: Text.PlainText
                text: qsTr("What you type is ignored for a moment.")
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.weight: Tokens.typographySmallWeight
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }
        }

        // A held request: the first click on the sheet (anywhere, the field included) gives it the keyboard, once
        // AuthDialogModel.heldGuardMs passed since it appeared; the press goes on to what is under it.
        MouseArea {
            anchors.fill: parent
            enabled: root.heldByLock && !root.userFocused
            onPressed: mouse => {
                mouse.accepted = false;
                if (!dialogModel.heldClickAccepted())
                    return;
                root.userFocused = true;
                root.sinkingKeys = false;
                const dialog = holder.item as AuthDialog;
                if (dialog)
                    dialog.focusField();
            }
        }

        // While the screen saver shows, a press (any button) or the wheel on the sheet goes nowhere: it is the input that wakes
        // the screen (the saver ends on it), never an answer, the field's focus or a middle-click paste into it.
        MouseArea {
            anchors.fill: parent
            enabled: SheetSession.saverShown
            acceptedButtons: Qt.AllButtons
            onPressed: mouse => mouse.accepted = true
            onWheel: wheel => wheel.accepted = true
        }
    }

    IpcHandler {
        target: "polkit"

        // Test hook (dev session only, else "refused"): "registered" | "unregistered". The real session's journal
        // has the same fact ("authentication agent registered").
        function status(): string {
            if (!RunMode.dev(Quickshell.env("GRASSFIELD_DEV"), Quickshell.env("GRASSFIELD_SESSION")))
                return RunMode.REFUSED;
            return root.registered ? "registered" : "unregistered";
        }
    }
}
