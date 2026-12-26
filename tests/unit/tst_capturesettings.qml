import QtQuick
import QtTest
import Grassfield.Ui

// The capture suite's schema keys (ADR-0066 D-11, slice B18): each key's default, enum and description in the schema, and the
// generated contract (ui/Grassfield/Ui/SettingsContract.js) that every reader shares.
TestCase {
    name: "CaptureSettings"

    // key -> [type, default, enum or null]
    readonly property var keys: ({
            "rememberSelection": ["boolean", true, null],
            "timer": ["string", "none", ["none", "3", "5", "10"]],
            "showThumbnail": ["boolean", true, null],
            "thumbnailSeconds": ["integer", 5, null],
            "thumbnailSide": ["string", "right", ["right", "left"]],
            "hideDesktopIcons": ["boolean", false, null],
            "recordCalm": ["boolean", false, null]
        })

    function schemaProperties() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../config/schema/grassfield.schema.json"), false);
        xhr.send();
        return JSON.parse(xhr.responseText).properties.capture.properties;
    }

    function test_defaultsAndEnums() {
        const props = schemaProperties();
        for (const key in keys) {
            const [type, def, values] = keys[key];
            const leaf = props[key];
            verify(leaf !== undefined, key + " is in the schema");
            compare(leaf.type, type, key);
            compare(leaf.default, def, key + " default");
            if (values)
                compare(leaf.enum, values, key + " enum");
            compare(SettingsContract.DEFAULTS["capture." + key], def, key + " contract default");
            compare(SettingsContract.validate("capture." + key, def), "", key + " default satisfies its rule");
        }
    }

    function test_everyNewKeyIsDescribed() {
        const props = schemaProperties();
        for (const key in keys) {
            const text = props[key].description;
            verify(typeof text === "string" && text.length >= 40, key + " has a real description");
            verify(text.indexOf("TODO") < 0, key + " description is final");
        }
    }

    function test_rangesAndWrongValues() {
        const props = schemaProperties();
        compare(props.thumbnailSeconds.minimum, 2);
        compare(props.thumbnailSeconds.maximum, 30);
        verify(SettingsContract.validate("capture.thumbnailSeconds", 1) !== "");
        verify(SettingsContract.validate("capture.thumbnailSeconds", 31) !== "");
        verify(SettingsContract.validate("capture.thumbnailSeconds", 2.5) !== "", "an integer only");
        verify(SettingsContract.validate("capture.thumbnailSide", "top") !== "");
        verify(SettingsContract.validate("capture.recordCalm", "yes") !== "");
    }

    // The privacy-relevant default ADR-0066 states: nothing is held back unless asked.
    function test_privateDefaults() {
        compare(SettingsContract.DEFAULTS["capture.recordCalm"], false);
    }

    // A key of the contract changes what it says (audit 2, A2b-05): eleven were read by nothing. They are retired, and a file that holds
    // them still loads every other key.
    function test_theKeysNothingReadAreRetired() {
        for (const key of ["capture.freeze", "capture.systemAudio", "capture.historyRetention", "capture.format", "capture.standardResolution", "capture.fps",
                           "search.showMenuItems", "search.showSystemState", "search.localModel.enabled", "search.localModel.model", "search.localModel.keepConversations"]) {
            verify(SettingsContract.ALL_DEFAULTS[key] === undefined, key + " has no default");
            verify(SettingsContract.validate(key, true) !== "", key + " is never written");
        }
        for (const key of ["freeze", "systemAudio", "historyRetention", "format", "standardResolution", "fps"])
            compare(schemaProperties()[key]["x-grassfield"].retired, true, key);
        compare(SettingsContract.read({capture: {fps: 30, hideDesktopIcons: true}}, "capture.hideDesktopIcons"), true);
    }
}
