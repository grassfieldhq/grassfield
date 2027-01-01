pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Grassfield.Ui

// One banner (N2-N5): material card, hover pauses the timeout (the timer lives in Notifications)
// and shows the close button, a drag to the right beyond 30 % of the width dismisses, a click
// runs the default action. Fields come from the banner model row.
Item {
    id: root

    required property string key
    property int nid: -1
    property string appName: ""
    property string appIcon: ""
    property string image: ""
    property string summary: ""
    property string bodyHtml: ""
    property real time: 0
    property int urgency: 1
    property string actionsJson: "[]"
    property string origin: ""
    property string replyTo: ""
    // Set by the stack: the banner is on its way out (the model already dropped it). It takes no input then, and its
    // hover no longer holds a timer (a banner of the same key may already be in the stack).
    property bool leaving: false
    // The exit's slide (the stack's remove transition), added to the card's own offset.
    property real exitSlide: 0
    // How far the close button stands out of the card's top-left corner (the stack's, on whole device pixels).
    property real closeOverhang: Tokens.notificationCloseSize / 3

    readonly property Item cardItem: card
    // The image as the app's preview setting allows it (the icon tile's stand-in or the trailing thumbnail).
    readonly property string shownImage: Notifications.imageFor(root.image, root.appName)
    // The area of the output whose backdrop the card's glass is judged over (Material.backdropRect; set by the stack).
    property alias backdropRect: material.backdropRect
    readonly property bool hovered: hover.hovered
    // Its field has the keyboard (Notifications.replyKey).
    readonly property bool replying: Notifications.replyKey === root.key
    onReplyingChanged: {
        if (replying)
            content.focusReply();
        else if (content.replyField)
            content.replyField.focus = false;
    }
    // Hover, a drag, an answer being typed or on its way pauses this notification's expiry timer.
    readonly property bool held: hovered || drag.active || replying || content.replySending
    // Entrance offset (slides in from the right edge, R-7.7). Under Reduce Motion the banner fades in where it stands instead
    // (R-7.3; ADR-0039 step 5).
    property real slide: Appearance.reduceMotion ? 0 : Tokens.notificationBannerWidth
    property real entrance: Appearance.reduceMotion ? 0 : 1

    width: Tokens.notificationBannerWidth
    height: card.height

    Accessible.role: Accessible.AlertMessage
    Accessible.name: Notifications.summaryFor(summary, appName) !== "" ? Notifications.summaryFor(summary, appName) : appName
    Accessible.description: origin !== "" ? qsTr("%1 on %2").arg(appName).arg(origin) : appName
    // What a click on the banner outside its buttons does, for assistive technologies too (A11Y-09).
    Accessible.onPressAction: root.press()

    // The default action or the sender's application, or the field when an answer is all it takes.
    function press(): void {
        if (Notifications.clickAnswers(root.key))
            Notifications.beginReply(root.key);
        else
            Notifications.activateDefault(root.key);
    }

    Component.onCompleted: {
        slide = 0;
        entrance = 1;
        Qt.callLater(root.speak);
    }
    // Said when it arrives (R-8.2; A8-03): a banner is born on screen, so its role alone tells a screen reader nothing, and it is gone
    // five seconds later. Once per notification, in the words the card shows (what the person hides from previews stays hidden).
    readonly property bool speechReady: Notifications.speechReady
    onSpeechReadyChanged: root.speak()
    function speak(): void {
        if (!root.leaving && Notifications.takeSpeech(root.key))
            root.Accessible.announce(Notifications.spokenOf([root.origin !== "" ? qsTr("%1 on %2").arg(root.appName).arg(root.origin) : content.sender, content.summary !== "" ? content.summary : root.appName, content.body]), Accessible.Assertive);
    }

    enabled: !leaving
    onLeavingChanged: {
        if (leaving && replying)
            Notifications.endReply(true);
    }
    onHeldChanged: {
        if (!leaving)
            Notifications.holdBanner(key, held);
    }

    Behavior on entrance {
        enabled: Appearance.reduceMotion
        NumberAnimation {
            duration: Appearance.duration(Tokens.motionNormal)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curve
        }
    }

    // A banner slides in on the panel motion (ADR-0039 Q6, step 20).
    Behavior on slide {
        enabled: !Appearance.reduceMotion
        NumberAnimation {
            duration: Appearance.duration(Tokens.motionPanel)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curvePanel
        }
    }

    HoverHandler {
        id: hover
    }

    Item {
        id: card
        x: root.slide + dragX + root.exitSlide
        width: root.width
        height: content.implicitHeight + 2 * Tokens.spacingMd
        opacity: root.entrance * (1 - Math.min(1, Math.max(0, dragX / root.width)))

        property real dragX: 0

        Material {
            id: material
            mistClass: "notification"
            anchors.fill: parent
            radius: Tokens.radiusBanner
        }

        NotificationContent {
            id: content
            x: Tokens.spacingMd
            y: Tokens.spacingMd
            width: parent.width - 2 * Tokens.spacingMd
            summary: Notifications.summaryFor(root.summary, root.appName)
            appName: root.appName
            // A timer that rings is no trouble: its title keeps the text's colour.
            urgency: Notifications.isAlarm(root.key) ? 1 : root.urgency
            actionsJson: Notifications.actionsFor(root.actionsJson, root.appName)
            live: root.nid >= 0 || Notifications.isAlarm(root.key)
            body: Notifications.bodyFor(root.bodyHtml, root.appName)
            timeText: Notifications.timeFor(root.time)
            iconSource: Notifications.appIconSource(root.shownImage, Notifications.appIconFor(root.appIcon, root.appName)) || Notifications.senderIcon(root.key)
            sender: Notifications.senderName(root.key, root.appName)
            josesScarf: Notifications.josesScarf(root.key)
            imageSource: Notifications.thumbnailSource(root.shownImage)
            origin: root.origin
            replyTo: Notifications.answerable(root.replyTo, root.appName) ? root.replyTo : ""
            replyDraft: () => Notifications.drafts[root.key] || ""
            replySending: Notifications.sending[root.key] !== undefined
            onActionTriggered: actionId => Notifications.invokeAction(root.key, actionId)
            onReplyEntered: Notifications.beginReply(root.key)
            onReplyEdited: text => Notifications.drafts[root.key] = text
            onReplySent: text => Notifications.reply(root.key, text)
            onReplyLeft: Notifications.endReply(true)
        }

        // Click anywhere outside the buttons and the field.
        TapHandler {
            longPressThreshold: 0
            acceptedButtons: Qt.LeftButton
            onTapped: root.press()
        }

        DragHandler {
            id: drag
            target: null
            xAxis.enabled: true
            yAxis.enabled: false
            onTranslationChanged: card.dragX = Math.max(0, translation.x)
            onActiveChanged: {
                if (active)
                    return;
                if (card.dragX > root.width * Tokens.notificationDismissFraction)
                    Notifications.dismissBanner(root.key);
                else if (Appearance.reduceMotion)
                    card.dragX = 0;  // back in place at once, no glide (ADR-0039 step 6)
                else
                    release.start();
            }
        }

        NumberAnimation {
            id: release
            target: card
            property: "dragX"
            to: 0
            duration: Appearance.duration(Tokens.motionFast)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.curve
        }

        // Close button, top-left corner, only on hover: the banner's tinted badge with the shared compact icon button on it, round,
        // the one close symbol (UI audit of 2026-12-12, K3 and K14: a 20 px disc of its own).
        Item {
            id: close
            x: -root.closeOverhang
            y: -root.closeOverhang
            width: Tokens.notificationCloseSize
            height: width
            opacity: root.hovered ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: Appearance.duration(Tokens.motionFast)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curve
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: Appearance.withAlpha(Appearance.mistTintOn(Screen.name, Appearance.dark), Appearance.fixedMistAlpha(Tokens.notificationCloseTintOpacity))
                // One device pixel at every scale (UI audit 2026-11-05 U37).
                border.width: PixelGrid.hairline(PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
                border.color: Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity * Tokens.notificationCloseBorderScale)
            }

            ToolButton {
                anchors.fill: parent
                compact: true
                capsule: true
                dimsWithWindow: false
                focusPolicy: Qt.NoFocus
                enabled: close.opacity > 0
                iconName: "close-glyph"
                accessibleName: qsTr("Dismiss notification")
                // The banner's surface is as large as the banner: a tooltip would be cut by it.
                tooltip: ""
                onClicked: Notifications.dismissBanner(root.key)
            }
        }
    }
}
