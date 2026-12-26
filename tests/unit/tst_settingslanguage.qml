pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/settings/qml" as SettingsQml
import "../../apps/settings/qml/General.js" as General

// Settings > General > Language & Region: the Select Text in Images row (ADR-0045 OC-2,
// docs/specs/settings.md), on by default, writing preview.textInImages. The store, the backend and the system are fakes (a
// dev session: Omarchy's language commands are never asked).
TestCase {
    id: testCase
    name: "SettingsLanguage"
    width: 508
    height: 900
    visible: true
    when: windowShown

    Component {
        id: storeComponent
        QtObject {
            property var values: Object.assign({}, SettingsContract.ALL_DEFAULTS)
            property var writes: []
            function value(key: string): var {
                return values[key];
            }
            function set(key: string, v: var): bool {
                const e = {};
                e[key] = v;
                writes.push(e);
                values = Object.assign({}, values, e);
                return true;
            }
        }
    }

    QtObject {
        id: fakeBackend
        property bool omarchyLanguage: false
        property var pendingActions: ({})
        signal finished(string tag, bool ok, string output)
        function regionLocales(): var {
            return [];
        }
        property var spoken: ["en"]
        function interfaceLanguages(): var {
            return spoken;
        }
        function languageNames(english: var): var {
            return english;
        }
    }

    QtObject {
        id: fakeSystem
        property bool dev: true
        property bool suppressedNote: false
        property var errors: ({})
        function query(argv: var, tag: string): void {
        }
        function act(name: string, argv: var, tag: string): bool {
            return false;
        }
    }

    Component {
        id: pageComponent
        SettingsQml.LanguagePage {
            width: 508
            height: 900
            backend: fakeBackend
            system: fakeSystem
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

    // A2a-42, A2a-43: Grassfield's own languages come first, the second name is the interface's and goes when it says the same, and the
    // group says what becomes of Grassfield in another language, before and after the choice.
    function test_languagesGrassfieldSpeaks() {
        const list = [{name: "English", code: "en", english: "English"}, {name: "Deutsch", code: "de", english: "German"}, {name: "Español (México)", code: "es-MX", english: "Spanish (Mexico)"},
            {name: "Français", code: "fr", english: "French"}, {name: "Português (Brasil)", code: "pt-BR", english: "Portuguese (Brazil)"}, {name: "Kiswahili", code: "sw", english: "Swahili"}];
        const french = ["anglais", "allemand", "espagnol", "français", "portugais", ""];
        compare(General.languageChoices(list, ["en", "fr"], french, "%1 — %2").map(i => i.text),
            ["English — anglais", "Français", "Deutsch — allemand", "Español (México)", "Português (Brasil)", "Kiswahili"]);
        // Two Chinese with one name in iso-codes are told apart; a name written from right to left keeps the others' side of the list.
        const chinese = [{name: "简体中文", code: "zh-CN", english: "Chinese (Simplified)"}, {name: "繁體中文", code: "zh-TW", english: "Chinese (Traditional)"}, {name: "العربية", code: "ar", english: "Arabic"}];
        compare(General.languageChoices(chinese, [], General.writingNamed(["chinois", "chinois", "arabe"], chinese, "%1 simplifié", "%1 traditionnel"), "%1 — %2").map(i => i.text),
            ["简体中文 — chinois simplifié", "繁體中文 — chinois traditionnel", "\u200eالعربية — arabe"]);
        compare(General.languageChoices(list, ["en"], undefined, "%1 — %2").map(i => i.id), ["en", "de", "es-MX", "fr", "pt-BR", "sw"]);
        verify(General.languageSpoken("fr", ["en", "fr"]) && General.languageSpoken("pt-BR", ["pt_BR"]) && General.languageSpoken("es-MX", ["es"]));
        verify(!General.languageSpoken("pt", ["pt_BR"]) && !General.languageSpoken("de", ["en", "fr"]));
        const store = createTemporaryObject(storeComponent, testCase);
        fakeBackend.spoken = ["en", "fr"];
        const page = createTemporaryObject(pageComponent, testCase, {store: store});
        page.languages = list;
        const note = () => find(page.contentItem, i => i.caption === "Preferred Languages").footnote;
        page.changed = "";
        fakeBackend.omarchyLanguage = true;
        compare(note(), "Grassfield speaks English and French. With another language, your other apps follow it and Grassfield is in English.");
        page.changed = "de";
        verify(note().indexOf("Grassfield is not translated into it yet") > 0, note());
        page.changed = "fr";
        compare(note(), "Log out and back in to use Français everywhere.");
        fakeBackend.omarchyLanguage = false;
        fakeBackend.spoken = ["en"];
    }

    // A changed language needs a new session: the page offers it at once (usage audit of 2026-12-24).
    function test_logOutIsOffered() {
        const store = createTemporaryObject(storeComponent, testCase);
        const page = createTemporaryObject(pageComponent, testCase, {store: store});
        const row = find(page.contentItem, i => i.objectName === "languageLogOut");
        verify(row, "the row");
        verify(!row.visible, "not before a change");
        page.changed = "fr";
        verify(row.visible);
        const spy = createTemporaryObject(spyComponent, testCase, {target: page, signalName: "logOutRequested"});
        find(row, i => i.text === "Log Out…" && i.clicked !== undefined).clicked();
        compare(spy.count, 1);
    }

    Component {
        id: spyComponent
        SignalSpy {}
    }

    function test_selectTextInImages() {
        const store = createTemporaryObject(storeComponent, testCase);
        const page = createTemporaryObject(pageComponent, testCase, {store: store});
        verify(page);
        const row = find(page.contentItem, i => i.title === "Select Text in Images");
        verify(row, "the row");
        compare(row.subtitle, "Viewer and Glance recognise the text and QR codes in images, so you can copy the text or open the link.", "what the row does, not its title again");
        const toggle = find(page.contentItem, i => i.accessibleName === "Select Text in Images" && i.checked !== undefined);
        verify(toggle, "its switch");
        verify(toggle.checked, "on by default");
        toggle.toggled(false);
        compare(store.writes[store.writes.length - 1], {"preview.textInImages": false});
        verify(!toggle.checked);
        toggle.toggled(true);
        compare(store.writes[store.writes.length - 1], {"preview.textInImages": true});
    }
}
