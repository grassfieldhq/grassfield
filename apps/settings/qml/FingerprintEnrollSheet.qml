pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import Grassfield.Ui
import "Fingerprint.js" as Fingerprint

// Fingerprint & Security Key > Add Fingerprint… (ADR-0045 OC-0.7): the fingerprint glyph in a
// ring that fills with each touch the reader accepted, one line that says what to do next, Cancel, and Done once fprintd said
// the print is complete. fprintd does the work over D-Bus (systembus.h enrollFinger: Claim, EnrollStart, each EnrollStatus as
// Backend.progress, EnrollStop, Release); it asks polkit first, so Grassfield's polkit sheet may come up before the reader
// listens. Cancel, Esc and the window closing stop it (Backend.stopEnroll). The state machine is Fingerprint.js. Through
// SystemService, so never in a dev session.
// The first set-up is the same sheet (openSetup; audit 2, A11-57): the reader's software and the sign-in rules besides the finger, by
// Omarchy's helper for a desktop (Backend.setUpFingerprint), which says each step in a line.
Sheet {
    id: root

    required property var backend
    required property var system

    // The enrolment ended (done or not): the pane reads the fingers again.
    signal ended
    // The helper hands over to Omarchy's terminal set-up (a reader the computer keeps off until its owner agrees there).
    signal terminalRequested

    // The first set-up, not one more finger.
    property bool setup: false

    property var enrolment: null
    readonly property string tag: "fprint.enroll"
    readonly property bool running: Fingerprint.running(root.enrolment)
    readonly property bool done: root.enrolment !== null && root.enrolment.phase === "done"
    readonly property bool failed: root.enrolment !== null && root.enrolment.phase === "failed"

    title: root.setup ? qsTr("Set Up Fingerprint") : qsTr("Add a Fingerprint")
    confirmText: !root.failed ? qsTr("Done") : root.enrolment.message === "platform" ? qsTr("Open Terminal…") : qsTr("Try Again")
    confirmEnabled: root.done || root.failed
    showCancel: !root.done
    // Done closes; Try Again starts over with the same finger and keeps the sheet open.
    confirmHandler: () => {
        if (root.failed && root.enrolment.message === "platform") {
            root.terminalRequested();
            return "";
        }
        if (root.failed) {
            if (root.setup)
                root.beginSetup();
            else
                root.begin(root.enrolment.finger, root.enrolment.stages);
            return false;
        }
        return "";
    }

    // The right index finger first, as Omarchy's own set-up proposes.
    function openSetup(): void {
        root.setup = true;
        root.open();
        root.beginSetup();
    }

    function beginSetup(): void {
        root.enrolment = Fingerprint.startSetup(Fingerprint.FINGERS[0]);
        if (!root.backend.setUpFingerprint(root.enrolment.finger, root.tag))
            root.enrolment = Fingerprint.finish(root.enrolment, false, root.system.dev ? "" : qsTr("Another enrolment is still running."));
    }

    function openFor(finger: string, stages: int): void {
        root.setup = false;
        root.open();
        root.begin(finger, stages);
    }

    function begin(finger: string, stages: int): void {
        root.enrolment = Fingerprint.start(finger, stages);
        if (!root.system.act("add fingerprint", {op: "fprint.enroll", finger: finger}, root.tag))
            root.enrolment = Fingerprint.finish(root.enrolment, false, root.system.dev ? "" : qsTr("Another enrolment is still running."));
    }

    // "Right index finger".
    function fingerText(finger: string): string {
        return Fingerprint.NAMES[finger] !== undefined ? qsTranslate("Fingerprint", Fingerprint.NAMES[finger]) : finger;
    }

    // The line under the ring for a message key (Fingerprint.js); "the sensor" for the reader (ADR-0045 OC-0.5).
    function messageText(state: var): string {
        if (state === null)
            return "";
        switch (state.message) {
        case "packages":
            return qsTr("Installing the reader’s software. An administrator’s password is asked first.");
        case "verify":
            return qsTr("One more touch, to check that it is recognised.");
        case "verify-again":
            return qsTr("That touch was not recognised. Rest the same finger on the sensor again.");
        case "fast":
            return qsTr("A little slower: rest your finger on the sensor again.");
        case "secure":
            return qsTr("Turning your fingerprint on…");
        case "ready":
            return qsTr("Your fingerprint is ready: it unlocks this computer and approves administrator prompts.");
        case "no-reader":
            return qsTr("No fingerprint reader answers on this computer.");
        case "no-packages":
            return qsTr("The reader’s software could not be installed. Check the internet connection and install the waiting updates first.");
        case "no-match":
            return qsTr("The finger was not recognised, so nothing was turned on.");
        case "not-secured":
            return qsTr("The fingerprint is enrolled, but it could not be turned on. Your password still works everywhere.");
        case "platform":
            return qsTr("This computer keeps its reader off until you agree in Omarchy’s own set-up, which runs in Terminal.");
        case "place":
            return state.phase === "starting" ? qsTr("Getting the fingerprint reader ready…") : qsTr("Place your %1 on the sensor.").arg(root.fingerText(state.finger).toLowerCase());
        case "again":
            return qsTr("Lift your finger and rest it on the sensor again, a little differently each time.");
        case "edges":
            return qsTr("Adjust your grip to capture the edges of your fingerprint.");
        case "retry":
            return qsTr("That touch was not read. Rest your finger on the sensor again.");
        case "short":
            return qsTr("Swipe your finger across the whole sensor.");
        case "center":
            return qsTr("Centre your finger on the sensor.");
        case "remove":
            return qsTr("Lift your finger, then rest it on the sensor again.");
        case "completed":
            return qsTr("Your fingerprint is ready.");
        case "full":
            return qsTr("The fingerprint reader has no room for another print.");
        case "disconnected":
            return qsTr("The fingerprint reader was disconnected.");
        case "duplicate":
            return qsTr("This finger is already enrolled.");
        case "failed":
        case "unknown":
            return qsTr("The fingerprint could not be enrolled.");
        case "error":
            return state.reason !== "" ? qsTr("The fingerprint could not be enrolled: %1.").arg(state.reason) : qsTr("The fingerprint could not be enrolled.");
        }
        return "";
    }

    // Cancel, Esc: fprintd stops at its next quarter-second wait and releases the reader.
    // Whatever closes the sheet stops fprintd's enrolment, also one this sheet thinks over (its job may outlive what the sheet
    // saw; a no-op when none runs): a reader left claimed would enrol whoever touches it next as the owner (security review of
    // ADR-0045, M-1). Main.qml cancels the sheet when the window closes.
    onCanceled: {
        root.backend.stopEnroll();
        root.enrolment = null;
        root.ended();
    }
    onAccepted: {
        root.backend.stopEnroll();
        root.enrolment = null;
        root.ended();
    }

    Connections {
        target: root.backend
        // Only while it waits for an answer: a Backend answer is not handed to every row and sheet of the window (the audit's notes).
        enabled: root.shown || root.lastReason !== ""
        // A backend without the enrolment's progress (a test's) leaves the sheet waiting for its end.
        ignoreUnknownSignals: true

        function onProgress(tag: string, status: string): void {
            if (tag === root.tag && root.shown)
                root.enrolment = root.setup ? Fingerprint.setupStep(root.enrolment, status) : Fingerprint.step(root.enrolment, status);
        }

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === root.tag && root.shown)
                root.enrolment = Fingerprint.finish(root.enrolment, ok, root.lastReason);
            if (tag === root.tag)
                root.lastReason = "";
        }

        function onFailed(tag: string, reason: string): void {
            if (tag === root.tag)
                root.lastReason = reason;
        }
    }
    // failed(tag, reason) comes just before finished(tag, false, …).
    property string lastReason: ""

    // Built the first time the sheet opens, and kept (Sheet.bodyComponent).
    bodyComponent: Component {
        Column {
            spacing: Tokens.spacingMd

            Item {
                width: parent.width
                height: Tokens.settingsEnrollRingSize

                Shape {
                    id: ring
                    width: Tokens.settingsEnrollRingSize
                    height: Tokens.settingsEnrollRingSize
                    anchors.horizontalCenter: parent.horizontalCenter
                    preferredRendererType: Shape.CurveRenderer
                    readonly property real stroke: Tokens.settingsEnrollRingStroke

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)
                        strokeWidth: ring.stroke
                        capStyle: ShapePath.RoundCap

                        PathAngleArc {
                            centerX: ring.width / 2
                            centerY: ring.height / 2
                            radiusX: (ring.width - ring.stroke) / 2
                            radiusY: radiusX
                            startAngle: 0
                            sweepAngle: 360
                        }
                    }

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: root.failed ? Appearance.colors.danger : Appearance.colors.accent
                        strokeWidth: ring.stroke
                        capStyle: ShapePath.RoundCap

                        PathAngleArc {
                            centerX: ring.width / 2
                            centerY: ring.height / 2
                            radiusX: (ring.width - ring.stroke) / 2
                            radiusY: radiusX
                            startAngle: -90
                            sweepAngle: 360 * Fingerprint.progress(root.enrolment)

                            Behavior on sweepAngle {
                                NumberAnimation {
                                    duration: Appearance.duration(Tokens.motionNormal)
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Appearance.curve
                                }
                            }
                        }
                    }
                }

                Icon {
                    anchors.centerIn: ring
                    name: "fingerprint"
                    size: Tokens.settingsEnrollGlyphSize
                    color: root.done ? Appearance.colors.accentInk : Appearance.colors.textSecondary
                }

                Spinner {
                    visible: root.enrolment !== null && ["starting", "installing", "securing"].indexOf(root.enrolment.phase) >= 0
                    anchors.right: ring.left
                    anchors.rightMargin: Tokens.spacingMd
                    anchors.verticalCenter: ring.verticalCenter
                }
            }

            Text {
                textFormat: Text.PlainText
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                text: root.messageText(root.enrolment)
                color: root.failed ? Appearance.colors.danger : Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }
        }
    }
}
