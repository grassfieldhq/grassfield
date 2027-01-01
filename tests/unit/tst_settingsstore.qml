import QtQuick
import QtTest
import Grassfield.Ui as Ui
import "../../apps/settings/qml/Store.js" as Store
import "../../ui/Grassfield/Ui/Bindings.js" as Bindings
import "../../apps/settings/qml/SysInfo.js" as SysInfo

// grassfield-settings logic: JSON merge/validation, ConfigStore refusal of malformed files, parsers.
TestCase {
    id: testCase
    name: "SettingsStore"

    Component {
        id: fakeBackend
        QtObject {
            property string configFile: "/fake/grassfield.json"
            property bool exists: true
            property string text: ""
            property int writes: 0
            signal fileChanged(string path)
            function readText(path: string): var {
                return {exists: exists, ok: exists, text: exists ? text : ""};
            }
            function writeText(path: string, t: string): string {
                text = t;
                exists = true;
                writes++;
                return "";
            }
            function watch(path: string): bool {
                return true;
            }
        }
    }

    function makeStore(initial, exists) {
        const backend = createTemporaryObject(fakeBackend, testCase, {text: initial, exists: exists !== false});
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/settings/qml/ConfigStore.qml"));
        compare(comp.status, Component.Ready, comp.errorString());
        const store = createTemporaryObject(comp, testCase, {backend: backend});
        verify(store);
        return {backend: backend, store: store};
    }

    function readSchema() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../config/schema/grassfield.schema.json"), false);
        xhr.send();
        return JSON.parse(xhr.responseText);
    }

    // Dotted paths of every scalar leaf in the schema (arrays such as dock.pinned are leaves). A retired key (x-grassfield.retired:
    // named only so that older files validate, e.g. dock.magnification) is no leaf; `retired` collects it.
    function schemaLeaves(node, prefix, out, retired) {
        for (const key in node.properties) {
            const child = node.properties[key];
            const path = prefix === "" ? key : prefix + "." + key;
            if (child["x-grassfield"] && child["x-grassfield"].retired === true) {
                if (retired)
                    retired.push(path);
            } else if (child.type === "object") {
                schemaLeaves(child, path, out, retired);
            } else {
                out[path] = child;
            }
        }
        return out;
    }

    function test_schemaParity() {
        const retired = [];
        const leaves = schemaLeaves(readSchema(), "", {}, retired);
        // The magnification is retired (R-4.2.1): named in the schema, no setting. Quiet's keys are retired by Q-42, each renamed
        // into Calm's (movedTo): a file that holds only the former name loads into the new key (SettingsContract.MOVED).
        // The capture's and the search's were read by nothing (audit 2, A2b-05).
        compare(retired.sort(), ["capture.format", "capture.fps", "capture.historyRetention", "capture.recordDnd", "capture.standardResolution",
                                 "capture.systemAudio", "dock.magnification", "dock.magnificationEnabled", "dock.minimizeEffect", "menubar.showFocus", "notifications.dnd",
                                 "search.askServices", "search.localModel.keepConversations", "search.showMenuItems", "search.showSystemState"]);
        for (const path of retired)
            verify(Store.RULES[path] === undefined && Store.DEFAULTS[path] === undefined, path);
        compare(Ui.SettingsContract.MOVED, {"calm.on": "notifications.dnd", "menubar.showCalm": "menubar.showFocus", "capture.recordCalm": "capture.recordDnd", "windows.dockEffect": "dock.minimizeEffect"});
        compare(Store.read({notifications: {dnd: true}}, "calm.on"), true, "the Settings app reads the former Quiet as Calm");
        // A file holds every default of the day it was written: the fold was the default, no choice; the shrink was chosen (Q-191).
        compare(Ui.SettingsContract.FORMER_DEFAULTS, {"dock.minimizeEffect": "fold"});
        compare(Store.read({dock: {minimizeEffect: "fold"}}, "windows.dockEffect"), "drop");
        compare(Store.read({dock: {minimizeEffect: "shrink"}}, "windows.dockEffect"), "shrink");
        // Owned by other modules: version is fixed, dock.pinned and dock.recent belong to the Dock.
        delete leaves["version"];
        delete leaves["dock.pinned"];
        delete leaves["dock.recent"];
        // The named desktops belong to the shell (ADR-0070).
        delete leaves["desktops.names"];
        // The window layouts too (ADR-0079): the Layout Editor and the layout menu write them.
        delete leaves["windows.layouts"];
        delete leaves["windows.activeLayouts.displays"];
        delete leaves["windows.activeLayouts.desktops"];
        // And the sets of Mise en place (ADR-0079).
        delete leaves["windows.sets"];
        compare(Object.keys(Store.RULES).sort(), Object.keys(leaves).sort());
        compare(Object.keys(Store.DEFAULTS).sort(), Object.keys(leaves).sort());
        for (const path in leaves) {
            const s = leaves[path];
            const r = Store.RULES[path];
            if (s.enum)
                compare(r.values, s.enum, path);
            if (s.minimum !== undefined)
                compare(r.min, s.minimum, path);
            if (s.maximum !== undefined)
                compare(r.max, s.maximum, path);
            compare(r.type === "integer" || (r.type === "enum" && typeof r.values[0] === "number") ? "integer" : r.type === "enum" || r.type === "tint" || r.type === "folderColor" || r.type === "pointerColor" || r.type === "localeName" || r.type === "plainText" || r.type === "nodeName" || r.type === "profileId" || r.type === "wallpaperPath" ? "string" : r.type === "wallpaperOutputs" || r.type === "dockOutputs" || r.type === "menubarOutputs" || r.type === "hotCornersOutputs" || r.type === "mainDisplays" || r.type === "notificationApps" || r.type === "notificationStyles" || r.type === "appNames" || r.type === "pathList" || r.type === "zoneIds" || r.type === "profileList" || r.type === "workGroupApps" ? "array" : r.type, s.type, path);
            // Defaults satisfy their own rule.
            compare(Store.validate(path, Store.DEFAULTS[path]), "", path);
        }
    }

    function test_defaultsMatchDefaultFile() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../config/defaults/grassfield.json"), false);
        xhr.send();
        const file = JSON.parse(xhr.responseText);
        for (const path in Store.DEFAULTS)
            compare(Store.read(file, path), Store.DEFAULTS[path], path);
    }

    // Settings > Menu Bar: every key of the pane has the default the shell assumes and refuses a wrong value.
    function test_menuBarPaneKeys() {
        const booleans = ["showWifi", "showSound", "showBattery", "showBatteryPercentage", "showCalm", "showNowPlaying", "showAgentUsage", "showSearch",
            "showBackground", "showTrayItems", "clockShowAmPm", "clockFlashSeparators", "clockShowDayOfWeek", "clockShowSeconds",
            "showScreenCapture", "showDesktop", "showSystemStats", "showWorldClock"];
        for (const k of booleans) {
            const path = "menubar." + k;
            compare(Store.validate(path, true), "", path);
            verify(Store.validate(path, "yes") !== "", path);
        }
        compare(Store.DEFAULTS["menubar.clockShowSeconds"], false);
        compare(Store.DEFAULTS["menubar.showScreenCapture"], false, "the Screen Capture item is off by default");
        compare(Store.DEFAULTS["menubar.showSystemStats"], false, "the System Stats item is off by default (Q-125)");
        compare(Store.DEFAULTS["menubar.showAgentUsage"], false, "the Agent Usage item is off by default (Q-125)");
        compare(Store.DEFAULTS["menubar.showDesktop"], true, "the desktop's name is shown by default");
        compare(Store.DEFAULTS["menubar.showWorldClock"], false, "the World Clock item is off by default: Search turns it on");
        compare(Store.DEFAULTS["menubar.worldClockZones"], [], "no city besides your own until you add one");
        compare(Store.validate("menubar.worldClockZones", ["Asia/Tokyo", "Europe/Paris"]), "");
        verify(Store.validate("menubar.worldClockZones", ["Asia/Tokyo", "Asia/Tokyo"]) !== "", "each city once");
        verify(Store.validate("menubar.worldClockZones", ["../etc/passwd"]) !== "", "zone names only");
        compare(Store.read({menubar: {worldClockZones: ["Asia/Tokyo", 7, "bad zone", "Asia/Tokyo", "UTC"]}}, "menubar.worldClockZones"), ["Asia/Tokyo", "UTC"], "a reader keeps the good names");
        compare(Store.DEFAULTS["menubar.clockDate"], "auto");
        compare(Store.DEFAULTS["menubar.recentItems"], 10);
        for (const m of ["auto", "always", "never"])
            compare(Store.validate("menubar.clockDate", m), "");
        verify(Store.validate("menubar.clockDate", "sometimes") !== "");
        compare(Store.validate("menubar.recentItems", 0), "");
        compare(Store.validate("menubar.recentItems", 50), "");
        verify(Store.validate("menubar.recentItems", 51) !== "");
        compare(Store.DEFAULTS["menubar.clockHours"], "auto");
        for (const m of ["auto", "12", "24"])
            compare(Store.validate("menubar.clockHours", m), "");
        verify(Store.validate("menubar.clockHours", "36") !== "");
        compare(Store.DEFAULTS["keyboard.shortcutStyle"], "automatic");
        for (const m of ["automatic", "mac", "pc"])
            compare(Store.validate("keyboard.shortcutStyle", m), "");
        verify(Store.validate("keyboard.shortcutStyle", "windows") !== "");
        compare(Store.DEFAULTS["region.formats"], "auto");
        for (const m of ["auto", "fr_CH", "en_GB", "es_419", "sr_Latn_RS"])
            compare(Store.validate("region.formats", m), "");
        for (const m of ["", "fr", "fr-CH", "fr_CH.UTF-8", "fr_CH\n", "../x", "FR_ch"])
            verify(Store.validate("region.formats", m) !== "");
        compare(Store.DEFAULTS["region.firstDayOfWeek"], "auto");
        compare(Store.validate("region.firstDayOfWeek", "monday"), "");
        verify(Store.validate("region.firstDayOfWeek", "lundi") !== "");
        for (const m of ["always", "desktop", "fullscreen", "never"])
            compare(Store.validate("menubar.autoHide", m), "");
        verify(Store.validate("menubar.autoHide", "sometimes") !== "");
    }

    function test_validateDockFolders() {
        compare(Store.validate("dock.folders", ["~/Downloads", "/srv/x"]), "");
        compare(Store.validate("dock.folders", []), "");
        verify(Store.validate("dock.folders", "~/Downloads") !== "");
        verify(Store.validate("dock.folders", ["relative"]) !== "");
        verify(Store.validate("dock.folders", ["/a/../b"]) !== "");
        verify(Store.validate("dock.folders", [""]) !== "");
        verify(Store.validate("dock.folders", [5]) !== "");
        verify(Store.validate("dock.folders", ["/a\nb"]) !== "");
        verify(Store.validate("dock.folders", Array(13).fill("/a")) !== "");
    }

    function test_validate() {
        compare(Store.validate("material.transparency", 0.5), "");
        verify(Store.validate("material.transparency", 1.5) !== "");
        verify(Store.validate("material.transparency", "0.5") !== "");
        verify(Store.validate("material.transparency", NaN) !== "");
        verify(Store.validate("lock.idleMinutes", 2.5) !== "");
        verify(Store.validate("lock.idleMinutes", 241) !== "");
        compare(Store.validate("lock.idleMinutes", 0), "");
        verify(Store.validate("hotCorners.topLeft", "reboot") !== "");
        verify(Store.validate("dock.autohide", "yes") !== "");
        verify(Store.validate("dock.pinned", ["x"]) !== "", "keys outside RULES are refused");
        verify(Store.validate("bogus.key", 1) !== "");
    }

    // Wallpaper rules (ADR-0016): the Settings store accepts what ui/Grassfield/Ui/WallpaperConfig.js accepts.
    // (Kept here, not in tst_wallpaper: a test file that imports Grassfield.Ui itself makes Store.js resolve a second,
    // possibly older installed copy of the module for its own .import.)
    function test_wallpaperRuleCases() {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("fixtures/wallpaper-rules.json"), false);
        xhr.send();
        const cases = JSON.parse(xhr.responseText);
        for (const c of cases.paths) {
            // The store also accepts "" (no path): the other cases are the module's.
            compare(Store.validate("wallpaper.path", c[0]) === "", c[1] === "" || c[0] === "", JSON.stringify(c[0]).substring(0, 60));
        }
        for (const c of cases.outputs)
            compare(Store.validate("wallpaper.outputs", c[0]) === "", c[1], JSON.stringify(c[0]).substring(0, 100));
    }

    function test_setValuesWritesAllKeysAtOnce() {
        const r = Store.setValues('{"version":1,"wallpaper":{"fit":"tile"},"dock":{"autohide":true}}', {"wallpaper.source": "folder", "wallpaper.path": "/p"});
        verify(r.ok, r.error);
        compare(JSON.parse(r.text), {version: 1, wallpaper: {fit: "tile", source: "folder", path: "/p"}, dock: {autohide: true}});
        // One bad value: nothing is written.
        const bad = Store.setValues('{"version":1}', {"wallpaper.source": "folder", "wallpaper.path": "relative"});
        verify(!bad.ok);
        verify(!Store.setValues('{"version":1}', {"wallpaper.nope": 1}).ok);
        compare(JSON.parse(Store.setValues("", {"wallpaper.source": "color", "wallpaper.color": "#112233"}).text), {version: 1, wallpaper: {source: "color", color: "#112233"}});
        verify(!Store.setValues("{", {"wallpaper.source": "color"}).ok, "a malformed file is refused");
    }

    function test_wallpaperRules() {
        compare(Store.validate("wallpaper.source", "folder"), "");
        compare(Store.validate("wallpaper.source", "online"), "");
        verify(Store.validate("wallpaper.source", "apod") !== "");
        compare(Store.validate("wallpaper.online.provider", "commons"), "");
        compare(Store.validate("wallpaper.online.provider", "apod"), "");
        verify(Store.validate("wallpaper.online.provider", "nasa") !== "");
        verify(Store.validate("wallpaper.online.provider", 1) !== "");
        compare(Store.read({wallpaper: {online: {provider: "commons"}}}, "wallpaper.online.provider"), "commons");
        compare(Store.read({wallpaper: {online: "x"}}, "wallpaper.online.provider"), "commons");
        const on = Store.setValues('{"version":1,"wallpaper":{"fit":"tile"}}', {"wallpaper.source": "online", "wallpaper.online.provider": "commons"});
        verify(on.ok, on.error);
        compare(JSON.parse(on.text).wallpaper, {fit: "tile", source: "online", online: {provider: "commons"}});
        compare(Store.validate("wallpaper.path", ""), "");
        compare(Store.validate("wallpaper.path", "/a/b"), "");
        verify(Store.validate("wallpaper.path", "a/b") !== "");
        verify(Store.validate("wallpaper.path", "/a\nb") !== "");
        verify(Store.validate("wallpaper.path", 5) !== "");
        compare(Store.validate("wallpaper.fit", "tile"), "");
        verify(Store.validate("wallpaper.interval", "2s") !== "");
        compare(Store.validate("wallpaper.outputs", []), "");
        verify(Store.validate("wallpaper.outputs", [{}]) !== "");
        compare(Store.validate("wallpaper.shuffle", false), "");
        verify(Store.validate("wallpaper.videoOnBattery", "no") !== "");
        const r = Store.setValue('{"version":1,"wallpaper":{"fit":"tile"}}', "wallpaper.source", "color");
        verify(r.ok, r.error);
        compare(JSON.parse(r.text).wallpaper, {fit: "tile", source: "color"});
    }

    // Keys the app does not set are kept as they are: the Dock's own, unknown ones, and the retired magnification of a file written
    // before it was retired (R-4.2.1), which is no setting any more: a write of it is refused.
    function test_setValuePreservesOtherKeys() {
        const before = {version: 1, appearance: "dark", dock: {pinned: ["foot", "x"], magnification: 1.6, magnificationEnabled: true}, extra: {a: [1, 2]}};
        const r = Store.setValue(JSON.stringify(before), "dock.autohide", true);
        verify(r.ok, r.error);
        const after = JSON.parse(r.text);
        compare(after.dock.autohide, true);
        compare(after.dock.pinned, ["foot", "x"]);
        compare(after.dock.magnification, 1.6);
        compare(after.dock.magnificationEnabled, true);
        compare(after.extra, {a: [1, 2]});
        compare(after.appearance, "dark");
        verify(r.text.endsWith("\n"));
        for (const key of ["dock.magnification", "dock.magnificationEnabled"]) {
            verify(!Store.setValue(JSON.stringify(before), key, 2).ok, key + " is not a setting");
            verify(Store.validate(key, true) !== "", key);
        }
    }

    // The Dock's form (cahier des charges R-4.2.6): horizon (the default), shelf or open (Q-58); anything else is refused on write
    // and reads as the default.
    function test_dockForm() {
        compare(Store.DEFAULTS["dock.form"], "horizon");
        compare(Store.validate("dock.form", "shelf"), "");
        compare(Store.validate("dock.form", "horizon"), "");
        compare(Store.validate("dock.form", "open"), "");
        verify(Store.validate("dock.form", "glass") !== "");
        verify(Store.validate("dock.form", 1) !== "");
        const r = Store.setValue('{"version":1,"dock":{"size":60,"magnification":2}}', "dock.form", "shelf");
        verify(r.ok, r.error);
        compare(JSON.parse(r.text).dock, {size: 60, magnification: 2, form: "shelf"});
        compare(Store.read(JSON.parse(r.text), "dock.form"), "shelf");
        compare(Store.read({dock: {form: "glass"}}, "dock.form"), "horizon");
        compare(Store.read({}, "dock.form"), "horizon");
        verify(!Store.setValue('{"version":1}', "dock.form", "glass").ok);
    }

    // R-4.2.5: the Dock's lines count the current desktop's windows only when on; off by default. Named desktops (ADR-0070) belong
    // to the shell: kept as they are in the file, never a setting of this app.
    function test_dockCurrentDesktopOnlyAndDesktopNames() {
        compare(Store.DEFAULTS["dock.currentDesktopOnly"], false);
        compare(Store.validate("dock.currentDesktopOnly", true), "");
        verify(Store.validate("dock.currentDesktopOnly", "yes") !== "");
        const r = Store.setValue('{"version":1,"desktops":{"names":[{"id":3,"name":"Mail"}]}}', "dock.currentDesktopOnly", true);
        verify(r.ok, r.error);
        compare(JSON.parse(r.text).desktops, {names: [{id: 3, name: "Mail"}]}, "the names are kept as they are");
        compare(JSON.parse(r.text).dock.currentDesktopOnly, true);
        verify(Store.DEFAULTS["desktops.names"] === undefined && Store.RULES["desktops.names"] === undefined, "not a setting of the app");
        verify(!Store.setValue('{"version":1}', "desktops.names", [{id: 1, name: "Code"}]).ok);
    }

    function test_setValueCreatesNestedObjects() {
        const r = Store.setValue('{"version":1}', "hotCorners.topRight", "apps");
        verify(r.ok, r.error);
        compare(JSON.parse(r.text), {version: 1, hotCorners: {topRight: "apps"}});
    }

    function test_freshFileGetsVersion() {
        for (const empty of ["", "  \n", null, undefined]) {
            const r = Store.setValue(empty, "appearance", "light");
            verify(r.ok, r.error);
            compare(JSON.parse(r.text), {version: 1, appearance: "light"});
        }
    }

    function test_malformedFileIsRefused() {
        for (const bad of ["{", "[1]", "null", "42", '{"version":1,}', "not json"]) {
            const r = Store.setValue(bad, "appearance", "light");
            verify(!r.ok, bad);
            verify(r.error !== "", bad);
            compare(r.text, "");
        }
        verify(!Store.setValue('{"version":2}', "appearance", "light").ok);
        verify(!Store.setValue('{"appearance":"dark"}', "appearance", "light").ok, "missing version in a non-empty file");
    }

    function test_unsafeFileIsRefused() {
        const cases = [
            '{"version":1,"x":9007199254740993}',
            '{"version":1,"x":-12345678901234567}',
            '{"version":1,"appearance":"dark","appearance":"light"}',
            '{"version":1,"a":{"k":1,"k":2}}',
            '{"version":1,"7":true}',
            '{"version":1,"x":9007199254740993.0}',
            '{"version":1,"x":9.007199254740993e15}',
            '{"version":1,"x":-9007199254740993E0}',
            '{"version":1,"x":90071992547409930e-1}',
            '{"version":1,"__proto__":1,"__proto__":2}',
            '{"version":1,"a":{"__proto__":{},"__proto__":{}}}'
        ];
        for (const bad of cases) {
            const r = Store.setValue(bad, "appearance", "light");
            verify(!r.ok, bad);
            verify(r.error.indexOf("cannot be edited safely") >= 0, bad);
        }
        // Safe look-alikes: big numbers and repeated keys inside strings, same key in sibling objects, 2^53-1.
        for (const good of [
            '{"version":1,"s":"9007199254740993 \\" {\\"k\\":1,\\"k\\":2}"}',
            '{"version":1,"a":{"k":1},"b":{"k":2}}',
            '{"version":1,"x":9007199254740991,"y":1.5e30}',
            '{"version":1,"x":9007199254740991.0,"y":9.007199254740991e15,"z":1e3,"w":0.0}',
            '{"version":1,"__proto__":{"a":1}}',
            '{"version":1,"a":{"__proto__":1},"b":{"__proto__":2}}'
        ])
            verify(Store.setValue(good, "appearance", "light").ok, good);
    }

    function test_invalidValueIsRefused() {
        const r = Store.setValue('{"version":1}', "material.transparency", 7);
        verify(!r.ok);
        compare(r.text, "");
    }

    function test_readClampsAndFallsBackToDefaults() {
        const data = {version: 1, material: {transparency: 9, profile: "full"}, lock: "oops"};
        // An out-of-range number is clamped, as the shell reads it (ADR-0020, tests/fixtures/settings-vectors.json).
        compare(Store.read(data, "material.transparency"), 1);
        compare(Store.read({material: {transparency: "x"}}, "material.transparency"), 0.25);
        compare(Store.read(data, "material.profile"), "full");
        compare(Store.read(data, "lock.idleMinutes"), 5);
        compare(Store.read({}, "hotCorners.topLeft"), "none");
    }

    function test_storeMergesAndWrites() {
        const t = makeStore('{"version":1,"dock":{"pinned":["foot"]},"keep":true}');
        compare(t.store.blocked, false);
        verify(t.store.set("material.transparency", 0.6));
        compare(t.backend.writes, 1);
        compare(t.store.value("material.transparency"), 0.6);
        const written = JSON.parse(t.backend.text);
        compare(written.keep, true);
        compare(written.dock.pinned, ["foot"]);
    }

    // A value the file already holds is not written again (a slider reports every pointer position), and a change to
    // another watched file does not read grassfield.json again.
    function test_storeSkipsUnchangedWritesAndOtherFiles() {
        const t = makeStore('{"version":1}');
        verify(t.store.set("dock.size", 61));
        compare(t.backend.writes, 1);
        verify(t.store.set("dock.size", 61));
        compare(t.backend.writes, 1);
        verify(t.store.setMany({"dock.size": 61}));
        compare(t.backend.writes, 1);
        compare(t.store.writeError, "");
        verify(t.store.set("dock.size", 62));
        compare(t.backend.writes, 2);
        const revision = t.store.revision;
        t.backend.fileChanged("/run/user/1000/grassfield-displays.json");
        compare(t.store.revision, revision);
        t.backend.fileChanged("/fake/grassfield.json");
        compare(t.store.revision, revision + 1);
    }

    // A slider's drag (setSoon): the first position is written at once, the positions that follow within the throttle
    // interval are held and only the last is written when it is up; the final position is written without a release.
    function test_storeThrottlesASliderAndWritesItsLastPosition() {
        const t = makeStore('{"version":1}');
        for (let size = 40; size <= 70; size++)
            t.store.setSoon("dock.size", size);
        compare(t.backend.writes, 1);
        compare(JSON.parse(t.backend.text).dock.size, 40);
        tryVerify(() => t.backend.writes === 2, 3000);
        compare(JSON.parse(t.backend.text).dock.size, 70);
        compare(t.store.value("dock.size"), 70);
        // Nothing more waits: no write follows.
        wait(500);
        compare(t.backend.writes, 2);
        // Keys of a drag wait together; flush (a release, the window closing) writes them at once, the latest value of each.
        t.store.setManySoon({"dock.size": 50, "dock.autohide": true});
        t.store.setManySoon({"dock.size": 52, "dock.autohide": true});
        t.store.setManySoon({"dock.autohide": false});
        compare(t.backend.writes, 3);
        t.store.flush();
        compare(t.backend.writes, 4);
        const written = JSON.parse(t.backend.text).dock;
        compare(written.autohide, false);
        compare(written.size, 52);
    }

    // The window closing while a position waits: it is written as the store goes.
    function test_storeWritesWhatWaitsWhenItGoes() {
        const backend = createTemporaryObject(fakeBackend, testCase, {text: '{"version":1}', exists: true});
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/settings/qml/ConfigStore.qml"));
        const store = createTemporaryObject(comp, testCase, {backend: backend});
        store.setSoon("material.transparency", 0.3);
        store.setSoon("material.transparency", 0.7);
        compare(backend.writes, 1);
        store.destroy();
        tryVerify(() => backend.writes === 2);
        compare(JSON.parse(backend.text).material.transparency, 0.7);
    }

    // Stability audit 2026-12-30, ST-F08: the shell writes the file too, and what it wrote between this store's read and its
    // write was lost. The Backend refuses a text made from a file that has changed since (replaceText answers staleText); the
    // change is then made again on the file as it is.
    Component {
        id: sharedBackend
        QtObject {
            property string configFile: "/fake/grassfield.json"
            property string text: '{"version":1}'
            readonly property string staleText: "\x1fstale"
            // What the shell writes right after the store's next reads: one text per read, then nothing.
            property var shellWrites: []
            property int reads: 0
            property int replaces: 0
            property int plainWrites: 0
            signal fileChanged(string path)
            function readText(path: string): var {
                reads++;
                const out = {exists: true, ok: true, text: text};
                if (path === configFile && shellWrites.length > 0)
                    text = shellWrites.shift();
                return out;
            }
            function replaceText(path: string, existed: bool, expected: string, t: string): string {
                replaces++;
                if (!existed || expected !== text)
                    return staleText;
                text = t;
                return "";
            }
            function writeText(path: string, t: string): string {
                plainWrites++;
                shellWrites = []; // the test's flood ends with the write it forced
                text = t;
                return "";
            }
            function watch(path: string): bool {
                return true;
            }
        }
    }

    function test_storeKeepsWhatTheShellWroteMeanwhile() {
        const backend = createTemporaryObject(sharedBackend, testCase);
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/settings/qml/ConfigStore.qml"));
        compare(comp.status, Component.Ready, comp.errorString());
        const store = createTemporaryObject(comp, testCase, {backend: backend});
        // The shell pins an app between the read and the write of a change made here.
        backend.shellWrites = ['{"version":1,"dock":{"size":64}}'];
        verify(store.set("appearance", "dark"));
        const both = JSON.parse(backend.text);
        compare(both.appearance, "dark");
        compare(both.dock.size, 64, "the shell's change was written over");
        compare(backend.replaces, 2);
        compare(backend.plainWrites, 0);
        compare(store.writeError, "");
        compare(store.value("dock.size"), 64);
        // Several keys in one write, the same.
        backend.shellWrites = ['{"version":1,"appearance":"dark","dock":{"size":70}}'];
        verify(store.setMany({"dock.autohide": true, "material.transparency": 0.4}));
        const many = JSON.parse(backend.text);
        compare(many.dock.size, 70);
        compare(many.dock.autohide, true);
        compare(many.material.transparency, 0.4);
        // A shell that writes at every read: after changeTries the change is written as it stands, never dropped and never tried for ever.
        const flood = [];
        for (let i = 0; i < 50; i++)
            flood.push('{"version":1,"dock":{"size":' + (40 + i) + '}}');
        backend.shellWrites = flood;
        backend.replaces = 0;
        verify(store.set("appearance", "light"));
        compare(backend.replaces, store.changeTries);
        compare(backend.plainWrites, 1);
        compare(JSON.parse(backend.text).appearance, "light");
        compare(store.writeError, "");
    }

    function test_storePicksUpExternalChange() {
        const t = makeStore('{"version":1}');
        compare(t.store.value("dock.autohide"), false);
        t.backend.text = '{"version":1,"dock":{"autohide":true}}';
        t.backend.fileChanged("/fake/grassfield.json");
        compare(t.store.value("dock.autohide"), true);
    }

    function test_storeNeverWritesMalformedFile() {
        const bad = '{"version":1,';
        const t = makeStore(bad);
        compare(t.store.blocked, true);
        verify(t.store.error !== "");
        verify(!t.store.set("appearance", "light"));
        compare(t.backend.writes, 0);
        compare(t.backend.text, bad);
        // The user fixes the file: writes work again.
        t.backend.text = '{"version":1}';
        t.backend.fileChanged("/fake/grassfield.json");
        compare(t.store.blocked, false);
        verify(t.store.set("appearance", "light"));
    }

    function test_storeCreatesMissingFile() {
        const t = makeStore("", false);
        compare(t.store.blocked, false);
        compare(t.store.value("appearance"), "dark");
        verify(t.store.set("appearance", "light"));
        compare(JSON.parse(t.backend.text), {version: 1, appearance: "light"});
    }

    // What `hyprctl binds -j` answers in the real session, on a French and on a US keyboard (tests/shell/key_layouts.py keeps the file).
    function sessionBinds(layout: string): var {
        const file = JSON.parse(readRepo("tests/unit/data/binds.json"));
        return Bindings.fromBinds(JSON.stringify(file[layout]), Bindings.signs(readRepo("config/hypr/grassfield/keysigns.lua"), [layout])[layout]);
    }

    function readRepo(path: string): string {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../" + path), false);
        xhr.send();
        return xhr.responseText;
    }

    function test_bindingsFromTheCompositor() {
        const bind = o => Object.assign({modmask: 0, key: "", keycode: 0, description: "", release: false, submap: ""}, o);
        const fr = Bindings.signs(readRepo("config/hypr/grassfield/keysigns.lua"), ["fr"]).fr;
        const list = Bindings.fromBinds(JSON.stringify([
            bind({modmask: 64, key: "Q", description: "Quit the application"}),
            bind({modmask: 64, key: "Q", description: "Quit the application"}),
            bind({modmask: 8, key: "TAB", description: "Next window"}),
            bind({modmask: 64, key: "mouse:272", description: "Move window"}),
            bind({modmask: 65, keycode: 60, description: "Keyboard shortcuts"}),
            bind({modmask: 76, keycode: 12, description: "Go"}),
            bind({modmask: 64, key: "KP_Add", description: "Zoom in"}),
            bind({modmask: 65, keycode: 88, description: "Capture text from the screen"}),
            bind({modmask: 64, key: "slash", description: "Keyboard shortcuts"}),
            bind({modmask: 64, key: "B"}),
            bind({key: "Super_L", release: true, description: "Apps"}),
            bind({modmask: 64, key: "Super_L", release: true, description: "Apps"}),
            bind({key: "Alt_L", release: true, description: "End the window cycle"}),
            bind({key: "switch:on:Lid Switch", description: "Lid"})]), fr);
        compare(list, [{keys: "Super + Q", description: "Quit the application"}, {keys: "Alt + Tab", description: "Next window"},
            {keys: "Super + Left Mouse Button", description: "Move window"}, {keys: "Super + Shift + :", description: "Keyboard shortcuts"},
            {keys: "Super + Ctrl + Alt + 3", description: "Go"}, {keys: "Super", description: "Apps"}]);
        compare(Bindings.fromBinds("", null).length, 0);
        compare(Bindings.fromBinds("not json", null).length, 0);
        // A layout the table does not know: the digits by their place, a sign by its name.
        compare(Bindings.fromBinds(JSON.stringify([bind({modmask: 64, keycode: 11, description: "a"}), bind({modmask: 64, key: "minus", description: "b"})]), null)
            .map(b => b.keys), ["Super + 2", "Super + -"]);
        compare(Bindings.layoutName({layout: "fr", variant: "bepo"}), "fr:bepo");
        compare(Bindings.layoutName(undefined), "");
    }

    // The list is whole and true (A3-05, A3-06, A11-12): the keys of the loops and of system.lua are in it, by the signs of the keyboard.
    function test_bindingsOfTheSession() {
        const keysOf = (layout, title) => (Bindings.rows(sessionBinds(layout), "", t => t, k => k).find(r => r.title === title) ?? {keys: []}).keys.join(" | ");
        for (const [title, us, fr] of [
                ["Search", "Super+Space", "Super+Space"],
                ["Switch app", "Super+Tab", "Super+Tab"],
                ["Next window of the app", "Super+Key above Tab", "Super+Key above Tab"],
                ["Go to Desktop 1 to 9", "Super+Ctrl+1…9", "Super+Ctrl+1…9"],
                ["Move the window to Desktop 1 to 9", "Super+Ctrl+Shift+1…9", "Super+Ctrl+Shift+1…9"],
                ["Bring plateau 1 to 4 forward", "Super+Alt+1…4", "Super+Alt+1…4"],
                ["Tab or view 1 to 9 in the app", "Super+1…9", "Super+1…5 | Super+Shift+6 | Super+7…9"],
                ["Screenshot of the screen", "Super+Shift+3", "Super+Shift+3"],
                ["Screenshot of a selection", "Super+Shift+4 | Print Screen", "Super+Shift+4 | Print Screen"],
                ["Capture text from the screen", "Super+Shift+2", "Super+Shift+2"],
                ["Stop the screen recording", "Super+Ctrl+Esc", "Super+Ctrl+Esc"],
                ["Back", "Super+[", "Super+^"],
                ["Forward", "Super+]", "Super+$"],
                ["Zoom out in the app", "Super+-", "Super+-"],
                ["Tile the window to the top-left quarter", "Super+Ctrl+U", "Super+Ctrl+U"],
                ["Keyboard shortcuts", "Super+/ | Super+F1 | F1", "Super+Shift+: | Super+F1 | F1"],
                ["Apps", "F4 | Super", "F4 | Super"],
                ["Start or stop dictation", "", ""],
                ["Previous input source", "", ""]]) {
            compare(keysOf("us", title), us, title);
            compare(keysOf("fr", title), fr, title + " (fr)");
        }
    }

    // Every description and key name of the real session's binds is listed for translation.
    function test_bindingsTranslatable() {
        const list = sessionBinds("us").concat(sessionBinds("fr"));
        verify(list.length > 150, "found " + list.length);
        verify(list.some(b => b.keys === "Alt + Left" && b.description === "Previous word"));
        for (const [keys, description] of [["Super + C", "Copy"], ["Super + V", "Paste"], ["Super + X", "Cut"], ["Super + A", "Select all"],
                                           ["Super + Z", "Undo"], ["Super + Shift + Z", "Redo"]])
            verify(list.some(b => b.keys === keys && b.description === description), "editing key listed: " + keys);
        verify(list.some(b => b.keys === "Super + Backspace" && b.description === "Delete to the beginning of the line"));
        const names = Object.keys(Bindings.NAMES).map(k => Bindings.NAMES[k]);
        for (const b of list) {
            verify(Bindings.DESCRIPTIONS.indexOf(b.description) >= 0, "not listed in Bindings.DESCRIPTIONS: " + b.description);
            for (const key of b.keys.split(" + ")) {
                const named = names.indexOf(key) >= 0;
                verify(named || /^([A-Z0-9:^$]|F[0-9]+|XF86\w+)$/.test(key), "key without a translatable name: " + key);
            }
        }
        compare(Bindings.translateKeys("Super + Shift + Q", k => k === "Shift" ? "Maj" : k), "Super + Maj + Q");
        // Internal feature names of the file are shown under their UI names (renamed 2026-10-18), and the lexicon's words
        // (cahier R-4.8.5, lot 6): The Feed, Stop an App, Activity.
        compare(Bindings.uiName("Next Space"), "Next Desktop");
        compare(Bindings.uiName("Previous Space"), "Previous Desktop");
        compare(Bindings.uiName("Notification Center"), "The Feed");
        compare(Bindings.uiName("Force Quit Applications"), "Stop an App");
        compare(Bindings.uiName("Activity Monitor"), "Activity");
        compare(Bindings.uiName("Search"), "Search");
        // The sheet's rows (ShortcutList): by group, in their order, several keys of one action in one row, the filter on every
        // word without accents or case, no media key.
        const rows = Bindings.rows(list, "", t => t, k => k);
        compare(rows[0].group, "Apps");
        verify(rows.some(r => r.title === "Save" && r.keys[0] === "Super+S" && r.group === "In the App"));
        verify(rows.some(r => r.title === "Next Desktop" && r.keys.indexOf("Super+Alt+Right") >= 0));
        verify(rows.every(r => r.keys.every(k => k.indexOf("XF86") < 0)));
        compare(rows.filter(r => r.title === "Quit the app").length, 1);
        compare(Bindings.rows(list, "DESKTOP next", t => t, k => k).map(r => r.title), ["Next Desktop", "Move the window to the next Desktop", "Use the next layout on this desktop"]);
        compare(Bindings.rows(list, "enregistrer", t => t === "Save" ? "Enregistrer" : t, k => k).length, 1);
        compare(Bindings.rows(list, "fermer fenetre", t => t === "Close window" ? "Fermer la fenêtre" : t, k => k).length, 1);
        compare(Bindings.rows(list, "zzz", t => t, k => k).length, 0);
    }

    function test_sysInfo() {
        const os = 'NAME="Omarchy"\nVERSION_ID="4.0.4"\nID=omarchy\n';
        compare(SysInfo.osReleaseValue(os, "ID"), "omarchy");
        compare(SysInfo.osLabel(os), "Omarchy 4.0.4");
        compare(SysInfo.osLabel(""), "");
        // About This Computer's "based on …".
        compare(SysInfo.baseSystem(os), "Arch Linux");
        compare(SysInfo.baseSystem('NAME="EndeavourOS"\nID=endeavouros\nID_LIKE=arch\n'), "Arch Linux");
        compare(SysInfo.baseSystem('NAME="Ubuntu"\nID=ubuntu\nID_LIKE=debian\n'), "Ubuntu");
        compare(SysInfo.baseSystem(""), "Linux");
        // /etc/os-release first, /usr/lib/os-release when it is missing (os-release(5)), "" when neither exists.
        const reader = files => path => ({exists: files[path] !== undefined, text: files[path] ?? ""});
        compare(SysInfo.osReleaseText(reader({"/etc/os-release": "ID=a\n", "/usr/lib/os-release": "ID=b\n"})), "ID=a\n");
        compare(SysInfo.osReleaseText(reader({"/usr/lib/os-release": "ID=b\n"})), "ID=b\n");
        compare(SysInfo.osReleaseText(reader({})), "");
        compare(SysInfo.cpu("processor\t: 0\nmodel name\t: AMD  Ryzen 7\nprocessor\t: 1\nmodel name\t: AMD Ryzen 7\n"), {model: "AMD Ryzen 7", threads: 2});
        compare(SysInfo.cpu(""), {model: "", threads: 0});
        // About This Computer's processor name on one line (integrator nested pass of 85c2c10).
        compare(SysInfo.cpuShortName("11th Gen Intel(R) Core(TM) i7-1165G7 @ 2.80GHz"), "Intel Core i7-1165G7");
        compare(SysInfo.cpuShortName("13th Gen Intel(R) Core(TM) i5-1340P"), "Intel Core i5-1340P");
        compare(SysInfo.cpuShortName("Intel(R) Core(TM) i7-8550U CPU @ 1.80GHz"), "Intel Core i7-8550U");
        compare(SysInfo.cpuShortName("Intel(R) Core(TM) Ultra 7 155H"), "Intel Core Ultra 7 155H");
        compare(SysInfo.cpuShortName("Intel(R) Xeon(R) CPU E5-2680 v4 @ 2.40GHz"), "Intel Xeon E5-2680 v4");
        compare(SysInfo.cpuShortName("AMD Ryzen 7 5800H with Radeon Graphics"), "AMD Ryzen 7 5800H");
        compare(SysInfo.cpuShortName("AMD Ryzen 7 PRO 7840U w/ Radeon 780M Graphics"), "AMD Ryzen 7 PRO 7840U");
        compare(SysInfo.cpuShortName("AMD Ryzen 9 7950X 16-Core Processor"), "AMD Ryzen 9 7950X");
        compare(SysInfo.cpuShortName("AMD Phenom(tm) II X4 965 Processor"), "AMD Phenom II X4 965");
        compare(SysInfo.cpuShortName("AMD Ryzen 7 7840U"), "AMD Ryzen 7 7840U", "nothing to drop");
        compare(SysInfo.cpuShortName("  AMD   Ryzen 7  "), "AMD Ryzen 7");
        compare(SysInfo.cpuShortName("CPU"), "CPU", "nothing would be left: the model name");
        compare(SysInfo.memoryBytes("MemTotal:       16384000 kB\nMemFree: 1 kB\n"), 16384000 * 1024);
        compare(SysInfo.memoryBytes(""), 0);
        // The About page formats the bytes with the UI locale: localized digits and binary unit names.
        compare(Qt.locale("fr_FR").formattedDataSize(SysInfo.memoryBytes("MemTotal: 32555000 kB\n"), 1, Locale.DataSizeIecFormat), "31,0 Gio");
        compare(Qt.locale("en_US").formattedDataSize(SysInfo.memoryBytes("MemTotal: 32555000 kB\n"), 1, Locale.DataSizeIecFormat), "31.0 GiB");
        const pci = "00:02.0 VGA compatible controller: Intel Corporation Iris Xe (rev 0c)\n00:1f.3 Audio device: Intel Audio\n01:00.0 3D controller: NVIDIA Corp GA107\n";
        compare(SysInfo.gpus(pci), "Intel Iris Xe; NVIDIA Corp GA107");
        compare(SysInfo.gpus(""), "");
        // The marketing name: the vendor's short name, then the last brackets.
        compare(SysInfo.gpuName("Intel Corporation Raptor Lake-P [Iris Xe Graphics]"), "Intel Iris Xe Graphics");
        compare(SysInfo.gpuName("NVIDIA Corporation AD107M [GeForce RTX 4060 Max-Q / Mobile]"), "NVIDIA GeForce RTX 4060 Max-Q / Mobile");
        compare(SysInfo.gpuName("Advanced Micro Devices, Inc. [AMD/ATI] Phoenix1"), "AMD Phoenix1");
        compare(SysInfo.gpuName("Advanced Micro Devices, Inc. [AMD/ATI] Navi 33 [Radeon RX 7600]"), "AMD Radeon RX 7600");
        compare(SysInfo.gpuName("Some Vendor Chip"), "Some Vendor Chip");
        // The installed memory, as sold, from MemTotal.
        compare(SysInfo.installedGiB(SysInfo.memoryBytes("MemTotal: 32555000 kB\n")), 32);
        compare(SysInfo.installedGiB(15.4 * 1073741824), 16);
        compare(SysInfo.installedGiB(11.6 * 1073741824), 12);
        compare(SysInfo.installedGiB(7.6 * 1073741824), 8);
        compare(SysInfo.installedGiB(0), 0);
        compare(SysInfo.pacmanVersion("hyprland 0.56.2-1\n"), "0.56.2-1");
        compare(SysInfo.pacmanVersion(""), "");
    }
}
