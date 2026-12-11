import QtQuick
import QtTest
import Grassfield.Ui

// A panel's way in and out (shell/platform/PanelMotion.qml; docs/design-system.md section 8, lot D; cahier des charges R-7.3,
// R-7.7): the exit lasts motion.normal on the exit curve, back towards the edge or by a fade; under Reduce Motion it is a fade
// within motion.reducedMax; the panel takes no input from the moment it closes and stays present (mapped, loaded) until the exit
// has ended; opened again meanwhile it comes back from where it is. The windows' wiring is tests/shell/panel_exit_wiring.sh.
TestCase {
    id: testCase
    name: "PanelMotion"
    when: windowShown

    // Timers are coarse under load: an exit is judged with this much room either side.
    readonly property int slack: 60

    // The real file, made outside its module directory (whose qmldir names singletons that need Quickshell, as tst_notifthumb).
    property string source: ""

    function initTestCase() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../shell/platform/PanelMotion.qml"), false);
        xhr.send();
        source = xhr.responseText;
        verify(source.indexOf("QtObject {") > 0);
    }

    SignalSpy {
        id: finishedSpy
        signalName: "finished"
    }

    function make(props) {
        made.push(Qt.createQmlObject(source, testCase, Qt.resolvedUrl("panelmotion-standalone/PanelMotion.qml")));
        const m = made[made.length - 1];
        verify(m !== null);
        // createQmlObject takes no initial properties: set them, then start again as a panel made with them starts.
        for (const k in (props || {}))
            m[k] = props[k];
        m.enterMotion.stop();
        m.exitMotion.stop();
        m.presence = 0;
        if (m.shown)
            m.comeIn();
        finishedSpy.clear();
        finishedSpy.target = m;
        return m;
    }

    property var made: []

    function cleanup() {
        for (const m of made)
            m.destroy();
        made = [];
        Appearance.reduceMotion = false;
    }

    function test_theRoles() {
        const m = make({enter: "none"});
        compare(m.exitDuration, Tokens.motionNormal, "the exit lasts motion.normal");
        compare(Tokens.motionNormal, 220, "220 on the scale: the exits'");
        compare(m.exitCurve, Tokens.motionCurveExit, "on the exit curve");
        compare(m.exitMotion.easing.bezierCurve.slice(0, 4), Tokens.motionCurveExit.slice(0, 4), "the exit animation takes it");
        compare(m.exitMotion.easing.type, Easing.BezierSpline);
        compare(make({enter: "panel"}).enterDuration, Tokens.motionPanel, "a panel comes in over motion.panel");
        compare(make({enter: "fade"}).enterDuration, Tokens.motionFast, "a fade in over motion.fast");
        compare(make({enter: "none"}).enterDuration, 0, "a popover is there at once");
    }

    function test_thePanelCurveOnTheWayIn() {
        const m = make({enter: "panel"});
        compare(m.enterMotion.easing.bezierCurve.slice(0, 4), Tokens.motionCurvePanel.slice(0, 4));
        Appearance.reduceMotion = true;
        compare(m.enterMotion.easing.bezierCurve.slice(0, 4), Tokens.motionCurveStandard.slice(0, 4), "under Reduce Motion a fade on the standard curve");
    }

    function test_appearsAtOnce() {
        const m = make({enter: "none", fades: true});
        compare(m.presence, 1);
        compare(m.opacity, 1);
        verify(m.present && m.interactive && !m.leaving);
    }

    function test_noInputFromTheMomentItCloses() {
        const m = make({enter: "none"});
        m.shown = false;
        compare(m.interactive, false, "a leaving panel takes nothing");
        compare(m.present, true, "it is still mapped and drawn");
        compare(m.leaving, true);
        verify(m.presence > 0.9, "the exit has only started: " + m.presence);
    }

    function test_presentUntilTheExitEnds() {
        const m = make({enter: "none"});
        const start = Date.now();
        m.shown = false;
        verify(m.exitMotion.running);
        compare(m.exitMotion.duration, Tokens.motionNormal);
        wait(Tokens.motionNormal / 2);
        verify(m.present, "half way: still present");
        verify(m.away > 0 && m.away < 1, "on its way to the edge: " + m.away);
        compare(m.opacity, 1, "a sliding panel does not fade");
        verify(m.blurred, "the blur follows a sliding panel to its edge");
        tryCompare(m, "present", false, 2000);
        const took = Date.now() - start;
        verify(took >= Tokens.motionNormal - slack, "the exit took " + took + " ms");
        compare(m.presence, 0);
        compare(m.away, 1, "at its edge");
        compare(finishedSpy.count, 1, "finished once");
    }

    function test_aCentredPanelFades() {
        const m = make({enter: "none", fades: true});
        m.shown = false;
        compare(m.blurred, false, "a fade's blur goes as it starts (it never outlives the Mist)");
        wait(Tokens.motionNormal / 2);
        compare(m.away, 0, "it does not move");
        verify(m.opacity > 0 && m.opacity < 1, "it fades: " + m.opacity);
        tryCompare(m, "present", false, 2000);
        compare(m.opacity, 0);
    }

    function test_reduceMotionIsAShortFade() {
        Appearance.reduceMotion = true;
        const m = make({enter: "panel"});
        tryCompare(m, "presence", 1, 1000);
        compare(m.slides, false);
        const start = Date.now();
        m.shown = false;
        verify(m.exitMotion.duration <= Tokens.motionReducedMax, "within motion.reducedMax: " + m.exitMotion.duration);
        compare(m.away, 0, "nothing slides");
        compare(m.blurred, false);
        tryCompare(m, "present", false, 1000);
        verify(Date.now() - start < Tokens.motionNormal + slack, "shorter than the exit it stands for");
        compare(m.opacity, 0);
        compare(m.away, 0);
    }

    function test_openedAgainDuringTheExitComesBack() {
        const m = make({enter: "panel"});
        tryCompare(m, "presence", 1, 3000);
        m.shown = false;
        wait(Tokens.motionNormal / 2);
        const p = m.presence;
        verify(p > 0 && p < 1, "mid-exit: " + p);
        m.shown = true;
        verify(Math.abs(m.presence - p) < 0.1, "no jump: " + p + " -> " + m.presence);
        verify(!m.exitMotion.running && m.enterMotion.running, "the way in runs from there");
        compare(m.interactive, true);
        tryCompare(m, "presence", 1, 3000);
        wait(Tokens.motionNormal);
        compare(finishedSpy.count, 0, "the exit never finished");
        verify(m.present);
    }

    function test_closedDuringTheWayIn() {
        const m = make({enter: "panel"});
        wait(Tokens.motionPanel / 4);
        verify(m.presence > 0 && m.presence < 1.1, "on the way in: " + m.presence);
        m.shown = false;
        verify(m.exitMotion.running && !m.enterMotion.running);
        compare(m.interactive, false);
        tryCompare(m, "present", false, 2000);
        compare(finishedSpy.count, 1);
    }

    function test_closedBeforeAnything() {
        const m = make({enter: "none", shown: false});
        compare(m.present, false);
        compare(m.presence, 0);
    }
}
