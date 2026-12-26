import QtQuick
import QtTest
import "../../shell/platform/LayerWait.js" as LayerWait

// Shell layer: what is chosen in a menu waits for the menu's surface to be gone (shell/platform/LayerWait.js, S1-06).
TestCase {
    name: "LayerWait"

    readonly property string overlay: "grassfield-overlay"

    function test_track() {
        let open = Object.create(null);
        open = LayerWait.track(open, "openlayer", overlay);
        verify(LayerWait.mapped(open, overlay));
        verify(!LayerWait.mapped(open, "grassfield-dock"));
        open = LayerWait.track(open, "openlayer", overlay); // on a second display
        open = LayerWait.track(open, "closelayer", overlay);
        verify(LayerWait.mapped(open, overlay), "one is left");
        open = LayerWait.track(open, "closelayer", overlay);
        verify(!LayerWait.mapped(open, overlay));
        open = LayerWait.track(open, "closelayer", overlay); // mapped before the shell read events
        open = LayerWait.track(open, "openlayer", overlay);
        verify(LayerWait.mapped(open, overlay), "never below none");
        verify(LayerWait.track(open, "openwindow", overlay) === open);
        verify(!LayerWait.mapped(open, "constructor"));
    }

    // A menu that takes longer than one timer to go: nothing runs while it is there, and it does not wait for ever.
    function test_waitsWhileItIsThere() {
        const open = LayerWait.track(Object.create(null), "openlayer", overlay);
        for (let round = 1; round < LayerWait.ROUNDS; round++)
            verify(LayerWait.waitsMore(open, overlay, round), String(round));
        verify(!LayerWait.waitsMore(open, overlay, LayerWait.ROUNDS));
        verify(!LayerWait.waitsMore(LayerWait.track(open, "closelayer", overlay), overlay, 1), "gone: at once");
    }

    // Every place that waits uses it.
    function test_wiring() {
        const read = path => {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl("../../shell/" + path), false);
            xhr.send();
            return xhr.responseText;
        };
        const compositor = read("platform/Compositor.qml");
        verify(/openLayers = LayerWait\.track\(root\.openLayers, event\.name, event\.data\)/.test(compositor));
        verify(/if \(root\.waitsForLayer\(root\.pendingActivation \? root\.pendingActivation\.namespace : "", \+\+layerWaitTimer\.round\)\)/.test(compositor));
        verify(/if \(Compositor\.waitsForLayer\(root\.surfaceNamespace, \+\+layerWait\.round\)\)/.test(read("switcher/Switcher.qml")));
        verify(/Compositor\.runAfterLayer\("grassfield-overlay", run\)/.test(read("services/Media.qml")));
        verify(read("services/Media.qml").indexOf("dockMenuLayerWait") < 0, "no wait of its own");
    }
}
