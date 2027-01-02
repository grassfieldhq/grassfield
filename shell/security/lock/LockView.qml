pragma ComponentBehavior: Bound
pragma Translator: "LockView" // docs/specs/i18n.md
import QtQuick
import QtQuick.Effects
import Grassfield.Ui
import qs.services
import "../LockMachine.js" as Machine

// Content of one lock surface (one per screen): the output's wallpaper, sharp, under Highland Mist of the lock class, date and
// clock at the top centre, avatar, user name and password field near the bottom centre. Nothing else is
// rendered here on purpose: no notifications, no window thumbnails, no media (gate L4). At the foot, "Change User" when the computer has
// several accounts (LockSwitchUser.qml, ADR-0096: a login screen on another console, this session stays locked), and in the field
// the keyboard layout in use when there are several (LockLayout.qml).
// Display only: authentication, lock state and crash recovery live in Lock.qml and LockController.
//
// Ready before it is needed (ADR-0040 step 4a, ID-7): the backdrop (LockStill.qml: the wallpaper's prepared still, decoded
// while the session was unlocked, else the colour or the artwork the output shows), the account's name and picture are
// taken once, when the surface is created (the backdrop when it is first decided, at most wallpaper.firstShowTimeoutMs
// later: the ground shows until then); once the lock shows, nothing on it changes but the clock (and, with
// wallpaper.moving, the artwork's clouds: see "the moving Grassfield artwork" below). The clock is refreshed on resume from
// sleep (`resumes`). Engaging the lock waits for none of it.
//
// The look (cahier des charges § 6.8, § 5.2, R-4.4.1, R-5.3.2; docs/design-system.md sections 4, 5 and 12.16; ADR-0068 lot 6):
// the backdrop under Highland Mist of the lock class, in the dark Mist's tint whatever the appearance (the lock draws the dark
// palette, ADR-0041 S4), with "two reliefs": the far plane, the lock class's density (mist.classLockDark) at the Mist's level,
// over the whole surface, and the near plane under the two text bands (the date and clock, the account column), raised to the
// legibility floor of their text (lock.mistBandAlpha); its grain fixed to the screen. Opaque (mist.levelOpaque, no grain) under
// Reduce Transparency; Increase Contrast adds mist.contrastBoost to both planes and takes the grain away. No blur: the
// compositor draws nothing behind a session lock, so the Mist here is the one without blur, tint and grain kept (the Reduced
// profile of § 5.2), over the sharp backdrop (ADR-0040 IQ-W4 A). The band edges (lock.scrimFeather) lie outside every text
// line at every text scale: they follow the two columns' geometry. The clock is the clock role (ClockText: 96/400,
// tabular digits).
// The lock face (the date and clock, the picture or initials, the password field, the line under it and the wrong-password
// cue) is Grassfield.Ui's LockClock, AccountPicture, PasswordField, LockMessage and ShakeCue, which the login screen draws too
// (ADR-0071, amendment of the shared lock face): presentation only; what the lock does with the password (Lock.qml, PAM,
// LockController) stays in shell/security.
// Contrast (gate A2, both appearances, every Mist level, any wallpaper): white text with a soft shadow on the near plane and a
// dark password field (lock.fieldFillOpacity, the shadow colour). The Mist alone carries the contrast (the shadow and the
// grain are decoration): every role is computed in tests/visual/test_contrast_tokens.py ("lock ..." roles) and measured by
// tests/visual/contrast.sh (surface lock).
// A missing colour, Mist or shadow token, or a failed colour binding, only loses that colour, the grain or the shadow: the
// password field's geometry, focus and input never depend on them; the field and the error/notice lines have no layer or
// effect (a failed effect would hide them).
Item {
    id: root

    property bool authenticating: false
    // ADR-0040 step 4b (IQ-T2 A): the fade after a PAM success; the session is still locked until it ends (LockController).
    property bool releasing: false
    property bool inputEnabled: true
    property string message: ""
    // Persistent warning under the error line (e.g. crash recovery unavailable); never replaced.
    property string notice: ""
    property string userName: ""
    // What is drawn for the account name (display only; authentication never reads it). Fixed fake name in the
    // visual-test fixture (GRASSFIELD_DEV and GRASSFIELD_VISUAL_FIXTURES), else the account's own, as it was when the
    // surface was created.
    // An account without a full name shows its login name, and its initials come from it (UI audit 2026-12-09, 5.9).
    readonly property string shownName: VisualFixtures.active ? VisualFixtures.user : (frozenName !== "" ? frozenName : loginName)
    property string frozenName: ""
    // The account's login name (Lock.qml: USER, else LOGNAME, else the passwd account of HOME). Display only.
    property string loginName: ""
    // 12 or 24 h: the menu bar clock's setting (menubar.clockHours), so the two clocks agree (UI audit 2026-12-09, 5.9).
    property string clockHours: "auto"
    // file:// URL of the account picture, already decoded (Lock.qml), or "" for the initials disc; taken at creation.
    property string avatarSource: ""
    property string frozenAvatar: ""
    // The backdrop Lock.qml offers for this output (LockStill.backdrop: null while undecided); `backdrop` is the one drawn,
    // adopted once.
    property var offeredBackdrop: null
    property var backdrop: null
    // Counts the resumes from sleep (Lock.qml): each refreshes the clock before anything else changes.
    property int resumes: 0
    // lock.showUser: the account's picture and name (the password field stays).
    property bool showUser: true
    // lock.showMessage + lock.message: the user's message above them, plain text ("" for none).
    property string lockMessage: ""
    // The password field holds no text (read by Lock.qml for the dev L2 check only; never the text or its length).
    readonly property bool fieldEmpty: field.empty

    signal submitted(string password)
    // Typing started after an error: the error line gives way (e.g. to the Caps Lock hint).
    signal edited
    // A click on the layout's code: the next one. "Change User" pressed.
    signal nextLayout
    signal changeUser

    // What the fingerprint reader says, in words (Lock.qml): a finger it did not know, or that it stopped. "" for nothing to say.
    property string readerMessage: ""
    // The reader waits for a finger.
    property bool readerReady: false
    // The layout in use ("FR"), "" with one layout only.
    property string layoutLabel: ""
    // "Change User" is offered; its request is under way.
    property bool canChangeUser: false
    property bool changingUser: false

    // ---- The key that wakes the displays (the audit of 2026-12-24, A1-14) ----
    // A key pressed while the displays are off (or in the moment they come on) wakes them, and is not the beginning of the password:
    // Space, Return and the arrows go nowhere; a letter stays in the field, so the whole password can be typed blind, but leaves it
    // when nothing follows within a second. Every later key is the field's, as before. It only ever takes a key away: nothing here
    // submits, and a password that lacks its first letter is a refused one.
    property bool displaysOff: false
    // The first key since the displays went off was seen (`wakeKey`: which, so its auto-repeat is part of it).
    property bool awake: true
    property int wakeKey: 0

    onDisplaysOffChanged: {
        if (root.displaysOff) {
            root.awake = false;
            root.wakeKey = 0;
        } else {
            wakeGrace.restart();
        }
    }

    function takesWakeKey(event: var): bool {
        const next = Machine.wakeKey({awake: root.awake, key: root.wakeKey}, event.key, event.text, event.isAutoRepeat, root.displaysOff || wakeGrace.running);
        root.awake = next.awake;
        root.wakeKey = next.key;
        if (next.letter)
            wakeLetter.restart();
        else if (!next.taken)
            wakeLetter.stop();
        return next.taken;
    }

    // The displays came on: the key that did it can arrive just after (the compositor says so first).
    Timer {
        id: wakeGrace
        interval: Tokens.lockWakeGraceMs
    }

    // Nothing followed the letter that woke the displays.
    Timer {
        id: wakeLetter
        interval: Tokens.lockWakeLetterMs
        onTriggered: field.clear()
    }

    // Always the dark palette (white text on the dimmed image, both appearances). Read through Appearance so that the
    // dev-only glyph mask of the contrast run recolours the lock text too; outside dev it is Tokens.colorDark.
    readonly property var colors: Appearance.darkColors

    function clear(): void {
        field.clear();
    }

    function shake(): void {
        shakeAnimation.restart();
    }

    function focusField(): void {
        field.forceActiveFocus();
    }

    // ---- One password, whatever the display (LockTyping) ----
    // Lock.qml's LockTyping, one for every lock surface; null: a view on its own.
    property var typing: null
    readonly property PasswordField passwordField: field
    readonly property bool keyboardHere: root.Window.active
    onKeyboardHereChanged: root.tellKeyboard()

    function tellKeyboard(): void {
        if (root.keyboardHere && root.typing !== null)
            root.typing.keyboardIn(root);
    }

    // The keyboard went to another display's view: what was typed goes with it, and so does the key that woke the displays. Each view keeps
    // its own record of that key: without this one, the next Space would have been taken for it, and left out of the password.
    function handTyped(view: var): void {
        if (root.awake)
            view.wakeKeySeen(root.wakeKey);
        if (!field.moveTo(view.passwordField))
            return;
        // Return is the field's again, whatever control of that view had the focus before.
        view.focusField();
        if (wakeLetter.running) {
            wakeLetter.stop();
            view.awaitAfterWake();
        }
    }

    function wakeKeySeen(key: int): void {
        root.awake = true;
        root.wakeKey = key;
    }

    function awaitAfterWake(): void {
        wakeLetter.restart();
    }

    // The content (the Mist, the date and clock, the account column) fades in once the surface shows and out while
    // releasing (lock.fadeInMs, lock.fadeOutMs; Reduce Motion caps them). The wallpaper does not fade (P-4). Display only:
    // the field takes input from the first frame whatever this opacity is (opacity stops no input), and nothing waits for
    // the animation (the release is the controller's timer).
    property bool shown: false
    // ADR-0040 ID-8 (step 5): when the lock follows the idle dim, its content starts at the dim's level: a shadow layer at the
    // dim's opacity over the wallpaper gives way to the Mist and the text as they fade in. Taken at creation.
    property real startDim: 0
    property real frozenDim: 0
    property real contentOpacity: root.shown && !root.releasing ? 1 : 0
    // On the scale and the standard curve (docs/design-system.md section 8; UI audit of 2026-12-12, M11: it faded linearly in a
    // 200 ms of its own); a fade within motion.reducedMax under Reduce Motion (Appearance.duration).
    Behavior on contentOpacity {
        NumberAnimation {
            duration: Appearance.duration(root.releasing ? Tokens.lockFadeOutMs : Tokens.lockFadeInMs)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Tokens.motionCurveStandard
        }
    }

    function adopt(b: var): void {
        if (root.backdrop === null && b !== null && b !== undefined)
            root.backdrop = b;
    }

    onOfferedBackdropChanged: root.adopt(root.offeredBackdrop)
    onResumesChanged: clock.refresh()

    // ---- the moving Grassfield artwork (ADR-0040 step 9, as the integrator decided in the review of e067f26f) ----
    // Display only, like the rest of this view. With wallpaper.moving (`moving`, taken at creation like the name), the
    // artwork's clouds move here and nowhere else (ADR-0040 step 9): from where the desktop's still picture left
    // them (`motionStart`, taken until they first move: a surface whose output is known only after its creation starts from
    // that output's clouds), while the backdrop is the artwork, not under Reduce Motion and not while `motionHeld` (Lock.qml:
    // the displays are off, or the session is unlocked; they hold where they are), by the artwork's own Timer
    // (wallpaper.movingFrameMs steps). When the release fade starts they slow down linearly to a stop within it (Easing.OutQuad from the running speed,
    // WallpaperConfig.lockMotionRest) at `motionRest`, which Lock.qml gives the desktop at once as its still picture: the
    // desktop under the lock is the frame the lock comes to rest on. Nothing waits for it (the release is the controller's
    // timer), and a lock request during the fade lets them move on from there.
    property bool moving: false
    property real motionStart: 0
    property bool motionHeld: false
    property bool frozenMoving: false
    // The clouds have moved (or the release started): `motionStart` is no longer taken.
    property bool motionTaken: false
    // -1 until a release fade starts.
    property real motionRest: -1
    readonly property bool motionPlays: root.frozenMoving && root.backdrop !== null && root.backdrop.kind === "art" && !root.releasing && !Appearance.reduceMotion && !root.motionHeld

    // Taken once they play, a turn later: a screen name that arrives after creation changes the backdrop and `motionStart` in
    // the same notification, the backdrop first (counter-review of 7db57a7d, NIT); the first step is wallpaper.movingFrameMs
    // away, so nothing moves before the start is taken.
    onMotionPlaysChanged: {
        if (root.motionPlays)
            Qt.callLater(() => {
                root.motionTaken = true;
            });
    }
    onMotionStartChanged: {
        if (root.frozenMoving && !root.motionTaken)
            lockArt.motionMs = root.motionStart;
    }

    onReleasingChanged: {
        motionStop.stop();
        if (!root.releasing || !root.frozenMoving)
            return;
        root.motionTaken = true;
        const fade = Appearance.duration(Tokens.lockFadeOutMs);
        const rest = WallpaperConfig.lockMotionRest(lockArt.motionMs, lockArt.movingOn && root.backdrop !== null && root.backdrop.kind === "art" && !Appearance.reduceMotion, fade);
        root.motionRest = rest;
        if (rest > lockArt.motionMs) {
            motionStop.to = rest;
            motionStop.duration = fade;
            motionStop.start();
        }
    }

    NumberAnimation {
        id: motionStop
        target: lockArt
        property: "motionMs"
        easing.type: Easing.OutQuad
    }

    Component.onCompleted: {
        // Focus first, then the content's fade-in: no display statement ever comes before them (opus review of f66cf08e).
        focusField();
        root.tellKeyboard();
        root.shown = true;
        root.frozenDim = root.startDim;
        root.frozenName = root.userName;
        root.frozenAvatar = root.avatarSource;
        root.frozenMoving = root.moving;
        lockArt.motionMs = root.motionStart;
        root.adopt(root.offeredBackdrop);
    }

    // Nothing decided in time (a still that is still being checked, an output that showed no wallpaper yet): the artwork.
    Timer {
        interval: Tokens.wallpaperFirstShowTimeoutMs
        running: root.backdrop === null
        onTriggered: root.adopt({kind: "art", still: "", color: "", artwork: "", variant: ""})
    }

    // Created with each lock surface, so it shows the right time as the lock appears (WallClock.refresh at completion);
    // not SystemClock, which spins in the repeated hour of a daylight saving fall-back (WallClock.qml).
    WallClock {
        id: clock
    }

    // Soft drop shadow under the white text (decoration only, see the header).
    component TextShadow: MultiEffect {
        shadowEnabled: true
        shadowColor: Appearance.darkColors.shadow
        shadowOpacity: Tokens.lockTextShadowOpacity
        shadowBlur: Tokens.lockTextShadowBlur
        shadowVerticalOffset: Tokens.lockTextShadowOffsetY
    }

    // The backdrop, sharp (IQ-W4 A), once decided; until then the surface's own colour, the ground, shows (Lock.qml).
    Item {
        anchors.fill: parent
        visible: root.backdrop !== null

        Rectangle {
            anchors.fill: parent
            visible: root.backdrop !== null && root.backdrop.kind === "color"
            color: root.backdrop !== null && root.backdrop.kind === "color" ? root.backdrop.color : "transparent"
        }

        // The artwork the output shows, and the picture's fallback (drawn until the still is Ready, and if it fails).
        GrassfieldArtwork {
            id: lockArt
            anchors.fill: parent
            visible: root.backdrop !== null && root.backdrop.kind !== "color" && still.status !== Image.Ready
            artwork: root.backdrop !== null ? root.backdrop.artwork : ""
            variant: root.backdrop !== null ? root.backdrop.variant : ""
            // The hills' pictures (ADR-0131) are read only where they show: never while the output's own still is about to.
            pictured: root.backdrop !== null && (root.backdrop.kind === "art" || still.status === Image.Error)
            moving: root.frozenMoving
            playing: root.motionPlays
        }

        // The wallpaper's still: the url LockStill checked and decoded, so the pixmap cache gives it at once. Same options as
        // there (no sourceSize, Stretch): the cache key must match.
        Image {
            id: still
            anchors.fill: parent
            source: root.backdrop !== null && root.backdrop.kind === "picture" ? root.backdrop.still : ""
            fillMode: Image.Stretch
            asynchronous: true
            cache: true
            retainWhileLoading: false
        }
    }

    // Dev-only: the wallpaper override of the contrast run (VisualFixtures.wallpaperFile, always "" outside dev), so that the
    // lock is measured over the same worst-case wallpapers as the desktop; an empty source draws nothing.
    Image {
        anchors.fill: parent
        source: VisualFixtures.wallpaperFile !== "" ? "file://" + VisualFixtures.wallpaperFile : ""
        fillMode: Image.Stretch
        sourceSize: Qt.size(width, height)
        asynchronous: true
        cache: false
        smooth: false
    }

    // The idle dim carried over (ID-8): from the dim's level to nothing as the content fades in.
    Rectangle {
        anchors.fill: parent
        visible: root.frozenDim > 0
        color: root.colors.shadow
        // Only on the way in: the unlock fade does not bring the dim back (opus review of 9a417967, NIT).
        opacity: root.releasing ? 0 : root.frozenDim * (1 - root.contentOpacity)
    }

    // Highland Mist of the lock class, banded (LockMist: two reliefs, the near plane under the date and clock and under the
    // account column, the far plane between them; the dark Mist's tint and grain). Display only: nothing here reaches the field,
    // its focus or its input.
    LockMist {
        id: scrim
        anchors.fill: parent
        opacity: root.contentOpacity
        upperY: dateClock.y + dateClock.height
        lowerY: account.y
        // The hour of the hills it lies on, frozen with them; the day's tint over anything else.
        variant: root.backdrop !== null && root.backdrop.kind === "art" && (root.backdrop.artwork || "grassfield") === "grassfield" ? root.backdrop.variant : ""
    }

    // Any click focuses the password field.
    MouseArea {
        anchors.fill: parent
        onPressed: root.focusField()
    }

    // The date in the region's order and the clock (LockClock, ClockText).
    LockClock {
        id: dateClock
        date: FixedTime.date(clock.date)
        textColor: root.colors.text
        hours: root.clockHours
        anchors.horizontalCenter: parent.horizontalCenter
        y: Tokens.lockTopMargin
        opacity: root.contentOpacity
        layer.enabled: true
        layer.effect: TextShadow {}
    }

    Column {
        id: account
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: parent.bottom
            bottomMargin: Tokens.lockBottomMargin
        }
        opacity: root.contentOpacity
        spacing: Tokens.spacingSm

        // The user's message (Settings > Lock Screen > Show message when locked): plain text, at most two lines, cut with an
        // ellipsis; its whole text is its accessible name. A plain Text, not ElidedText: the lock draws the dark palette only, and
        // ElidedText's tooltip follows the user's appearance (tests/security/lock_palette.py); nothing hovers a lock's message.
        Text {
            visible: root.lockMessage !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, Tokens.lockMessageMaxWidth)
            textFormat: Text.PlainText
            text: root.lockMessage
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
            maximumLineCount: 2
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            color: root.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            layer.enabled: true
            layer.effect: TextShadow {}
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }

        // Avatar: the account picture (resolved by Lock), else the initials on a disc.
        AccountPicture {
            id: avatar
            visible: root.showUser
            anchors.horizontalCenter: parent.horizontalCenter
            name: root.shownName
            loginName: root.loginName
            source: VisualFixtures.active ? "" : root.frozenAvatar
            textColor: root.colors.text
            fillColor: Appearance.withAlpha(root.colors.fill, Tokens.lockAvatarFillOpacity)
        }

        Text {
            visible: root.showUser
            textFormat: Text.PlainText
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.shownName
            color: root.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyTitleSize
            font.weight: Tokens.lockNameWeight
            layer.enabled: true
            layer.effect: TextShadow {}
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }

        Item {
            id: fieldBox
            anchors.horizontalCenter: parent.horizontalCenter
            width: Tokens.lockFieldWidth
            height: Tokens.lockFieldHeight

            PasswordField {
                id: field
                x: 0
                width: parent.width
                height: parent.height
                enabled: root.inputEnabled
                busy: root.authenticating
                showSubmit: true
                // Radius 26 (docs/design-system.md section 12.16): a capsule on the 32 px field.
                radius: Tokens.lockFieldRadius
                fontSize: Tokens.typographyBodySize
                // A dark field on the Mist's near plane: white dots and caret, secondary placeholder centred, no focus ring:
                // the field always holds the keyboard here and its blinking caret is the cue (UI audit 2026-11-05 U23). No
                // layer or effect on the field: it renders and takes input whatever happens to the decoration.
                textColor: root.colors.text
                placeholderColor: root.colors.textSecondary
                placeholderAlignment: Text.AlignHCenter
                fillColor: Appearance.withAlpha(root.colors.shadow, Tokens.lockFieldFillOpacity)
                focusRing: false
                // Selection: the dark palette's accent behind dark accent-text dots (was the focus ring colour behind
                // white dots, 1.7-2.1:1).
                selectionColor: root.colors.accent
                selectedTextColor: root.colors.accentText
                onSubmitted: password => root.submitted(password)
                onEdited: root.edited()
                keyFilter: event => root.takesWakeKey(event)
                // Room for the layout's code at the start of the capsule.
                textInset: root.layoutLabel !== "" ? layoutMark.x + layoutMark.width + Tokens.spacingXs : Tokens.spacingMd
            }

            // The keyboard layout the password is typed in, when there are several: its code, as in the menu bar. A click takes the next
            // one (as Ctrl+Space, which works here); it never takes the keyboard from the field.
            Item {
                id: layoutMark
                objectName: "lockLayout"
                visible: root.layoutLabel !== ""
                x: Tokens.spacingXs
                width: Math.max(Tokens.densityMinHit, layoutCode.implicitWidth + 2 * Tokens.spacingXs)
                height: parent.height
                Accessible.role: Accessible.Button
                Accessible.name: qsTr("Keyboard layout: %1. Press to switch.").arg(root.layoutLabel)
                Accessible.onPressAction: root.nextLayout()

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width
                    height: Tokens.densityMinHit
                    radius: height / 2
                    color: Appearance.withAlpha(root.colors.text, Tokens.materialHoverOpacity)

                    // Under the pointer: at once, and a fade when it goes (docs/design-system.md section 8).
                    Rectangle {
                        objectName: "layoutHover"
                        anchors.fill: parent
                        radius: parent.radius
                        color: Appearance.withAlpha(root.colors.text, Tokens.materialHoverOpacity)
                        opacity: layoutArea.containsMouse ? 1 : 0
                        visible: opacity > 0
                        HoverFade on opacity {}
                    }
                }

                Text {
                    id: layoutCode
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: root.layoutLabel
                    color: root.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.lockMessageSize
                    font.weight: Tokens.typographyMenuWeight
                    Accessible.ignored: true
                }

                MouseArea {
                    id: layoutArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        root.nextLayout();
                        root.focusField();
                    }
                }
            }

            // The wrong-password cue: the field shakes, or under Reduce Motion its box dims and comes back (ShakeCue).
            ShakeCue {
                id: shakeAnimation
                target: field
                fadeTarget: fieldBox
            }
        }

        // One line under the field: the last error, else the Caps Lock hint (LockMessage: lock.messageSize; no layer or effect:
        // a failed shadow effect must never hide an error, R12 review; the Mist carries A2).
        LockMessage {
            anchors.horizontalCenter: parent.horizontalCenter
            message: root.message !== "" ? root.message : root.readerMessage
            capsLock: field.capsLock
            hint: root.readerReady ? qsTr("Or touch the fingerprint reader") : ""
            textColor: root.colors.text
        }

        // A notice such as "Crash recovery unavailable": the same line, never replaced, no layer or effect either.
        LockMessage {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.notice !== ""
            message: root.notice
            textColor: root.colors.text
        }
    }

    // Another person of this computer (ADR-0096): a foot capsule in the field's dark inset, the login screen's form. Tab reaches it from
    // the field, Space or Return press it; a letter goes to the field and takes the keyboard there, so a password can be typed from here too. A click leaves the
    // keyboard where it was.
    Item {
        id: changeUserButton
        objectName: "lockChangeUser"
        visible: root.canChangeUser && !root.releasing
        enabled: !root.changingUser && !root.authenticating
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: parent.bottom
            bottomMargin: Tokens.spacingLg
        }
        width: changeUserText.implicitWidth + 2 * Tokens.controlPushPadding
        height: Tokens.controlButtonHeight
        opacity: root.contentOpacity * (changeUserButton.enabled ? 1 : Tokens.materialDisabledOpacity)
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: qsTr("Change user: another person opens their session, this one stays locked")
        Accessible.focusable: true
        Accessible.onPressAction: if (changeUserButton.visible && changeUserButton.enabled)
            root.changeUser()

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)
                return;
            event.accepted = true;
            // The key that only woke the displays presses nothing.
            if (root.takesWakeKey(event))
                return;
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (!event.isAutoRepeat)
                    root.changeUser();
            } else if (event.text !== "") {
                // A password begun here goes on in the field, its first letter with it.
                root.focusField();
                field.type(event.text);
            }
        }
        // Never left with the keyboard once it cannot act.
        onEnabledChanged: if (!changeUserButton.enabled)
            root.focusField()

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Appearance.withAlpha(root.colors.shadow, Tokens.lockFieldFillOpacity)
        }

        Rectangle {
            objectName: "changeUserHover"
            anchors.fill: parent
            radius: height / 2
            color: Appearance.withAlpha(root.colors.text, changeUserArea.pressed ? Tokens.controlPressedOpacity : Tokens.materialHoverOpacity)
            opacity: changeUserArea.containsMouse ? 1 : 0
            visible: opacity > 0
            HoverFade on opacity {}
        }

        // The keyboard's ring, outside the capsule, in the lock face's own white (the login screen's foot).
        Rectangle {
            id: changeUserRing
            readonly property real ratio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
            anchors.fill: parent
            anchors.margins: -PixelGrid.ringRoom(Tokens.controlFocusOutline, Tokens.controlFocusGap, changeUserRing.ratio)
            radius: height / 2
            visible: changeUserButton.activeFocus
            color: "transparent"
            border.width: PixelGrid.stroke(Tokens.controlFocusOutline, changeUserRing.ratio)
            border.color: Appearance.withAlpha(root.colors.text, Tokens.lockFocusRingOpacity)
        }

        Text {
            id: changeUserText
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: root.changingUser ? qsTr("Opening the login screen…") : qsTr("Change User")
            color: root.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyMenuSize
            font.weight: Tokens.typographyMenuWeight
            Accessible.ignored: true
        }

        MouseArea {
            id: changeUserArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: {
                root.focusField();
                root.changeUser();
            }
        }
    }
}
