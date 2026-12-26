import QtQuick
import QtTest
import "../../shell/platform/PanelRotation.js" as Rotation

// The picture turned with the computer (audit 2, A11-41): the sensor's words, the panel that may turn, the request sent to Hyprland.
TestCase {
    name: "PanelRotation"

    readonly property var laptop: ({name: "eDP-1", width: 1920, height: 1080, refreshRate: 60.001, x: 0, y: 0, scale: 1.5, transform: 0, disabled: false, description: "BOE 0x0A1B"})

    function test_lines() {
        compare(Rotation.readLine("=== Has accelerometer (orientation: normal, tilt: vertical)"), {present: true, orientation: "normal"});
        compare(Rotation.readLine("=== Has accelerometer (orientation: undefined)"), {present: true, orientation: ""}, "lying flat: nothing to follow yet");
        compare(Rotation.readLine("    Accelerometer orientation changed: left-up"), {present: true, orientation: "left-up"});
        compare(Rotation.readLine("    Accelerometer orientation changed: undefined"), null, "flat on a table keeps the last one");
        compare(Rotation.readLine("=== No accelerometer"), {present: false, orientation: ""});
        compare(Rotation.readLine("--- iio-sensor-proxy vanished, waiting for it to appear"), {present: false, orientation: ""});
        for (const other of ["    Waiting for iio-sensor-proxy to appear", "+++ iio-sensor-proxy appeared", "=== No ambient light sensor", "    Tilt changed: vertical", ""])
            compare(Rotation.readLine(other), null);
    }

    function test_panel() {
        compare(Rotation.panel([laptop]), laptop);
        compare(Rotation.panel([laptop, {name: "HDMI-A-1", disabled: false}]), null, "another display is on");
        compare(Rotation.panel([laptop, {name: "HDMI-A-1", disabled: true}]), laptop);
        compare(Rotation.panel([{name: "DP-1"}]), null, "no built-in panel");
        compare(Rotation.panel([null]), null);
        compare(Rotation.panel(undefined), null);
    }

    function test_request() {
        compare(Rotation.request(laptop, 1), "function() local rule = { output = \"eDP-1\", mode = \"1920x1080@60.00\", position = \"0x0\", scale = 1.500000, transform = 1 }"
            + " local d = package.loaded[\"grassfield.displays\"] for _, k in ipairs({ \"eDP-1\", \"desc:BOE 0x0A1B\" }) do if d and d.icc and d.icc[k] then rule.icc = d.icc[k] end end pcall(hl.monitor, rule)"
            + " pcall(hl.config, { input = { touchdevice = { transform = 1 }, tablet = { transform = 1 } } }) end");
        // A description that could end the text is left out, the connector stays.
        verify(Rotation.request(Object.assign({}, laptop, {description: "x\" }) os.exit("}), 1).indexOf("ipairs({ \"eDP-1\" })") > 0);
        compare(Rotation.request(laptop, 4), "");
        compare(Rotation.request(null, 1), "");
        compare(Rotation.request(Object.assign({}, laptop, {name: "eDP-1\" }) os.exit("}), 1), "");
        compare(Rotation.request(Object.assign({}, laptop, {scale: undefined}), 1), "");
        compare(Rotation.request(Object.assign({}, laptop, {width: 0}), 1), "");
    }
}
