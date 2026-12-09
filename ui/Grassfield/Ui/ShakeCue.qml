import QtQuick

// The wrong-password cue of the lock face's password field (docs/design-system.md section 8, "Wrong password"; cahier des charges
// R-7.3), shared by the lock screen (shell/security/lock/LockView.qml) and the login screen (packaging/greetd/ui), ADR-0071's
// amendment of the shared lock face. A cue that does not rest on colour: the field shakes sideways (lock.shakeDistance, four legs
// of lock.shakeDuration, the outer ones half as long), or under Reduce Motion it does not move and dims to
// lock.failureFadeOpacity and back within motion.reducedMax (R-7.3: a fade of at most 100 ms). The login screen always draws the
// Reduce Motion form (it has no setting to turn it off).
// Display only: it moves `target` (an item whose x is free, the field inside its box) or fades `fadeTarget` (an item whose
// opacity nothing else binds, the field's box), and reaches neither the field's text, nor its focus, nor its input.
QtObject {
    id: root

    property Item target: null
    property Item fadeTarget: null

    function restart(): void {
        root.shake.stop();
        root.fade.stop();
        if (root.fadeTarget !== null)
            root.fadeTarget.opacity = 1;
        if (Appearance.reduceMotion)
            root.fade.start();
        else
            root.shake.start();
    }

    readonly property SequentialAnimation shake: SequentialAnimation {
        NumberAnimation {
            target: root.target
            property: "x"
            to: -Tokens.lockShakeDistance
            duration: Tokens.lockShakeDuration / 2
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: root.target
            property: "x"
            to: Tokens.lockShakeDistance
            duration: Tokens.lockShakeDuration
            easing.type: Easing.InOutQuad
        }
        NumberAnimation {
            target: root.target
            property: "x"
            to: -Tokens.lockShakeDistance / 2
            duration: Tokens.lockShakeDuration
            easing.type: Easing.InOutQuad
        }
        NumberAnimation {
            target: root.target
            property: "x"
            to: 0
            duration: Tokens.lockShakeDuration / 2
            easing.type: Easing.OutQuad
        }
    }

    readonly property SequentialAnimation fade: SequentialAnimation {
        NumberAnimation {
            target: root.fadeTarget
            property: "opacity"
            to: Tokens.lockFailureFadeOpacity
            duration: Tokens.motionReducedMax / 2
        }
        NumberAnimation {
            target: root.fadeTarget
            property: "opacity"
            to: 1
            duration: Tokens.motionReducedMax / 2
        }
    }
}
