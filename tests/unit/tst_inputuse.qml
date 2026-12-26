import QtQuick
import QtTest
import "../../shell/services/InputUse.js" as Logic

// Who uses the microphone and the camera (A10-14), from PipeWire's links as InputUse.qml gives them.
TestCase {
    name: "InputUse"

    readonly property var mic: ({name: "alsa_input.pci-0000_00_1f.3.analog-stereo", audio: true, video: false, sink: false, stream: false})
    readonly property var camera: ({name: "v4l2_input.pci-0000_00_14.0-usb-0_8_1.0", audio: false, video: true, sink: false, stream: false})
    readonly property var speakers: ({name: "alsa_output.pci-0000_00_1f.3.analog-stereo", audio: true, video: false, sink: true, stream: false})
    readonly property var share: ({name: "xdg-desktop-portal-hyprland", audio: false, video: true, sink: false, stream: false})

    function stream(id, props, isStream) {
        return {id: id, stream: isStream !== false, props: props || {}};
    }

    function test_aProgramThatListensOrLooks() {
        compare(Logic.streams([{source: mic, target: stream(7)}]), [{kind: "microphone", id: 7}]);
        // A camera's reader has a class Quickshell does not name: it is no "stream" there.
        compare(Logic.streams([{source: camera, target: stream(8, {}, false)}]), [{kind: "camera", id: 8}]);
        compare(Logic.streams([{source: mic, target: stream(7)}, {source: camera, target: stream(8)}, {source: mic, target: stream(7)}]).length, 2, "each once");
    }

    function test_whatIsNoListening() {
        compare(Logic.streams([{source: speakers, target: stream(7)}]), [], "a visualizer hears the output, not the person");
        compare(Logic.streams([{source: share, target: stream(7)}]), [], "a shared screen has its own indicator");
        compare(Logic.streams([{source: Object.assign({}, mic, {stream: true}), target: stream(7)}]), [], "what a program plays");
        compare(Logic.streams([{source: mic, target: stream(7, {"node.link-group": "filter-chain-1"})}]), [], "a noise filter itself");
        compare(Logic.streams([{source: mic, target: stream(7, {"stream.monitor": "true"})}]), [], "a level meter");
        compare(Logic.streams([{source: mic, target: stream(7, {}, false)}]), [], "a device linked to a device");
        compare(Logic.streams([{source: null, target: stream(7)}, null, undefined]), []);
        compare(Logic.streams(undefined), []);
    }

    function test_programs() {
        const uses = [{kind: "microphone", program: "Firefox"}, {kind: "microphone", program: "Firefox"}, {kind: "camera", program: "Zoom"}, {kind: "microphone", program: "Notes"}];
        compare(Logic.programs(uses, "microphone"), ["Firefox", "Notes"]);
        compare(Logic.programs(uses, "camera"), ["Zoom"]);
        compare(Logic.programs([], "camera"), []);
    }
}
