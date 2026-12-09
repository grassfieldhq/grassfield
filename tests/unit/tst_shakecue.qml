import QtQuick
import QtTest
import Grassfield.Ui

// The wrong-password cue of the lock face (Grassfield.Ui ShakeCue; ADR-0071, docs/design-system.md section 8; cahier des charges
// R-7.3): the field shakes sideways, or under Reduce Motion it does not move and its box dims to lock.failureFadeOpacity and comes
// back within motion.reducedMax (the login screen's form, always). A cue that does not rest on colour.
Item {
    id: top
    width: 400
    height: 100

    Item {
        id: box
        width: Tokens.lockFieldWidth
        height: Tokens.lockFieldHeight

        Rectangle {
            id: field
            x: 0
            width: parent.width
            height: parent.height
        }
    }

    ShakeCue {
        id: cue
        target: field
        fadeTarget: box
    }

    TestCase {
        name: "ShakeCue"
        when: windowShown

        function cleanup() {
            cue.shake.stop();
            cue.fade.stop();
            field.x = 0;
            box.opacity = 1;
            Appearance.reduceMotion = false;
        }

        function test_reduceMotionFadesAndDoesNotMove() {
            Appearance.reduceMotion = true;
            cue.restart();
            verify(cue.fade.running && !cue.shake.running);
            let lowest = 1;
            let moved = false;
            const started = Date.now();
            while (cue.fade.running && Date.now() - started < 1000) {
                wait(5);
                lowest = Math.min(lowest, box.opacity);
                moved = moved || field.x !== 0;
            }
            verify(!cue.fade.running, "the fade ends");
            verify(Date.now() - started <= Tokens.motionReducedMax + 150, "within motion.reducedMax (and the test's own frames)");
            verify(!moved, "nothing moves under Reduce Motion");
            verify(lowest < 1, "the box dims: " + lowest);
            verify(lowest >= Tokens.lockFailureFadeOpacity - 0.01, "to lock.failureFadeOpacity at most");
            compare(box.opacity, 1, "and comes back");
            compare(field.x, 0);
        }

        function test_shakeMovesTheFieldAndBringsItBack() {
            Appearance.reduceMotion = false;
            cue.restart();
            verify(cue.shake.running && !cue.fade.running);
            let widest = 0;
            const started = Date.now();
            while (cue.shake.running && Date.now() - started < 2000) {
                wait(5);
                widest = Math.max(widest, Math.abs(field.x));
            }
            verify(!cue.shake.running);
            verify(widest > 0 && widest <= Tokens.lockShakeDistance + 0.01, "a sideways shake of lock.shakeDistance: " + widest);
            compare(field.x, 0, "back in place");
            compare(box.opacity, 1, "no fade with motion");
        }

        // A fade cut short by a second failure starts again from a full box.
        function test_restartDuringTheFade() {
            Appearance.reduceMotion = true;
            cue.restart();
            wait(20);
            cue.restart();
            tryVerify(() => !cue.fade.running, 1000);
            compare(box.opacity, 1);
        }
    }
}
