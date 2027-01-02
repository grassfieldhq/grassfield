pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "IconSource.js" as IconSource

// A permission alert of grassfield-portal (ADR-0035 D-5; docs/specs/system-dialogs.md section 2, AC1-AC3), in the one form of
// every alert (Grassfield.Ui's AlertFrame: docs/design-system.md section 12.10; the UI audit of 2026-12-09, section 10.5):
// panel.alertWidth wide, radius.alert, the Mist of the panel class drawn over the window's paper (an application window stays
// opaque, ADR-0002: the Mist without blur), the application's icon in the symbol frame at the top left (or the question's
// symbol in the text colour), the frontend's title in bold and its question and note left-aligned under it, then two capsule
// buttons of one width filling the row, "Don't Allow" and "Allow" (or the frontend's labels), one above the other when they do
// not fit side by side (AlertButtons). A window of its own, transparent outside the alert's corners, centred on the screen, or
// over the application's window when the frontend names one; one at a time (AccessAlerts.qml).
// - Return and Space press the button the person reached with Tab, whichever is drawn as the default (neither is for the camera and
//   screen capture, AC2). The keyboard starts on the alert, never on a button: a Return or a Space typed for another window
//   answers nothing (ADR-0035 5a-5 and its amendment). The frontend keeps a "no" as it keeps a "yes": both buttons wait alike.
// - Esc is "Don't Allow", at any time; so is the window closed by the compositor, once the alert is armed.
// - Each time the alert becomes the active window, no click, other key or close answers it for panelAlertArmMs, and a key pressed
//   meanwhile starts that time again (a click or a key meant for what was there before never answers it). So does, at any time,
//   a key that is not the alert's own: the alert is then as it opened, its choices too (Grassfield.Ui's AnswerGuard). An alert that gets
//   the keyboard late, the first time (it opened behind the lock, AC3, or under another window) or after a long time away
//   (the lock, the screen saver or another window came in front of it), takes the other keys only after a click in it, Tab once it
//   is armed, or a screen reader's press, which only ends the hold; the hint takes the buttons' place meanwhile, so the alert never
//   changes size.
Window {
    id: alert

    // Access (apps/portal/src/access.h).
    required property var host
    // AccessAlerts.qml.
    required property var manager
    required property int requestId
    // Access::toQml, with appIcon.
    required property var request

    readonly property bool hasDefault: alert.request.noDefault !== true
    readonly property string denyText: alert.request.denyLabel ? String(alert.request.denyLabel) : qsTr("Don’t Allow")
    readonly property string grantText: alert.request.grantLabel ? String(alert.request.grantLabel) : qsTr("Allow")
    // The choices' values by id.
    property var choiceValues: alert.initialChoices()
    property bool answered: false
    // False until armMs after the alert became the active window (again), or after the last key pressed meanwhile: clicks,
    // keys and a close answer nothing yet.
    readonly property bool armed: guard.armed
    property int armMs: Tokens.panelAlertArmMs
    property bool keysHeld: false
    property real shownAt: 0
    property bool everActive: false
    // When the alert last stopped being the active window, and when it was last pressed while a click answers nothing.
    property real inactiveSince: 0
    property real pressedAt: 0
    property bool testAnswered: false
    // The frontend's symbolic icon, shown when the application has no icon of its own.
    readonly property string symbol: !alert.request.appIcon && alert.request.icon ? String(alert.request.icon) : ""
    readonly property real pad: frame.pad
    readonly property real textInset: frame.textInset

    // ADR-0015: the alert draws its own frame; the compositor plugin draws no titlebar on it (config/hypr/grassfield/windows.lua,
    // gf-client-chrome-alert). The window is the alert: Hyprland rounds it to radius.alert (gf-access-alert-frame) and draws its
    // edge and shadow round that corner, so nothing transparent is left between the alert and its shadow (UI audit of 2026-12-12,
    // O4).
    property string gfChromeRole: "access-alert"

    title: String(alert.request.title)
    // The window's paper: the alert fills the window, whose corner the compositor cuts.
    color: Appearance.colors.windowBackground
    modality: alert.request.modal && alert.request.parented ? Qt.WindowModal : Qt.NonModal
    // One size, the content's: the alert is not resized.
    readonly property real contentHeight: frame.height
    width: Tokens.panelAlertWidth
    height: alert.contentHeight
    minimumWidth: Tokens.panelAlertWidth
    maximumWidth: Tokens.panelAlertWidth
    minimumHeight: alert.contentHeight
    maximumHeight: alert.contentHeight

    function initialChoices(): var {
        const values = {};
        const choices = alert.request.choices || [];
        for (let i = 0; i < choices.length; i++)
            values[choices[i].id] = choices[i].initial;
        return values;
    }

    // A choice changed in its control. One that does not count yet leaves the values as they were: given again, the control shows them.
    function choose(id: string, value: string): void {
        const counts = guard.chooses();
        const next = Object.assign({}, alert.choiceValues);
        if (counts)
            next[id] = value;
        alert.choiceValues = next;
    }

    function answer(grant: bool): void {
        if (alert.answered)
            return;
        alert.answered = true;
        const choices = [];
        const given = alert.request.choices || [];
        for (let i = 0; i < given.length; i++)
            choices.push({
                id: given[i].id,
                value: alert.choiceValues[given[i].id]
            });
        alert.host.answer(alert.requestId, grant, choices);
    }

    // The keyboard at the start: the alert, none of its buttons (Tab reaches them).
    // The alert's own item, not the scope: a scope gives the keyboard back to the button it had.
    function focusStart(): void {
        home.forceActiveFocus();
    }

    onVisibleChanged: {
        if (alert.visible && alert.shownAt === 0)
            alert.shownAt = Date.now();
    }

    onActiveChanged: {
        if (alert.active)
            alert.becameActive();
        else
            alert.becameInactive();
    }

    // Not the active window: nothing answers it until it is active again and armed from then (integrator re-review of
    // a4740a2, NIT 2: an armed alert stayed armed behind another window).
    function becameInactive(): void {
        alert.inactiveSince = Date.now();
        guard.stop();
    }

    function becameActive(): void {
        // A click or a key that made it the active window is not an answer, and the keyboard starts on the alert again (a
        // button that had it before would take a Space).
        guard.start();
        // Away long enough (since it opened, or since it was last active) and keys wait for a click or Tab: a Return meant for the
        // lock or for another window does not answer it once it is back (integrator review of e24ea5c, MINOR 1). A press in it
        // that made it active is that click, whether it came just before the activation or after (integrator nested pass of
        // 1745c0c, MINOR 2).
        const now = Date.now();
        const away = now - (alert.everActive ? alert.inactiveSince : alert.shownAt);
        alert.everActive = true;
        if (away > Tokens.filesPanelLateFocusMs && now - alert.pressedAt > alert.armMs)
            alert.keysHeld = true;
        if (!alert.keysHeld)
            alert.focusStart();
    }

    // Its time starts again, while it is the active window.
    function rearm(): void {
        if (alert.active)
            guard.start();
        else
            guard.stop();
    }

    // The hold ends, and only that: the buttons are back, none has the keyboard, and the alert is armed again from there.
    function endHold(): void {
        alert.keysHeld = false;
        alert.focusStart();
        alert.rearm();
    }

    // Closed by the compositor (no answer yet): "Don't Allow"; not yet armed, the close is refused (one meant for the window
    // before it).
    onClosing: close => {
        if (!alert.armed) {
            close.accepted = false;
            return;
        }
        alert.answer(false);
    }

    onFrameSwapped: {
        if (alert.manager.testAnswer === "" || alert.testAnswered)
            return;
        alert.testAnswered = true;
        Qt.callLater(() => alert.answer(alert.manager.testAnswer === "accept"));
    }

    // A button or a box reached with Tab.
    onActiveFocusItemChanged: guard.reached(alert.activeFocusItem)

    AnswerGuard {
        id: guard
        armMs: alert.armMs
        active: false
        onStrayed: {
            alert.choiceValues = alert.initialChoices();
            alert.focusStart();
        }
    }

    FocusScope {
        id: keys
        anchors.fill: parent
        focus: true
        Accessible.role: Accessible.Dialog
        Accessible.name: alert.title
        Accessible.description: [String(alert.request.subtitle), String(alert.request.body)].filter(t => t !== "").join(" ")

        // Return on one of the alert's boxes (ActivationKeys.handReturn): never an answer.
        function handleKey(key: int, autoRepeat: bool): bool {
            if (key !== Qt.Key_Return && key !== Qt.Key_Enter)
                return false;
            if (!guard.early())
                guard.moved();
            return true;
        }
        Keys.onEscapePressed: alert.answer(false)
        Keys.onPressed: event => {
            if (guard.refuses(event))
                event.accepted = true;
        }

        // Where the keyboard starts: it acts on nothing, so its keys go on to the alert's (above).
        Item {
            id: home
            focus: true
        }

        // The alert's form (AlertFrame: radius.alert, the panel Mist over the window's paper, its entrance).
        AlertFrame {
            id: frame
            paper: true
            windowCut: true

            Item {
                width: Tokens.panelAlertIconFrame
                height: Tokens.panelAlertIconFrame

                // A symbol of Grassfield's own (the passkeys' key), where the question is Grassfield's and no application's.
                AlertSymbol {
                    visible: name !== ""
                    name: String(alert.request.glyph ?? "")
                    color: Appearance.colors.text
                }

                // The application's icon (in its colours).
                Image {
                    readonly property bool wanted: alert.symbol === "" && !alert.request.glyph
                    visible: wanted
                    // Its tile, not its picture, begins where the text does, as in the shell's alerts.
                    x: -width * Tokens.iconModeSysPlateInset
                    anchors.verticalCenter: parent.verticalCenter
                    width: Tokens.panelAlertIconGlyph
                    height: Tokens.panelAlertIconGlyph
                    sourceSize: Qt.size(2 * Tokens.panelAlertIconGlyph, 2 * Tokens.panelAlertIconGlyph)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    source: wanted ? IconSource.url(alert.request.appIcon ? String(alert.request.appIcon) : "application-x-executable") : ""
                }

                // For an application the frontend could not name, the question's own symbol, in the text colour (the theme's grey
                // was 1.2:1 on the dark window; integrator nested pass of 1745c0c, MINOR 3).
                ThemeIcon {
                    visible: alert.symbol !== ""
                    x: -Tokens.panelAlertSymbolInset
                    anchors.verticalCenter: parent.verticalCenter
                    name: alert.symbol
                    size: Tokens.panelAlertIconGlyph
                    color: Appearance.colors.text
                }
            }

            Text {
                width: parent.width
                textFormat: Text.PlainText
                text: String(alert.request.title)
                visible: text !== ""
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.weight: Tokens.typographyTitleWeight
                wrapMode: Text.Wrap // a long word too: the end of a name is never out of the alert
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
            }

            Text {
                width: parent.width
                textFormat: Text.PlainText
                text: String(alert.request.subtitle)
                visible: text !== ""
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.weight: Tokens.typographySmallWeight
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
            }

            Text {
                width: parent.width
                textFormat: Text.PlainText
                text: String(alert.request.body)
                visible: text !== ""
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyCaptionLineHeight
            }

            // The frontend's choices: a pop-up with its label, or a check box.
            Repeater {
                model: alert.request.choices || []

                Column {
                    id: choice
                    required property var modelData
                    width: frame.width - 2 * frame.textInset
                    spacing: Tokens.spacingXs

                    Text {
                        visible: choice.modelData.options.length > 0
                        width: parent.width
                        textFormat: Text.PlainText
                        text: choice.modelData.label
                        color: Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyBodySize
                        wrapMode: Text.WordWrap
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.typographyBodyLineHeight
                    }

                    ComboBox {
                        visible: choice.modelData.options.length > 0
                        width: parent.width
                        accessibleName: choice.modelData.label
                        model: choice.modelData.options.map(o => ({
                                    id: o.id,
                                    text: o.label
                                }))
                        value: alert.choiceValues[choice.modelData.id] ?? ""
                        onPicked: id => alert.choose(choice.modelData.id, id)
                    }

                    CheckBox {
                        visible: choice.modelData.options.length === 0
                        width: parent.width
                        text: choice.modelData.label
                        checked: alert.choiceValues[choice.modelData.id] === "true"
                        onToggled: alert.choose(choice.modelData.id, checked ? "true" : "false")
                    }
                }
            }

            // The buttons, or while the keys are held the hint in their place: the alert keeps one size, so nothing moves under
            // the pointer when a hold starts or ends (integrator nested pass of 1745c0c, MINOR 4).
            footer: Item {
                id: footer
                width: parent.width
                height: Math.max(buttons.height, hint.implicitHeight)

                // Two capsules of one width side by side; when the wider label does not fit in half the row, one above the
                // other at the row's width (AlertButtons, the rule of every alert): the default button on top, and "Don't
                // Allow" on top where neither is the default (integrator nested pass of 1745c0c, MAJOR 1: "Ne pas autoriser"
                // pushed "Autoriser" out of the alert; re-review of a4740a2, MINOR 1).
                AlertButtons {
                    id: buttons
                    visible: !alert.keysHeld
                    width: parent.width
                    defaultOnTop: alert.hasDefault

                    Button {
                        id: denyButton
                        visible: alert.request.single !== true // something to read, with nothing to refuse
                        capsule: true
                        text: alert.denyText
                        onClicked: {
                            if (guard.answers())
                                alert.answer(false);
                        }
                    }

                    Button {
                        id: grantButton
                        capsule: true
                        primary: alert.hasDefault
                        text: alert.grantText
                        onClicked: {
                            if (guard.answers())
                                alert.answer(true);
                        }
                    }
                }

                Text {
                    id: hint
                    visible: alert.keysHeld
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    textFormat: Text.PlainText
                    text: qsTr("Click here or press Tab to answer.")
                    Accessible.ignored: true
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                    wrapMode: Text.WordWrap
                    lineHeightMode: Text.FixedHeight
                    lineHeight: Tokens.typographyCaptionLineHeight
                }
            }
        }
    }

    // Clicks wait until the alert is armed; while the keys are held, this takes them, and the first press in the alert ends the
    // hold, and only that (review of step 5a, M1: it once went on to the button under it), also before the alert is armed
    // (integrator nested pass of 1745c0c, MINOR 2: the click that made it active after the unlock did nothing, and it took
    // three); the alert is armed again from that press, so the second click of a double click answers nothing.
    Item {
        id: hold
        anchors.fill: parent
        z: 10
        visible: !alert.armed || alert.keysHeld
        focus: alert.keysHeld
        Accessible.ignored: !alert.keysHeld
        Accessible.role: Accessible.Button // button-ok: the whole alert, while its keys are held
        Accessible.name: hint.text
        Accessible.focusable: true
        Accessible.focused: hold.activeFocus
        Accessible.onPressAction: if (alert.keysHeld)
            alert.endHold()
        // Esc refuses, held or not. Tab ends the hold once the alert is armed; any other key is for another window.
        Keys.onPressed: event => {
            event.accepted = true;
            if (event.key === Qt.Key_Escape)
                alert.answer(false);
            else if (!guard.early() && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) && (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) === 0)
                alert.endHold();
        }

        // Taken, never passed on: a click that ends the hold or comes before the alert is armed is not an answer.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: {
                alert.pressedAt = Date.now();
                if (alert.keysHeld)
                    alert.endHold();
                else
                    alert.rearm();
            }
        }
    }
}
