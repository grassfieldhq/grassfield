import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml/Keyboard.js" as Keyboard

// Settings > Keyboard (ADR-0031 amendment): the Grassfield-owned keyboard.lua (only the keys chosen, the rules of
// config/hypr/grassfield/input.lua), the session's layout from /etc/vconsole.conf, xkb's base.lst, the repeat stops; then the page
// writing the file and the Input Sources sheet adding, removing and moving layouts.
TestCase {
    id: testCase
    name: "SettingsKeyboard"
    width: 700
    height: 900
    visible: true
    when: windowShown

    // A2a-31: the names that start with what is typed come first, then a word that does, then the rest; accents and case do not count.
    function test_searchLayouts() {
        const all = [{layout: "es", variant: "ast", name: "Asturien (Espagne, avec le H et le L pointés)", english: "Asturian (Spain)"},
            {layout: "es", variant: "cat", name: "Catalan (Espagne)", english: "Catalan (Spain)"}, {layout: "es", variant: "", name: "Espagnol", english: "Spanish"},
            {layout: "latam", variant: "", name: "Espagnol (Amérique latine)", english: "Spanish (Latin American)"}, {layout: "fr", variant: "", name: "Français", english: "French"}];
        compare(Keyboard.searchLayouts(all, "espag").map(l => l.name.split(" ")[0]), ["Espagnol", "Espagnol", "Asturien", "Catalan"]);
        compare(Keyboard.searchLayouts(all, "ÉSPAGNOL").length, 2);
        compare(Keyboard.searchLayouts(all, "spanish")[0].layout, "es");
        compare(Keyboard.searchLayouts(all, "latine").map(l => l.layout), ["latam"]);
        compare(Keyboard.searchLayouts(all, "fr").map(l => l.layout), ["fr"]);
        compare(Keyboard.searchLayouts(all, "").length, 5);
        compare(Keyboard.searchLayouts(all, "zzz"), []);
    }

    function test_parseAndSerialize() {
        compare(Keyboard.parse(""), {});
        const text = Keyboard.serialize({rate: 15, delay: 600, sources: [{layout: "us", variant: ""}, {layout: "fr", variant: "bepo"}]});
        verify(text.indexOf("  repeat_rate = 15,\n") >= 0);
        verify(text.indexOf("  kb_layout = \"us,fr\",\n") >= 0);
        verify(text.indexOf("  kb_variant = \",bepo\",\n") >= 0);
        compare(Keyboard.parse(text), {rate: 15, delay: 600, sources: [{layout: "us", variant: ""}, {layout: "fr", variant: "bepo"}]});
        // Only what was chosen: no key, no line (the session's value stays).
        compare(Keyboard.serialize({rate: 0}).match(/=/g).length, 1);
        compare(Keyboard.parse(Keyboard.serialize({})), {});
        // Out of range, mistyped, too many layouts, a bad variant: left out, as input.lua does.
        compare(Keyboard.parse("return {\n  repeat_rate = 101,\n  repeat_delay = 50,\n}\n"), {});
        compare(Keyboard.parse("  repeat_rate = 1.5,\n"), {});
        compare(Keyboard.parse('  kb_layout = "us,fr,de,es,it",\n'), {});
        compare(Keyboard.parse('  kb_layout = "us,FR",\n'), {});
        // Variants that do not fit are dropped and the layouts stay, as input.lua does.
        compare(Keyboard.parse('  kb_layout = "us,fr",\n  kb_variant = "intl;x,bepo",\n').sources, [{layout: "us", variant: ""}, {layout: "fr", variant: ""}]);
        // A variant list of the wrong length: no variants.
        compare(Keyboard.parse('  kb_layout = "us,fr",\n  kb_variant = "intl",\n').sources, [{layout: "us", variant: ""}, {layout: "fr", variant: ""}]);
        // Ctrl for the Desktops (ADR-0098): written only when it was chosen; another value reads as the default.
        compare(Keyboard.parse(Keyboard.serialize({desktopKeys: "control"})), {desktopKeys: "control"});
        compare(Keyboard.serialize({desktopKeys: undefined}).indexOf("="), -1);
        compare(Keyboard.parse('  desktop_keys = "alt",\n'), {});
        // The writer never writes what the reader would refuse.
        compare(Keyboard.serialize({rate: 500, delay: 7, sources: [{layout: "US", variant: ""}]}).indexOf("="), -1);
    }

    // Hyprland takes at most 2000 ms: a longer delay in the file is no delay at all, never an error across the screen (A12-05).
    function test_delayWithinTheCompositorsLimit() {
        compare(Keyboard.parse("return {\n  repeat_delay = 3000,\n}\n"), {});
        compare(Keyboard.parse("return {\n  repeat_delay = 2000,\n}\n"), {delay: 2000});
        verify(Keyboard.DELAYS.every(d => d <= Keyboard.MAX_DELAY));
        compare(Keyboard.serialize({delay: 2500}).indexOf("repeat_delay"), -1);
    }

    function test_superAloneAndWindowsKeys() {
        const text = Keyboard.serialize({superAlone: "off", windowsKeys: true});
        verify(text.indexOf('super_alone = "off",') > 0 && text.indexOf("windows_keys = true,") > 0, text);
        compare(Keyboard.parse(text), {superAlone: "off", windowsKeys: true});
        compare(Keyboard.parse('return {\n  super_alone = "on",\n  windows_keys = "yes",\n}\n'), {});
    }

    function test_sessionAndStops() {
        compare(Keyboard.sessionSources("KEYMAP=fr\nXKBLAYOUT=fr\nXKBVARIANT=bepo\n"), [{layout: "fr", variant: "bepo"}]);
        compare(Keyboard.sessionSources('XKBLAYOUT="us,de"\nXKBVARIANT=",nodeadkeys"\n'), [{layout: "us", variant: ""}, {layout: "de", variant: "nodeadkeys"}]);
        compare(Keyboard.sessionSources(""), [{layout: "us", variant: ""}]);
        // The session's 40 a second and half a second are stops, and so is Omarchy's 250 ms.
        compare(Keyboard.RATES[Keyboard.nearestIndex(Keyboard.RATES, Keyboard.SESSION_RATE)], 40);
        compare(Keyboard.DELAYS[Keyboard.nearestIndex(Keyboard.DELAYS, Keyboard.SESSION_DELAY)], 500);
        verify(Keyboard.DELAYS.indexOf(250) >= 0);
        compare(Keyboard.RATES.length, 8);
        compare(Keyboard.DELAYS.length, 6);
        compare(Keyboard.RATES[0], 0);
    }

    function test_layouts() {
        const l = Keyboard.parseLayouts("! model\n  pc105 Generic 105-key PC\n! layout\n  us              English (US)\n  fr              French\n"
            + "! variant\n  intl            us: English (US, intl., with dead keys)\n  bepo            fr: French (BEPO)\n! option\n  grp:ctrl_space_toggle Ctrl+Space\n");
        // Sorted in the user's collation, as the UI lists them: the order of "English (US)" and
        // "English (US, intl., ...)" depends on the locale (")" before "," in C, after it in en_US), so the test checks
        // what holds in every locale: the same entries, each one not after the next under that collation, the language
        // groups apart and a name before the names it prefixes.
        const names = l.all.map(x => x.name);
        compare(names.slice().sort(), ["English (US)", "English (US, intl., with dead keys)", "French", "French (BEPO)"].sort());
        for (let i = 1; i < names.length; ++i)
            verify(names[i - 1].localeCompare(names[i]) <= 0, names[i - 1] + " sorts after " + names[i]);
        compare(names.slice(2), ["French", "French (BEPO)"]);
        verify(names.slice(0, 2).every(n => n.startsWith("English (US")));
        compare(Keyboard.sourceName({layout: "fr", variant: "bepo"}, l.names), "French (BEPO)");
        compare(Keyboard.sourceName({layout: "xx", variant: ""}, l.names), "xx");
        // In the person's language, the English name kept for the search; a name without a translation stays as it is.
        const fr = Keyboard.parseLayouts("! layout\n  fr              French\n  us              English (US)\n! variant\n  bepo            fr: French (BEPO)\n",
            {"French": "Français", "French (BEPO)": "Français (BÉPO)"});
        compare(Keyboard.sourceName({layout: "fr", variant: ""}, fr.names), "Français");
        compare(fr.all.find(x => x.variant === "bepo"), {layout: "fr", variant: "bepo", name: "Français (BÉPO)", english: "French (BEPO)"});
        compare(Keyboard.sourceName({layout: "us", variant: ""}, fr.names), "English (US)");
    }

    Component {
        id: fakeBackend
        QtObject {
            property string configFile: "/home/u/.config/grassfield/grassfield.json"
            property string bindingsFile: "/nowhere/bindings.lua"
            property var files: ({})
            property var writes: []
            property var asked: []
            signal finished(string tag, bool ok, string output)
            function query(argv: var, tag: string): void {
                asked.push(argv.join(" ") + " " + tag);
            }
            // ADR-0045: a command on PATH (none here) and Omarchy's read-only checks (recorded nowhere: no answer comes).
            function hasCommand(name: string): bool {
                return false;
            }
            function readOnlyQuery(argv: var, tag: string): void {
            }
            function readText(path: string): var {
                return {exists: files[path] !== undefined, ok: files[path] !== undefined, text: files[path] ?? ""};
            }
            function writeText(path: string, text: string): string {
                writes.push({path: path, text: text});
                files[path] = text;
                return "";
            }
        }
    }

    Component {
        id: fakeStore
        QtObject {
            function value(key: string): var {
                return "automatic";
            }
            function set(key: string, value: var): void {
            }
        }
    }

    function test_pageWritesOnlyWhatIsChosen() {
        const backend = createTemporaryObject(fakeBackend, testCase);
        backend.files = {"/etc/vconsole.conf": "XKBLAYOUT=fr\n"};
        const store = createTemporaryObject(fakeStore, testCase);
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/settings/qml/KeyboardPage.qml"));
        compare(comp.status, Component.Ready, comp.errorString());
        const page = createTemporaryObject(comp, testCase, {backend: backend, store: store, width: 700, height: 900});
        // Nothing chosen: the session's values and layout.
        compare(page.rateIndex, 6);
        compare(page.delayIndex, Keyboard.DELAYS.indexOf(500));
        compare(page.sources, [{layout: "fr", variant: ""}]);
        page.change("rate", 15);
        compare(backend.writes.length, 1);
        compare(backend.writes[0].path, "/home/u/.config/grassfield/keyboard.lua");
        compare(Keyboard.parse(backend.writes[0].text), {rate: 15});
        page.setSources([{layout: "fr", variant: ""}, {layout: "us", variant: "intl"}]);
        compare(Keyboard.parse(backend.writes[1].text), {rate: 15, sources: [{layout: "fr", variant: ""}, {layout: "us", variant: "intl"}]});
        compare(page.sources.length, 2);
    }

    // Sticky Keys keep Super for the next key: the switch of Super alone is off there, and says why.
    function test_superAloneWaitsForStickyKeys() {
        const backend = createTemporaryObject(fakeBackend, testCase);
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/settings/qml/KeyboardPage.qml"));
        const page = createTemporaryObject(comp, testCase, {backend: backend, store: createTemporaryObject(fakeStore, testCase), width: 700, height: 900});
        const find = item => {
            if (item instanceof Toggle && item.accessibleName === "Open Apps with the Super key")
                return item;
            for (const c of item.children || []) {
                const hit = find(c);
                if (hit)
                    return hit;
            }
            return null;
        };
        const toggle = find(page);
        verify(toggle !== null);
        verify(toggle.checked && toggle.enabled);
        page.choices = {stickyKeys: true};
        verify(!toggle.checked && !toggle.enabled);
        page.choices = {};
        verify(toggle.checked && toggle.enabled);
    }

    // The list is what the compositor answers when the button is pressed (A3-06), an empty one when it does not.
    function test_shortcutsAreAskedToTheCompositor() {
        const backend = createTemporaryObject(fakeBackend, testCase);
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/settings/qml/KeyboardPage.qml"));
        const page = createTemporaryObject(comp, testCase, {backend: backend, store: createTemporaryObject(fakeStore, testCase), width: 700, height: 900});
        shortcutsSpy.target = page;
        const answer = JSON.stringify([{modmask: 64, key: "", keycode: 11, description: "Go", release: false, submap: ""}]);
        backend.finished("keyboard.binds", true, answer);
        compare(shortcutsSpy.signalArguments[0][0], answer);
        compare(shortcutsSpy.signalArguments[0][1], null, "no table of the keyboards there");
        backend.finished("keyboard.binds", false, "");
        compare(shortcutsSpy.signalArguments[1][0], "");
        backend.finished("other", true, "");
        compare(shortcutsSpy.count, 2);
    }

    SignalSpy {
        id: shortcutsSpy
        signalName: "shortcutsRequested"
    }

    SignalSpy {
        id: changedSpy
        signalName: "changed"
    }

    function test_inputSourcesSheet() {
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/settings/qml/InputSourcesSheet.qml"));
        compare(comp.status, Component.Ready, comp.errorString());
        const sheet = createTemporaryObject(comp, testCase, {width: 700, height: 900});
        changedSpy.target = sheet;
        changedSpy.clear();
        sheet.openWith([{layout: "us", variant: ""}], {names: {}, all: []});
        sheet.add({layout: "fr", variant: "bepo"});
        compare(sheet.sources, [{layout: "us", variant: ""}, {layout: "fr", variant: "bepo"}]);
        compare(sheet.selected, 1);
        // A source already there is not added twice.
        sheet.add({layout: "us", variant: ""});
        compare(sheet.sources.length, 2);
        sheet.move(-1);
        compare(sheet.sources[0], {layout: "fr", variant: "bepo"});
        compare(sheet.selected, 0);
        sheet.add({layout: "de", variant: ""});
        sheet.add({layout: "es", variant: ""});
        sheet.add({layout: "it", variant: ""});
        compare(sheet.sources.length, Keyboard.MAX_LAYOUTS);
        // The fifth layout was not added: four changes (two adds, a move, two more adds less the refused one).
        compare(changedSpy.count, 4);
        compare(changedSpy.signalArguments[3][0].length, 4);
    }

    // A Latin layout always leads (Omarchy's list, the rule of input.lua's latin_first): the bindings resolve against the first
    // layout and a Latin password has to be typeable at the lock screen.
    function test_latinFirst() {
        verify(Keyboard.latin("us"));
        verify(Keyboard.latin("fr"));
        verify(!Keyboard.latin("ru"));
        verify(!Keyboard.latin("ara"));
        compare(Keyboard.NON_LATIN.length, 29);
        compare(Keyboard.latinFirst([{layout: "ru", variant: ""}]), [{layout: "us", variant: ""}, {layout: "ru", variant: ""}]);
        compare(Keyboard.latinFirst([{layout: "ru", variant: "phonetic"}, {layout: "ua", variant: ""}, {layout: "fr", variant: "bepo"}]),
            [{layout: "fr", variant: "bepo"}, {layout: "ru", variant: "phonetic"}, {layout: "ua", variant: ""}]);
        const kept = [{layout: "de", variant: ""}, {layout: "ru", variant: ""}];
        compare(Keyboard.latinFirst(kept), kept);
        const four = Keyboard.latinFirst(["ru", "ua", "by", "gr"].map(l => ({layout: l, variant: ""})));
        compare(four.map(s => s.layout), ["us", "ru", "ua", "by"]);
        compare(Keyboard.latinFirst([]), [{layout: "us", variant: ""}]);
    }

    function test_inputSourcesSheetKeepsLatinFirst() {
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/settings/qml/InputSourcesSheet.qml"));
        compare(comp.status, Component.Ready, comp.errorString());
        const sheet = createTemporaryObject(comp, testCase, {width: 700, height: 900});
        changedSpy.target = sheet;
        changedSpy.clear();
        // A single non-Latin layout (/etc/vconsole.conf): shown as the session applies it, U.S. first; nothing is written.
        sheet.openWith([{layout: "ru", variant: ""}], {names: {}, all: []});
        compare(sheet.sources, [{layout: "us", variant: ""}, {layout: "ru", variant: ""}]);
        compare(changedSpy.count, 0);
        // The last Latin source cannot be removed; another one can.
        sheet.selected = 0;
        verify(!sheet.canRemove);
        sheet.remove();
        compare(sheet.sources.length, 2);
        sheet.selected = 1;
        verify(sheet.canRemove);
        // A non-Latin layout never moves first, by key or by drag.
        sheet.move(-1);
        compare(sheet.sources[0].layout, "us");
        compare(changedSpy.count, 0);
        sheet.add({layout: "fr", variant: "bepo"});
        compare(changedSpy.count, 1);
        sheet.moveTo(0);
        compare(sheet.sources.map(s => s.layout), ["fr", "us", "ru"]);
        // Removing the first Latin source brings the next Latin one first.
        sheet.selected = 0;
        sheet.moveTo(2);
        compare(sheet.sources.map(s => s.layout), ["us", "ru", "fr"]);
        sheet.selected = 0;
        verify(sheet.canRemove);
        sheet.remove();
        compare(sheet.sources, [{layout: "fr", variant: "bepo"}, {layout: "ru", variant: ""}]);
        compare(changedSpy.signalArguments[changedSpy.count - 1][0], sheet.sources);
    }

    // The login screen types with the system's layouts: said while they differ, and changed by the button, never by itself.
    Component {
        id: loginBackend
        QtObject {
            property string vconsole: "KEYMAP=us\nXKBLAYOUT=us\n"
            property var ops: []
            signal finished(string tag, bool ok, string output)
            signal failed(string tag, string reason)
            function readText(path: string): var {
                return {ok: path === "/etc/vconsole.conf", exists: true, text: path === "/etc/vconsole.conf" ? vconsole : ""};
            }
            function act(what: string, op: var, tag: string): bool {
                ops.push(op);
                return true;
            }
            function busy(tag: string): bool {
                return false;
            }
        }
    }

    function test_inputSourcesAtLogin() {
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/settings/qml/InputSourcesSheet.qml"));
        const backend = createTemporaryObject(loginBackend, testCase);
        const sheet = createTemporaryObject(comp, testCase, {width: 700, height: 900, backend: backend, system: backend});
        const names = {names: {us: "English (US)", fr: "French"}, all: []};
        sheet.openWith([{layout: "us", variant: ""}], names);
        const button = findChild(sheet, "useAtLogin");
        verify(!button.visible, "the same layouts: nothing to do");
        sheet.add({layout: "fr", variant: "bepo"});
        verify(button.visible);
        compare(backend.ops, [], "a person's own layouts never change the login screen by themselves");
        button.clicked();
        compare(backend.ops, [{op: "keyboard.login", layout: "us,fr", variant: ",bepo"}]);
        backend.failed("keyboard.login", "not allowed: the system refused the request");
        verify(sheet.errorText.indexOf("not allowed") > 0);
        verify(button.visible);
        backend.vconsole = 'KEYMAP=us\nXKBLAYOUT="us,fr"\nXKBVARIANT=",bepo"\n';
        backend.finished("keyboard.login", true, "");
        compare(sheet.errorText, "");
        verify(!button.visible);
        compare(Keyboard.loginKeyboard([]), null);
        compare(Keyboard.loginKeyboard([{layout: "us; rm", variant: ""}]), null);
        verify(!Keyboard.sameSources([{layout: "us", variant: ""}], [{layout: "us", variant: "intl"}]));
        verify(Keyboard.sameSources([{layout: "us"}], [{layout: "us", variant: ""}]));
    }

    // A12-01 (ADR-0097): Omarchy's input methods stand beside the layouts: offered first, added in Omarchy's terminal, listed from fcitx5's
    // profile and taken out through it.
    Component {
        id: methodBackend
        QtObject {
            property string configFile: "/home/u/.config/grassfield/grassfield.json"
            property bool omarchy: true
            property string profile: "[Groups/0]\nName=Default\nDefault Layout=fr\n[Groups/0/Items/0]\nName=keyboard-fr\nLayout=\n[Groups/0/Items/1]\nName=hangul\nLayout=us\n"
            property var ops: []
            signal finished(string tag, bool ok, string output)
            signal failed(string tag, string reason)
            function readText(path: string): var {
                return path === "/home/u/.config/fcitx5/profile" ? {ok: true, exists: true, text: profile} : {ok: false, exists: false, text: ""};
            }
            function hasCommand(name: string): bool {
                return omarchy && name === "omarchy-setup-input";
            }
            function act(what: string, op: var, tag: string): bool {
                ops.push(op);
                return true;
            }
            function busy(tag: string): bool {
                return false;
            }
        }
    }

    // An object that lives as long as the test case (a page reads it until it is gone).
    function made(component: Component, properties: var): var {
        return component.createObject(testCase, properties);
    }

    function test_inputMethods() {
        const backend = testCase.made(methodBackend, {});
        const sheet = createTemporaryObject(Qt.createComponent(Qt.resolvedUrl("../../apps/settings/qml/InputSourcesSheet.qml")), testCase, {width: 700, height: 900, backend: backend, system: backend});
        const layouts = {names: {fr: "French"}, all: [{layout: "jp", variant: "", name: "Japonais", english: "Japanese"}, {layout: "jp", variant: "kana", name: "Japonais (Kana)", english: "Japanese (Kana)"}]};
        let asked = null;
        const setups = [];
        sheet.addRequested.connect((l, used, offered) => asked = {layouts: l, used: used, offered: offered});
        sheet.methodRequested.connect(id => setups.push(id));
        sheet.openWith([{layout: "fr", variant: ""}], layouts);
        compare(sheet.methods, ["hangul"]);
        verify(findChild(sheet, "inputMethods").visible);
        verify(sheet.message.indexOf("Ctrl+Space") > 0);
        compare(sheet.offered().map(m => m.method), ["mozc", "pinyin", "chewing", "cangjie5"], "the one in use is not offered again");
        sheet.addRequested(layouts, sheet.sources, sheet.offered());
        // The picker: the method first for "japan" in either language, then the layouts of that name.
        const picker = createTemporaryObject(Qt.createComponent(Qt.resolvedUrl("../../apps/settings/qml/LayoutPickerSheet.qml")), testCase, {width: 700, height: 900});
        const picked = [];
        picker.picked.connect(s => picked.push(s));
        picker.openWith(asked.layouts, asked.used, asked.offered);
        picker.setField("japan");
        compare(picker.matches.map(m => m.method ?? m.layout + m.variant), ["mozc", "jp", "jpkana"]);
        picker.setField("日本");
        compare(picker.matches.map(m => m.method), ["mozc"]);
        // The picker is closed by then: the sheet that follows keeps the keyboard.
        const open = [];
        picker.picked.connect(() => open.push(picker.shown));
        picker.confirm();
        compare(picked, [{method: "mozc"}]);
        compare(open, [false]);
        sheet.add(picked[0]);
        compare(setups, ["input-mozc"]);
        verify(!sheet.shown, "Omarchy's sheet follows");
        compare(sheet.sources.length, 1, "no layout was added");
        // Taken out: fcitx5 is given the rest, then asked to keep it.
        sheet.openWith([{layout: "fr", variant: ""}], layouts);
        sheet.removeMethod("hangul");
        compare(backend.ops[0].slice(6), ["SetInputMethodGroupInfo", "ssa(ss)", "Default", "fr", "1", "keyboard-fr", ""]);
        backend.finished("input-method.act", true, "");
        compare(backend.ops[1].slice(6), ["Save"]);
        backend.profile = backend.profile.replace(/\[Groups\/0\/Items\/1\][^]*$/, "");
        backend.finished("input-method-save.act", true, "");
        compare(sheet.methods, []);
        verify(!findChild(sheet, "inputMethods").visible);
        sheet.removeMethod("hangul");
        verify(sheet.errorText !== "");
        // Without Omarchy's command nothing is offered.
        backend.omarchy = false;
        compare(sheet.offered(), []);
    }

    function test_inputSourcesDrag() {
        const comp = Qt.createComponent(Qt.resolvedUrl("../../apps/settings/qml/InputSourcesSheet.qml"));
        compare(comp.status, Component.Ready, comp.errorString());
        const sheet = createTemporaryObject(comp, testCase, {width: 700, height: 900});
        changedSpy.target = sheet;
        changedSpy.clear();
        sheet.openWith([{layout: "us", variant: ""}, {layout: "ru", variant: ""}, {layout: "fr", variant: ""}], {names: {}, all: []});
        const list = findChild(sheet, "inputSourceList");
        verify(list);
        const row = list.height / sheet.sources.length;
        waitForRendering(sheet);
        // A press selects; a drag moves the pressed source row by row (here the third to the first).
        mousePress(list, list.width / 2, row * 2.5);
        compare(sheet.selected, 2);
        mouseMove(list, list.width / 2, row * 1.5);
        mouseMove(list, list.width / 2, row * 0.5);
        mouseRelease(list, list.width / 2, row * 0.5);
        compare(sheet.sources.map(s => s.layout), ["fr", "us", "ru"]);
        compare(sheet.selected, 0);
        // Dragging the non-Latin source to the top is refused.
        mousePress(list, list.width / 2, row * 2.5);
        mouseMove(list, list.width / 2, row * 1.5);
        mouseMove(list, list.width / 2, row * 0.5);
        mouseRelease(list, list.width / 2, row * 0.5);
        compare(sheet.sources.map(s => s.layout), ["fr", "ru", "us"]);
        // A plain click selects and moves nothing.
        const before = changedSpy.count;
        mouseClick(list, list.width / 2, row * 0.5);
        compare(sheet.selected, 0);
        compare(changedSpy.count, before);
    }
}
