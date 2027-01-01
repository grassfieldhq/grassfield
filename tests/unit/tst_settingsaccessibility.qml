import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml" as SettingsQml
import "../../apps/settings/qml/Keyboard.js" as Keyboard

// Settings > Accessibility (cahier des charges § 11; docs/audits/settings-parity-2026-10-26.md § Accessibility): a hub whose
// compact rows open Zoom, Display, Motion, Alerts and Keyboard, and those sub-panes writing their keys. The store is a fake; the
// pointer theme report is never there.
TestCase {
    id: testCase
    name: "SettingsAccessibility"
    width: 508
    height: 900
    visible: true
    when: windowShown

    Component {
        id: storeComponent
        QtObject {
            property var values: Object.assign({}, SettingsContract.ALL_DEFAULTS)
            property var writes: []
            readonly property string path: "/nonexistent/grassfield.json"
            // The Backend's file reads and watches, as the Display sub-pane's pointer status and Zoom's keys use them: no file.
            readonly property QtObject backend: QtObject {
                readonly property string configFile: "/nonexistent/grassfield.json"
                readonly property string bindingsFile: "/nonexistent/bindings.lua"
                signal fileChanged(string path)
                function readText(path: string): var {
                    return {exists: false, ok: false, text: ""};
                }
                function watch(path: string): bool {
                    return true;
                }
            }
            function value(key: string): var {
                return values[key];
            }
            function setMany(entries: var): bool {
                writes.push(entries);
                values = Object.assign({}, values, entries);
                return true;
            }
            // ConfigStore's throttled writes (a slider's drag): written at once here.
            function flush(): void {
            }
            function setSoon(key: string, v: var): void {
                set(key, v);
            }
            function setManySoon(entries: var): void {
                setMany(entries);
            }
            function set(key: string, v: var): bool {
                const e = {};
                e[key] = v;
                return setMany(e);
            }
        }
    }

    Component {
        id: hubComponent
        SettingsQml.AccessibilityPage {
            width: 508
            height: 900
        }
    }

    Component {
        id: zoomComponent
        SettingsQml.AccessibilityZoomPage {
            width: 508
            height: 900
        }
    }

    Component {
        id: displayComponent
        SettingsQml.AccessibilityDisplayPage {
            width: 508
            height: 900
        }
    }

    Component {
        id: motionComponent
        SettingsQml.AccessibilityMotionPage {
            width: 508
            height: 900
        }
    }

    Component {
        id: alertsComponent
        SettingsQml.AccessibilityAlertsPage {
            width: 508
            height: 900
        }
    }

    function find(item, pred) {
        if (!item)
            return null;
        if (pred(item))
            return item;
        const kids = item.children || [];
        for (let i = 0; i < kids.length; i++) {
            const hit = find(kids[i], pred);
            if (hit)
                return hit;
        }
        if (item.contentItem && item.contentItem !== item) {
            const hit = find(item.contentItem, pred);
            if (hit)
                return hit;
        }
        return null;
    }

    // A shortcut is written one way, and is the person's own when they changed it (R-7.6; audit of January 2027, VQ-018: "Super + Alt + 9" here,
    // "Super+Alt+8" in Zoom).
    function test_aShortcutIsWrittenOneWay() {
        for (const file of ["AccessibilityDisplayPage", "AccessibilityScreenReaderPage", "AccessibilityZoomPage"]) {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl("../../apps/settings/qml/" + file + ".qml"), false);
            xhr.send();
            const text = xhr.responseText.replace(/\/\/.*$/gm, "");
            verify(text.indexOf("shortcutKeys.keys(") > 0, file);
            verify(!/qsTr\("[^"]*Super \+/.test(text), file + ": no keys written by hand");
        }
    }

    function named(root, name) {
        return find(root, i => i.accessibleName === name);
    }

    function last(store) {
        return store.writes[store.writes.length - 1];
    }

    function make(component) {
        const store = createTemporaryObject(storeComponent, testCase);
        const page = createTemporaryObject(component, testCase, {store: store});
        verify(page);
        return {store: store, page: page};
    }

    // The hub's rows: compact rows (42 tall, 43 apart), each opening its sub-pane; Hearing's Alerts holds the visual alert (Q-27).
    function test_hubRows() {
        const hub = createTemporaryObject(hubComponent, testCase);
        const opened = [];
        hub.open.connect(id => opened.push(id));
        // Navigation rows of the one anatomy (SettingsRow): a monochrome symbol, the name, a chevron; one line, settings.rowHeight.
        const rows = ["Screen Reader", "Zoom", "Display", "Motion", "Alerts", "Keyboard"].map(t => find(hub.contentItem, i => i.title === t && i.navigation === true));
        rows.forEach((r, i) => verify(r, "row " + i));
        compare(rows[0].height, Tokens.settingsRowHeight);
        compare(rows[1].height, Tokens.settingsRowHeight + 1);
        compare(rows[1].mapToItem(hub.contentItem, 0, 0).y - rows[0].mapToItem(hub.contentItem, 0, 0).y, Tokens.settingsRowHeight);
        rows.forEach((r, i) => verify(r.symbol !== "", "row " + i + " has its symbol"));
        compare(rows[5].symbol, "keyboard", "a keyboard, never a door key (audit 2, A2b-13)");
        rows.forEach(r => r.clicked());
        compare(opened, ["accessibility-screen-reader", "accessibility-zoom", "accessibility-display", "accessibility-motion", "accessibility-alerts", "accessibility-keyboard"]);
    }

    // An object that lives as long as the test case (a page reads it until it is gone).
    function made(component: Component, properties: var): var {
        return component.createObject(testCase, properties);
    }

    // Accessibility > Keyboard leads to what helps typing; what the compositor cannot do is one line, not a switch.
    function test_keyboardPageLeadsSomewhere() {
        const page = createTemporaryObject(keyboardComponent, testCase, {backend: testCase.made(keyboardBackend, {}), store: createTemporaryObject(storeComponent, testCase)});
        const opened = [];
        page.open.connect(id => opened.push(id));
        for (const t of ["Key repeat and delay", "Zoom from the keyboard"])
            find(page.contentItem, i => i.title === t && i.navigation === true).clicked();
        compare(opened, ["keyboard", "accessibility-zoom"]);
        verify(find(page.contentItem, i => i.title === "Slow Keys" && i.navigation === false));
    }

    // A8-18 (ADR-0097): Sticky Keys is a switch where its xkb option is installed; it writes keyboard.lua and keeps what the Keyboard
    // pane chose there.
    function test_stickyKeys() {
        const bare = createTemporaryObject(keyboardComponent, testCase, {backend: testCase.made(keyboardBackend, {}), store: createTemporaryObject(storeComponent, testCase)});
        verify(!find(bare.contentItem, i => i.title === "Sticky Keys").visible, "no switch that would do nothing");
        const files = {"/usr/share/xkeyboard-config.d/grassfield/compat/grassfield": "x", "/cfg/keyboard.lua": Keyboard.serialize({rate: 25})};
        const backend = testCase.made(keyboardBackend, {files: files});
        const page = createTemporaryObject(keyboardComponent, testCase, {backend: backend, store: createTemporaryObject(storeComponent, testCase)});
        const toggle = find(page.contentItem, i => i.objectName === "stickyKeys");
        verify(toggle.visible && !toggle.checked);
        // The Keyboard pane wrote the file since.
        backend.files["/cfg/keyboard.lua"] = Keyboard.serialize({rate: 5});
        toggle.toggled(true);
        verify(toggle.checked);
        compare(Keyboard.parse(backend.files["/cfg/keyboard.lua"]), {rate: 5, stickyKeys: true});
        backend.failure = "disk full";
        toggle.toggled(false);
        verify(toggle.checked, "not saved: as it was");
        verify(page.writeError !== "");
        backend.failure = "";
        // A file that is there and cannot be read is never written over.
        const text = backend.files["/cfg/keyboard.lua"];
        backend.unreadable = true;
        toggle.toggled(false);
        compare(backend.files["/cfg/keyboard.lua"], text);
        verify(toggle.checked && page.writeError !== "");
        backend.unreadable = false;
        toggle.toggled(false);
        compare(Keyboard.parse(backend.files["/cfg/keyboard.lua"]), {rate: 5});
    }

    Component {
        id: keyboardBackend
        QtObject {
            property string configFile: "/cfg/grassfield.json"
            property var files: ({})
            property string failure: ""
            property bool unreadable: false
            property var commands: []
            function hasCommand(name: string): bool {
                return commands.indexOf(name) >= 0;
            }
            function readText(path: string): var {
                return files[path] !== undefined && !unreadable ? {ok: true, exists: true, text: files[path]} : {ok: false, exists: files[path] !== undefined, text: ""};
            }
            function writeText(path: string, text: string): string {
                if (failure === "")
                    files[path] = text;
                return failure;
            }
        }
    }

    Component {
        id: keyboardComponent
        SettingsQml.AccessibilityKeyboardPage {
            width: 508
            height: 900
        }
    }

    function test_zoom() {
        const t = make(zoomComponent);
        named(t.page.contentItem, "Zoom").toggled(true);
        compare(last(t.store), {"accessibility.zoom": true});
        const level = named(t.page.contentItem, "Zoom level");
        verify(level.inline);
        compare(level.value, "2");
        compare(level.model.length, 8);
        compare(level.model[0].id, "1.5");
        level.picked("3.5");
        compare(last(t.store), {"accessibility.zoomLevel": 3.5});
        // A hand-edited level stays selectable, in its place.
        t.store.set("accessibility.zoomLevel", 2.25);
        compare(level.model.length, 9);
        compare(level.model[2].id, "2.25");
        compare(level.value, "2.25");
    }

    function test_display() {
        const t = make(displayComponent);
        named(t.page.contentItem, "Increase contrast").toggled(true);
        compare(last(t.store), {"accessibility.increaseContrast": true});
        named(t.page.contentItem, "Reduce transparency").toggled(true);
        compare(last(t.store), {"accessibility.reduceTransparency": true});
        const size = named(t.page.contentItem, "Text size");
        compare(size.value, "1");
        // A pop-up, whose value is never cut, not segments that share the row (audit 2, A2b-12).
        verify(size.inline === true, "a pop-up");
        size.picked("1.2");
        compare(last(t.store), {"accessibility.textSize": 1.2});
        // The pointer stays with the display.
        verify(named(t.page.contentItem, "Pointer size"));
        verify(named(t.page.contentItem, "Pointer outline colour"));
        verify(named(t.page.contentItem, "Pointer fill colour"));
    }

    // The keyboard on the screen (audit 2, A11-41): installed first, then a switch.
    function test_onScreenKeyboard() {
        const store = createTemporaryObject(storeComponent, testCase);
        const backend = createTemporaryObject(keyboardBackend, testCase);
        const page = createTemporaryObject(keyboardComponent, testCase, {backend: backend, store: store});
        const asked = [];
        page.setupRequested.connect(id => asked.push(id));
        const toggle = find(page.contentItem, i => i.objectName === "onScreenKeyboard");
        verify(!toggle.visible, "no switch that would do nothing");
        find(page.contentItem, i => i.text === "Install…" && i.visible).clicked();
        compare(asked, ["osk-setup"]);
        page.hasScreenKeyboard = true;
        verify(toggle.visible);
        toggle.toggled(true);
        compare(last(store), {"accessibility.onScreenKeyboard": true});
    }

    // Colour filters (audit 2, A11-41): the switch, the filter and its strength; the two choices rest while the filter is off.
    function test_colorFilters() {
        const t = make(displayComponent);
        const kind = named(t.page.contentItem, "Filter");
        const strength = named(t.page.contentItem, "Strength of the filter");
        compare(kind.enabled, false);
        compare(strength.enabled, false);
        named(t.page.contentItem, "Colour filter").toggled(true);
        compare(last(t.store), {"accessibility.colorFilter": true});
        compare(kind.enabled, true);
        compare(strength.enabled, true);
        compare(kind.model.map(m => m.id).sort(), ["blue-yellow", "green-red", "greyscale", "red-green"]);
        verify(kind.model.every(m => SettingsContract.validate("accessibility.colorFilterKind", m.id) === ""), "every one is a value of the contract");
        kind.picked("blue-yellow");
        compare(last(t.store), {"accessibility.colorFilterKind": "blue-yellow"});
        compare(strength.value, 100);
        strength.moved(43);
        compare(last(t.store), {"accessibility.colorFilterStrength": 0.4});
        verify(find(t.page.contentItem, i => i.place === "color-filters"), "the search leads to the row");
    }

    // Show clicks (ADR-0079 section 5): offered only with the compositor extension, off by default.
    function test_showClicks() {
        compare(SettingsContract.ALL_DEFAULTS["accessibility.showClicks"], false);
        const t = make(displayComponent);
        const row = find(t.page.contentItem, i => i.title === "Show clicks");
        verify(row);
        compare(row.visible, false, "not offered without the extension");
        t.page.canShowClicks = true;
        compare(row.visible, true);
        named(t.page.contentItem, "Show clicks").toggled(true);
        compare(last(t.store), {"accessibility.showClicks": true});
    }

    // Find Pointer by a shake (ADR-0079 section 5): offered only with the compositor extension, on by default.
    function test_findPointer() {
        compare(SettingsContract.ALL_DEFAULTS["accessibility.findPointer"], true);
        const t = make(displayComponent);
        const row = find(t.page.contentItem, i => i.title === "Shake to find the pointer");
        verify(row);
        compare(row.visible, false);
        t.page.canFindPointer = true;
        compare(row.visible, true);
        named(t.page.contentItem, "Shake to find the pointer").toggled(false);
        compare(last(t.store), {"accessibility.findPointer": false});

    }

    // The contrast guard (ADR-0014 amendment 2026-12-10, A2 for glyphs): a pair under 3:1 is warned about in words, first in the
    // Pointer footnote, and kept: the pane writes nothing back.
    function test_pointerContrastWarning() {
        const t = make(displayComponent);
        const group = find(t.page.contentItem, i => i.caption === "Pointer" && i.footnote !== undefined);
        verify(group, "the Pointer group");
        verify(group.footnote.indexOf("hard to see") < 0, "no warning for the default colours");
        t.store.setMany({"pointer.outlineColor": "#ffffff", "pointer.fillColor": "#ffff00"});
        const writes = t.store.writes.length;
        tryVerify(() => group.footnote.indexOf("The fill and the outline are close in brightness") === 0, 1000, "the warning leads the footnote: " + group.footnote);
        verify(group.footnote.indexOf("Your colours are kept.") > 0);
        verify(group.footnote.indexOf("\n") > 0, "the status line follows");
        compare(t.store.writes.length, writes, "nothing written back");
        compare(t.store.value("pointer.fillColor"), "#ffff00", "the choice kept");
        const preview = find(t.page.contentItem, i => i.Accessible.name === "Pointer preview");
        verify(preview && preview.lowContrast, "the preview says it too");
        t.store.setMany({"pointer.fillColor": "#2f6d5f"});
        tryVerify(() => group.footnote.indexOf("hard to see") < 0, 1000, "a pair of 3:1 or more is not warned about");
    }

    function test_motion() {
        const t = make(motionComponent);
        const reduce = named(t.page.contentItem, "Reduce motion");
        verify(!reduce.checked);
        reduce.toggled(true);
        compare(last(t.store), {"accessibility.reduceMotion": true});
    }

    // Q-27 (cahier des charges section 13): "Flash the screen edge on an alert sound", off by default, writes
    // accessibility.visualAlert; the shell flashes the active display's edge on each alert bell (tst_visualalert.qml).
    function test_alerts() {
        compare(SettingsContract.ALL_DEFAULTS["accessibility.visualAlert"], false, "off by default");
        const t = make(alertsComponent);
        compare(t.page.title, "Alerts");
        const flash = named(t.page.contentItem, "Flash the screen edge on an alert sound");
        verify(flash, "the switch is named");
        verify(!flash.checked);
        flash.toggled(true);
        compare(last(t.store), {"accessibility.visualAlert": true});
        verify(flash.checked, "it shows the stored value");
    }
}
