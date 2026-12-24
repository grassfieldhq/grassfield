import QtQuick
import QtTest
import Grassfield.Ui

// The one vocabulary and matcher of the searches that find a setting (Grassfield.Ui SearchIndex; cahier des charges § 6.6, R-8.4;
// usage audit of 2026-12-24, T3), and the sidebar width its names ask for (SidebarPanel.fittedWidth, D11).
TestCase {
    id: tc

    name: "SearchIndex"
    when: windowShown
    visible: true
    width: 400
    height: 300

    Component {
        id: panelComp
        SidebarPanel {
            baseWidth: Tokens.settingsSidebarWidth
        }
    }

    // The French names of a few pages: the matcher reads what it is given, whatever the language of this run.
    readonly property var french: [
        {id: "wifi", title: "Wi-Fi", keywords: "sans fil réseau internet", also: "wifi wlan"},
        {id: "displays", title: "Écrans", keywords: "moniteur écran résolution", also: "veilleuse night light"},
        {id: "appearance", title: "Apparence", keywords: "sombre clair thème", also: "dark mode mode sombre"},
        {id: "lock", title: "Écran verrouillé", keywords: "inactivité mot de passe", also: ""},
        {id: "desktop", title: "Bureau et Dock", keywords: "afficher masquer icônes", also: ""},
        {id: "keyboard", title: "Clavier", keywords: "raccourcis touches", also: "azerty"},
        {id: "accessibility-keyboard", title: "Clavier", keywords: "touches rémanentes", also: ""}
    ]

    function fr(q) {
        return SearchIndex.matchPages(tc.french, q).map(h => h.page.id);
    }
    function en(q) {
        return SearchIndex.matchPages(SearchIndex.pages(), q).map(h => h.page.id);
    }

    function test_fold() {
        compare(SearchIndex.fold("Wi-Fi"), "wi fi");
        compare(SearchIndex.fold("  Écran  d’accueil "), "ecran d accueil");
        compare(SearchIndex.fold("Cœur\u00a0:\u202fnœud"), "coeur noeud");
        compare(SearchIndex.fold(null), "");
        compare(SearchIndex.fold("…"), "");
    }

    // Case, accents, hyphens and spaces do not count.
    function test_spelling() {
        for (const q of ["wifi", "Wi-Fi", "wi fi", "WIFI", "wi-fi "])
            compare(en(q)[0], "wifi", q);
        for (const q of ["ecran", "écran", "ECRAN", "écrans", "ecrans"])
            compare(fr(q)[0], "displays", q);
        compare(fr("ecran"), ["displays", "lock"]);
        compare(fr("mode sombre")[0], "appearance");
        compare(fr("bluetooth"), []);
        compare(en("blue tooth")[0], "bluetooth");
    }

    // The words in any order, the small ones dropped; English words find the page in French, and the other way round.
    function test_wordsAndLanguages() {
        compare(fr("sombre mode"), ["appearance"]);
        compare(fr("le mot de passe"), ["lock"]);
        compare(fr("dark")[0], "appearance");
        compare(en("mode sombre")[0], "appearance");
        compare(en("fond d'écran")[0], "wallpaper");
        compare(en("souris")[0], "mouse");
        compare(en("second screen")[0], "displays");
        compare(en("night light")[0], "displays");
        compare(en("imprimante")[0], "printers");
        compare(fr("de"), ["lock"], "a small word alone is a word like any other");
    }

    // A word matches at its beginning: "fich" is in the middle of "afficher".
    function test_neverTheMiddleOfAWord() {
        compare(fr("fich"), []);
        compare(fr("affich"), ["desktop"]);
        compare(fr("ran"), []);
    }

    // One typo from four letters, only when nothing matches as typed, and told as one.
    function test_oneTypo() {
        for (const q of ["clvaier", "clavuer", "claver", "claviier"])
            compare(fr(q)[0], "keyboard", q);
        verify(SearchIndex.matchPages(tc.french, "clvaier")[0].typo);
        verify(!SearchIndex.matchPages(tc.french, "clavier")[0].typo);
        compare(fr("clqvuer"), [], "two typos");
        compare(fr("wfi"), [], "under four letters");
        compare(en("bluetoth")[0], "bluetooth");
        compare(en("blutooth")[0], "bluetooth");
        verify(!SearchIndex.typoWord("wire", "fire"), "the first letter counts");
        // A typo scores under every real match.
        verify(SearchIndex.matchPages(tc.french, "clvaier")[0].score < 50);
        verify(SearchIndex.matchPages(tc.french, "raccourci")[0].score >= 50);
    }

    function test_order() {
        // The title before a keyword, the exact name first.
        compare(en("sound")[0], "sound");
        compare(en("keyboard").slice(0, 2), ["keyboard", "accessibility-keyboard"]);
        compare(en("lock")[0], "lock");
        compare(en("vpn")[0], "vpn");
        verify(en("wifi").indexOf("menubar") < 0, "Menu Bar is not an answer to Wi-Fi");
    }

    function test_emptyAndUnknown() {
        compare(en(""), []);
        compare(en("   "), []);
        compare(en("zzzz"), []);
        verify(SearchIndex.known("accessibility-motion"));
        verify(!SearchIndex.known("rm -rf"));
        verify(!SearchIndex.known(""));
        verify(!SearchIndex.known(undefined));
    }

    function test_pages() {
        const list = SearchIndex.pages();
        verify(list.length >= 44, "every page of Settings: " + list.length);
        const ids = new Set(), icons = new Set();
        for (const p of list) {
            verify(!ids.has(p.id), "one id: " + p.id);
            verify(!icons.has(p.icon), "one symbol, one meaning: " + p.icon);
            ids.add(p.id);
            icons.add(p.icon);
            verify(p.title !== "" && p.keywords !== "", p.id);
            verify((p.group !== undefined) !== (p.parent !== undefined), p.id + ": a group or a hub");
            if (p.parent !== undefined)
                verify(list.some(h => h.id === p.parent && h.group !== undefined), p.id + ": its hub");
            // Its own name finds it (two pages are named Keyboard: the sidebar's one comes first).
            verify(SearchIndex.matchPages(list, p.title).some(h => h.page.id === p.id && h.score === 100), p.id + " by its name");
        }
    }

    function test_available() {
        const list = SearchIndex.pages();
        const ids = has => SearchIndex.available(list, has).map(p => p.id);
        const desktop = ids({battery: false, mouse: true, trackpad: false});
        verify(desktop.indexOf("energy") >= 0 && desktop.indexOf("battery") < 0);
        verify(desktop.indexOf("mouse") >= 0 && desktop.indexOf("trackpad") < 0);
        const laptop = ids({battery: true, mouse: false, trackpad: true});
        verify(laptop.indexOf("battery") >= 0 && laptop.indexOf("energy") < 0);
        verify(laptop.indexOf("mouse") < 0 && laptop.indexOf("trackpad") >= 0);
    }

    function test_asksForAction() {
        for (const q of ["turn wifi off", "couper le wifi", "désactiver bluetooth", "wifi off", "Éteindre le wifi", "disable wifi"])
            verify(SearchIndex.asksForAction(q), q);
        for (const q of ["wifi", "wi-fi", "bluetooth", "réseau sans fil", "airplane mode"])
            verify(!SearchIndex.asksForAction(q), q);
    }

    // The sidebar grows with its longest name, up to sidebar.maxWidth, and never under its own width.
    function test_sidebarWidth() {
        const panel = createTemporaryObject(panelComp, tc);
        const room = Tokens.spacingSm * 4;
        panel.labelRoom = room;
        panel.labels = ["Son"];
        compare(panel.fittedWidth, PixelGrid.snap(Tokens.settingsSidebarWidth, panel.pixelRatio));
        panel.labels = ["Son", "Confidentialité et sécurité de tous les comptes"];
        verify(panel.fittedWidth > Tokens.settingsSidebarWidth);
        verify(panel.fittedWidth <= Tokens.sidebarMaxWidth);
        panel.labels = ["x".repeat(400)];
        compare(panel.fittedWidth, PixelGrid.snap(Tokens.sidebarMaxWidth, panel.pixelRatio));
        panel.labels = [];
        compare(panel.fittedWidth, PixelGrid.snap(Tokens.settingsSidebarWidth, panel.pixelRatio));
    }
}
