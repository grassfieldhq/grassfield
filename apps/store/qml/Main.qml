pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Store.js" as Store
import "StoreNav.js" as StoreNav

// Grassfield Store (ADR-0037, spec SR1-SR12, SR23, SR24): the sidebar (search, Discover, the catalog's sections, the
// categories, Updates and Installed) and the page on the right, with Back and Forward in the toolbar. App windows
// are opaque (master-prompt 5.5). Step 2 reads only: no app is installed, removed or opened from here yet.
Window {
    id: root

    // Set by the launcher (src/main.cpp).
    required property var backend
    // The registrar is there (kept up to date by src/main.cpp): the window exports its menus to the global menu bar.
    required property bool globalMenu
    // --page: the page to open first (discover, section:<id>, category:<id>, app:<id>, search:<words>, installed, updates; categories, a
    // page the Store no longer has, is Discover, which shows them).
    property string startPage: ""
    // ADR-0015: this window draws its own chrome (the lights over the sidebar, the toolbar over the page).
    property string gfChromeRole: "store"
    readonly property alias searchField: sidebar.search
    // The page shown and its kind (section, category, app, search, installed, updates, type); the tests read them.
    readonly property alias page: pageLoader.item
    readonly property alias pageKind: pageLoader.page

    title: qsTr("Grassfield Store")
    width: Tokens.storeWindowWidth
    height: Tokens.storeWindowHeight
    minimumWidth: Tokens.storeWindowMinWidth
    minimumHeight: Tokens.storeWindowMinHeight
    visible: true
    color: Appearance.colors.windowBackground

    // ---- Data, read again at each new snapshot (StoreBackend::dataChanged).
    property var sections: []
    property var categories: []
    property var recent: []

    // The sidebar's three groups (SR1, ADR-0107): what the catalogue offers, the categories, this computer. Discover is there before
    // the first snapshot too: the rows and the keys do not move when it comes.
    readonly property var sidebarItems: (root.sections.length > 0 ? root.sections : [{id: "discover", symbol: "discover", builtIn: true}]).map(s => ({
                key: "section:" + s.id,
                page: "section",
                id: s.id,
                group: "",
                title: s.builtIn ? qsTr("Discover") : s.title,
                icon: Store.symbolIcon(s.symbol)
            })).concat(root.categories.map(c => ({
                key: "category:" + c.id,
                page: "category",
                id: c.id,
                group: "categories",
                title: c.title,
                icon: Store.symbolIcon(c.symbol)
            })), [{key: "updates", page: "updates", id: "", group: "computer", title: qsTr("Updates"), icon: "arrow-down-circle", count: root.backend.updates.count || 0},
                {key: "installed", page: "installed", id: "", group: "computer", title: qsTr("Installed"), icon: "checkmark"}])
    // Those with a key, Ctrl+1 to Ctrl+3 (owner decision Q-144): the same whatever the catalogue adds between them.
    readonly property var keyItems: root.sidebarItems.filter(i => i.key === "section:discover" || i.key === "updates" || i.key === "installed")

    // A new snapshot (SU-06): the page shown is not made again; its data bindings read the backend again (dataRevision),
    // and its lists change in place (AppGrid's keyed model), so nothing under the pointer is re-created and the scroll stays.
    property int dataRevision: 0

    function reload(): void {
        root.sections = root.backend.sections();
        root.categories = root.backend.categories();
        root.recent = root.backend.recentApps();
        root.dataRevision++;
        if (pageLoader.page === "search" && pageLoader.item)
            root.requestSearch((pageLoader.item as SearchPage).query, true);
        // --page waits for the first data: a section's row exists only then.
        if (root.waitingPage !== "" && root.backend.revision > 0) {
            const page = root.waitingPage;
            root.waitingPage = "";
            root.openPage(page);
        }
    }

    property string waitingPage: ""

    Connections {
        target: root.backend
        function onDataChanged(): void {
            root.reload();
        }
    }

    // ---- Navigation (StoreNav.js): pages with their scroll, the sidebar row each belongs to.
    property var nav: StoreNav.start({page: "section", id: "discover", tab: "section:discover"})
    readonly property bool canBack: StoreNav.canBack(root.nav)
    readonly property bool canForward: StoreNav.canForward(root.nav)
    // Read in handlers through root.nav.current: a handler of navChanged may run before this binding is updated.
    readonly property var current: root.nav.current

    function currentScroll(): real {
        return (pageLoader.item as ScrollPage)?.scroll ?? 0;
    }

    function visit(entry: var): void {
        root.nav = StoreNav.visit(root.nav, entry, root.currentScroll());
    }

    function pick(key: string): void {
        const item = root.sidebarItems.find(i => i.key === key);
        if (!item)
            return;
        sidebar.search.text = "";
        root.visit({page: item.page, id: item.id, tab: key});
    }

    function openApp(id: string): void {
        root.visit({page: "app", id: id, tab: root.nav.current.tab});
    }

    function openCategory(id: string): void {
        sidebar.search.text = "";
        root.visit({page: "category", id: id, tab: "category:" + id});
    }

    function openInstalled(): void {
        sidebar.search.text = "";
        root.visit({page: "installed", id: "", tab: "installed"});
    }

    function goBack(): void {
        root.nav = StoreNav.back(root.nav, root.currentScroll());
        root.syncSearchField();
    }

    function goForward(): void {
        root.nav = StoreNav.forward(root.nav, root.currentScroll());
        root.syncSearchField();
    }

    // The field shows the query of a search page and is empty elsewhere.
    function syncSearchField(): void {
        sidebar.search.text = root.nav.current.page === "search" ? root.nav.current.query : "";
    }

    // Typing searches at once (SR6): the first key opens the results page, the next ones change it in place; clearing the
    // field goes back to the page before it. The results are of the whole Store: no row of the sidebar is selected with them (VQ-052).
    function search(text: string): void {
        if (text.trim() === "") {
            if (root.nav.current.page === "search")
                root.goBack();
            return;
        }
        const entry = {page: "search", id: "", query: text, tab: ""};
        root.nav = root.nav.current.page === "search" ? StoreNav.replace(root.nav, entry) : StoreNav.visit(root.nav, entry, root.currentScroll());
    }

    function focusSearch(): void {
        sidebar.search.forceActiveFocus(Qt.ShortcutFocusReason);
        sidebar.search.selectAll();
    }

    // ---- Get, Open and Uninstall… (spec SR13-SR22): the sheet asks first (OperationSheet), the backend's queue runs
    // (operations.h). An app's button, its product page and its context menu call these.
    function requestGet(app: var): void {
        opSheet.show(Object.assign({}, app, root.backend.app(app.id)), "install");
    }

    // An install the system's age stopped (Store.needsUpdate): asked again, its sheet offering "Update, Then Install"; Software
    // Update when that is what ran already, or when the Store cannot run it.
    function updateFor(id: string, result: var): void {
        root.backend.dismiss(id);
        const app = root.backend.app(id);
        if (result && result.kind === "install" && (result.outcome === "outdated" || result.outcome === "unfinished")
                && root.backend.canUpdateFirst === true && app.id !== undefined)
            root.requestGet(app);
        else
            root.backend.openSoftwareUpdate();
    }

    // The system's update an install asked for is done (ADR-0080 s3): what yay builds is asked again, with its new plan.
    Connections {
        target: root.backend
        function onConfirmAfterUpdate(id: string): void {
            const app = root.backend.app(id);
            if (app.id !== undefined && !opSheet.visible)
                root.requestGet(app);
        }
    }

    function requestUninstall(app: var): void {
        opSheet.show(Object.assign({}, app, root.backend.app(app.id)), "remove");
    }

    // "--page=uninstall:<application entry>" (ADR-0046 D1): the launcher or Files asks, from another process, so this only OPENS the
    // Store's own alert (OperationSheet, handedOver): the app by its Store name and icon, the packages -Rns takes, Cancel the
    // default. Nothing runs until Delete is pressed here. An entry the Store does not know is said in the notice bar.
    function uninstallEntry(entry: string): void {
        // A sheet already open keeps its app: a second hand-over (any peer can send one) must not switch what the user is about
        // to confirm. The window still comes forward (main.cpp), and the user asks again once the alert is answered.
        if (opSheet.visible)
            return;
        const id = root.backend.appForEntry(entry);
        const app = id === "" ? null : root.backend.app(id);
        if (!app || app.id === undefined) {
            root.transientNotice = qsTr("The Store can’t uninstall this app.");
            return;
        }
        opSheet.show(Object.assign({}, app, root.backend.app(id)), "remove", true);
    }

    // "--page=translations" (Settings > General > Language & Region): the translations the installed apps lack, in one sheet.
    function installTranslations(): void {
        if (!opSheet.visible)
            opSheet.show({id: "store:translations", name: qsTr("Translations"), kind: "translations"}, "install");
    }

    // A Flatpak's Update, and Update All of the Flatpak group (step 4): the sheet asks only when an update lets an app reach
    // more than before (OperationSheet.showUpdate).
    function requestUpdate(app: var): void {
        opSheet.showUpdate(Object.assign({}, app, root.backend.app(app.id)));
    }

    function updateAllFlatpaks(): void {
        opSheet.showUpdate({id: "store:flatpak-updates", name: qsTr("Flatpak apps"), kind: "flatpak"});
    }

    // The search by document type (ADR-0035 5c-3): Files' "Search the Store" opens it (--page=type:<type>).
    function openType(type: string): void {
        sidebar.search.text = "";
        root.visit({page: "type", id: type, tab: ""});
    }

    function launchApp(app: var): void {
        if (!root.backend.open(app.id))
            root.transientNotice = qsTr("“%1” could not be opened.").arg(app.name || "");
    }

    // The search runs on the backend's worker (SU-06 note): typing waits for a pause of a few keys before it asks; the answer
    // fills the results page when its query is still the one shown (searchResults). `now`: asked at once (a page opened on
    // a query, a new snapshot).
    property string pendingQuery: ""
    function requestSearch(query: string, now: bool): void {
        if (pageLoader.page === "search" && pageLoader.item)
            (pageLoader.item as SearchPage).searching = true;
        root.pendingQuery = query;
        if (now) {
            searchDelay.stop();
            root.backend.searchAsync(query);
        } else {
            searchDelay.restart();
        }
    }

    Timer {
        id: searchDelay
        interval: 120 // a pause between keys (logic, not a design value: ADR-0039 D7)
        onTriggered: root.backend.searchAsync(root.pendingQuery)
    }

    // pacman's message and what to do, for the last operation of an app (SR19).
    // The AUR (SR7): Return on the search field asks it for the query on the page; its answer fills that page's section
    // when the query has not changed meanwhile.
    function searchAur(): void {
        if (pageLoader.page !== "search" || !pageLoader.item || !root.backend.sources.aur)
            return;
        const results = pageLoader.item as SearchPage;
        results.aurState = "asking";
        results.aurResults = [];
        root.backend.searchAur(results.query);
    }

    Connections {
        target: root.backend
        function onAurResults(term: string, apps: var, problem: string): void {
            if (pageLoader.page !== "search" || !pageLoader.item)
                return;
            const results = pageLoader.item as SearchPage;
            if (results.query !== term)
                return;
            results.aurResults = apps;
            results.aurState = problem === "" ? "done" : problem;
        }
        function onSearchResults(query: string, apps: var): void {
            if (pageLoader.page !== "search" || !pageLoader.item)
                return;
            const results = pageLoader.item as SearchPage;
            if (results.query !== query)
                return;
            results.results = apps;
            results.searching = false;
        }
        function onBuildScript(id: string, text: string, ok: bool): void {
            if (id === root.buildScriptFor && textSheet.visible)
                textSheet.text = ok ? text : qsTr("The build script could not be fetched. Try again later.");
        }
    }

    // An AUR package's build script (its PKGBUILD, SR11), fetched when asked, shown as plain text (ADR-0037 e.6).
    property string buildScriptFor: ""
    function showBuildScript(app: var): void {
        root.buildScriptFor = app.id;
        textSheet.show(qsTr("Build Script of “%1”").arg(app.name),
                       qsTr("The script yay runs to build this package, as the AUR has it now. Read it before you install it: yay fetches it again when it builds, and the package’s other files, such as a script run with administrator rights when it is installed, are not shown here."),
                       qsTr("Loading…"));
        root.backend.requestBuildScript(app.id);
    }

    function showDetails(id: string): void {
        const r = root.backend.results[id];
        if (r)
            textSheet.show(Store.resultText(r) || qsTr("Details"), r.name || "", r.details || qsTr("No message was recorded."), true);
    }

    // The context menu of an installed app's item (SR22), at (x, y) in `item`'s coordinates.
    function showAppMenu(app: var, item: Item, x: real, y: real): void {
        const actions = root.backend.actions(app.id);
        if (!actions.installed)
            return;
        const items = [];
        if (actions.launcher)
            items.push({id: "open", text: qsTr("Open")});
        if (app.page !== false)
            items.push({id: "page", text: qsTr("Show in Store")});
        items.push({separator: true});
        items.push({id: "uninstall", text: qsTr("Uninstall…"), enabled: actions.uninstall === "" && !root.backend.operations.some(o => o.app === app.id)});
        appMenu.app = app;
        appMenu.items = items;
        appMenu.focusBack = item;
        const p = item.mapToItem(root.contentItem, x, y);
        appMenu.openAt(p.x, p.y);
    }

    // A notice that goes after a while (an app that could not be opened).
    property string transientNotice: ""
    Timer {
        running: root.transientNotice !== ""
        interval: Tokens.storeNoticeLifetime
        onTriggered: root.transientNotice = ""
    }
    // An operation that ended well (SR19, Q-146): said for a moment at the foot of the window. With the window closed, the backend's
    // notification says it.
    property string said: ""
    function say(text: string): void {
        root.said = text;
        sayTimer.restart();
    }
    Timer {
        id: sayTimer
        interval: Tokens.storeNoticeLifetime
        onTriggered: root.said = ""
    }
    Connections {
        target: root.backend
        function onOperationDone(app: string, kind: string, name: string): void {
            if (root.visible)
                root.say(Store.doneText(app, kind, name));
        }
    }

    // Whether there is a list of apps to show and to search, and why not: the catalog's few apps are not Arch's list, so a search
    // that finds nothing says "not found" only once that list is here. "" (it is), loading, offline, unavailable.
    readonly property string listState: root.backend.appData.origin !== "none" ? ""
        : root.backend.loading || root.backend.refreshing ? "loading"
        : root.backend.online ? "unavailable" : "offline"

    // How an operation ended, while it says something (the latest one first), and a lock pacman left (SR19, SR20).
    readonly property var resultIds: Object.keys(root.backend.results || {}).filter(id => Store.resultText(root.backend.results[id]) !== "")

    onNavChanged: root.showPage()

    // The page of `current`: a search page that only changes its query keeps its item (its results come from the worker
    // once typing pauses); anything else is made again, and gets back the scroll it was left at. A new snapshot never comes
    // here (reload: the page is updated in place).
    function showPage(): void {
        const c = root.nav.current;
        if (c.page === "search" && pageLoader.item && pageLoader.page === "search") {
            const results = pageLoader.item as SearchPage;
            if (results.query !== c.query) {
                results.aurState = "";
                results.aurResults = [];
            }
            results.query = c.query;
            root.requestSearch(c.query, false);
            return;
        }
        const scroll = c.scroll || 0;
        pageLoader.page = c.page;
        // The page reads this copy, not `current`: a page being replaced never sees the next page's entry.
        pageLoader.entry = c;
        pageLoader.sourceComponent = null;
        pageLoader.sourceComponent = c.page === "section" ? sectionPage : c.page === "category" ? categoryPage
            : c.page === "app" ? productPage : c.page === "search" ? searchPage
            : c.page === "installed" ? installedPage : c.page === "updates" ? updatesPage : c.page === "type" ? typePage : null;
        if (pageLoader.item && scroll > 0)
            (pageLoader.item as ScrollPage).restoreScroll(scroll);
        if (c.page === "search")
            root.requestSearch(c.query || "", true);
    }

    function openPage(page: string): void {
        const colon = page.indexOf(":");
        const kind = colon < 0 ? page : page.substring(0, colon);
        const arg = colon < 0 ? "" : page.substring(colon + 1);
        if (kind === "section" || kind === "updates")
            root.pick(kind === "section" ? "section:" + arg : kind);
        else if (kind === "discover" || kind === "categories")
            root.pick("section:discover");
        else if (kind === "category")
            root.openCategory(arg);
        else if (kind === "app")
            root.openApp(arg);
        else if (kind === "installed")
            root.openInstalled();
        else if (kind === "uninstall")
            root.uninstallEntry(arg);
        else if (kind === "translations")
            root.installTranslations();
        else if (kind === "type" && /^[a-z0-9][a-z0-9!#$&^_.+-]{0,126}\/[a-z0-9][a-z0-9!#$&^_.+-]{0,126}$/.test(arg.toLowerCase()))
            root.openType(arg.toLowerCase());
        else if (kind === "search") {
            sidebar.search.text = arg;
            root.search(arg);
        }
    }

    Component.onCompleted: {
        // The first height fits the screen's free area (UI audit 2026-12-09 § 10.2, R-8.5; WindowActions.initialExtent, the free area
        // of placement.lua's fit): once, at creation, so a later change of screen never resizes a window the person sized.
        if (root.height === Tokens.storeWindowHeight) // a height given at creation is kept
            root.height = WindowActions.initialExtent(Tokens.storeWindowHeight, Tokens.storeWindowMinHeight, Screen.desktopAvailableHeight, Tokens.placementReservedHeight);
        root.waitingPage = root.startPage;
        root.reload();
    }

    // ---- Settings window (Ctrl+,).
    property var settingsWindow: null

    function openSettings(): void {
        if (!root.settingsWindow)
            root.settingsWindow = settingsComponent.createObject(root, {backend: root.backend, transientParent: root});
        root.settingsWindow.show();
        root.settingsWindow.raise();
        root.settingsWindow.requestActivate();
    }

    Component {
        id: settingsComponent
        SettingsWindow {}
    }

    // ---- Appearance (grassfield.json, read by the backend) and the window's own surface.
    Binding {
        target: Appearance
        property: "windowSurface"
        value: true
    }

    Binding {
        target: Appearance
        property: "transparency"
        value: 0
    }

    Binding {
        target: Appearance
        property: "dark"
        value: root.backend.dark
    }

    Binding {
        target: Appearance
        property: "reduceMotion"
        value: root.backend.reduceMotion
    }

    Binding {
        target: Appearance
        property: "increaseContrast"
        value: root.backend.increaseContrast
    }

    Binding {
        target: Appearance
        property: "textScale"
        value: root.backend.textScale
    }

    // Density (cahier des charges R-5.4): spacing, rows, bars and icons; text keeps its size.
    Binding {
        target: Appearance
        property: "density"
        value: root.backend.density || "comfort"
    }
    // The side of the capsule (windows.controlsSide; cahier des charges R-4.1.5).
    Binding {
        target: Appearance
        property: "controlsSide"
        value: root.backend.controlsSide || "left"
    }

    Binding {
        target: Appearance
        property: "accentSetting"
        value: root.backend.accentColor
    }

    Binding {
        target: Appearance
        property: "highlightSetting"
        value: root.backend.accentHighlight
    }

    Binding {
        target: Appearance
        property: "shortcutStyle"
        value: root.backend.shortcutStyle
    }

    // ---- Keyboard (spec "Keyboard"). The global menu's items carry the same shortcuts; each acts once. The window keeps its
    // own Shortcuts beside the menu's (as Files), so every key works whatever the menu path: with the global menu bar, without
    // its registrar, and when the shell shows the menu bar but not the app's menus.
    Loader {
        active: root.globalMenu
        sourceComponent: GlobalMenu {
            win: root
        }
        // One log line per change, as Files (the menu bar exists only while the registrar does).
        onItemChanged: console.info("grassfield: global menu " + (item ? "created" : "destroyed"))
    }

    // The settings window is the key window (the backend's focusWindow; never `active`: Qt reports a window and its transient
    // children active together). Qt still matches this window's Shortcuts and its global menu's keys then, so they wait: Ctrl+W
    // typed in the settings would close the Store (Files' BrowserWindow.childIsKey). The settings window's own keys wait while
    // this one is the key window.
    readonly property bool childIsKey: root.settingsWindow !== null && root.backend.focusWindow === root.settingsWindow

    component Key: Shortcut {
        property var run: null
        enabled: !root.childIsKey
        onActivated: run()
        onActivatedAmbiguously: run()
    }

    Key {
        sequence: "Ctrl+F"
        run: root.focusSearch
    }
    Key {
        sequence: "Ctrl+R"
        run: () => root.backend.refresh()
    }
    Key {
        sequences: ["Ctrl+[", "Alt+Left"]
        run: root.goBack
    }
    Key {
        sequences: ["Ctrl+]", "Alt+Right"]
        run: root.goForward
    }
    Key {
        sequence: "Ctrl+,"
        run: root.openSettings
    }
    Key {
        sequence: "Ctrl+W"
        run: () => root.close()
    }
    // A running operation goes on (ADR-0037 f): the Store quits once it ended.
    Key {
        sequence: "Ctrl+Q"
        run: () => root.backend.quitWhenIdle()
    }

    // Ctrl+1, Ctrl+2, Ctrl+3: Discover, Updates, Installed.
    Repeater {
        model: 3

        delegate: Item {
            id: digit
            required property int index

            Shortcut {
                sequence: "Ctrl+" + (digit.index + 1)
                enabled: !root.childIsKey && digit.index < root.keyItems.length
                onActivated: root.pick(root.keyItems[digit.index].key)
                onActivatedAmbiguously: root.pick(root.keyItems[digit.index].key)
            }
        }
    }

    // ---- Layout.
    Sidebar {
        id: sidebar
        height: parent.height
        win: root
        items: root.sidebarItems
        selectedKey: root.current.tab || ""
        onPicked: key => root.pick(key)
        onQueryEdited: text => root.search(text)
        onQueryAccepted: {
            if (pageLoader.page === "search" && pageLoader.item) {
                root.searchAur();
                (pageLoader.item as SearchPage).focusFirst();
            }
        }
    }

    Item {
        id: detail
        x: sidebar.width
        width: parent.width - sidebar.width
        height: parent.height

        Loader {
            id: pageLoader
            property string page: ""
            property var entry: ({})
            // An app's page the Store has nothing for (yet).
            readonly property bool unknownApp: pageLoader.page === "app" && pageLoader.item !== null && !((pageLoader.item as ProductPage)?.known ?? true)
            anchors.fill: parent
            focus: true

            // The notices lie over the bottom of the page: its last rows scroll clear of them (audit 2, A6-06).
            Binding {
                target: pageLoader.item
                property: "bottomInset"
                value: Math.max(0, detail.height - Math.min(operationNotice.visible ? operationNotice.y : detail.height, offlineNotice.visible ? offlineNotice.y : detail.height)) + Tokens.spacingSm
                when: pageLoader.item !== null && (operationNotice.visible || offlineNotice.visible)
            }
        }

        // The catalogue still loading: the shared spinner over its line once nothing has shown for store.loadingDelay, as Files'
        // loading note (UI audit 2026-11-05, LOW: the line flashed at every quick start).
        Item {
            id: loadingNote
            // Nothing read yet, or an empty page of the Store while the first lists are still being fetched.
            readonly property bool waiting: root.backend.loading && root.sections.length === 0
                || pageLoader.page === "section" && root.listState === "loading" && !root.backend.catalog.inUse
                || pageLoader.unknownApp && (root.backend.loading || root.backend.refreshing)
            property bool delayed: false

            anchors.fill: parent
            visible: loadingNote.waiting && loadingNote.delayed
            onWaitingChanged: if (!loadingNote.waiting)
                loadingNote.delayed = false

            Timer {
                interval: Tokens.storeLoadingDelay
                running: loadingNote.waiting && !loadingNote.delayed
                onTriggered: loadingNote.delayed = true
            }

            // The shared StateMessage, busy (UI audit of 2026-12-12, K8): the Spinner over its one line.
            StateMessage {
                anchors.fill: parent
                busy: loadingNote.visible
                text: qsTr("Loading apps…")
            }
        }

        // An app's page the Store has nothing for, once its lists are read.
        StateMessage {
            objectName: "unknownApp"
            anchors.fill: parent
            visible: pageLoader.unknownApp && !loadingNote.waiting
            text: qsTr("The Store doesn’t have this app.")
        }

        // How an operation ended (the latest result that says something), pacman's lock left behind, an app that could not
        // be opened (SR19, SR20): one line above the offline notice, with what can be done.
        NoticeBar {
            id: operationNotice
            objectName: "operationNotice"
            // The app whose page is shown has the line under its button (ProductPage.qml): not twice.
            readonly property var others: root.resultIds.filter(id => !(pageLoader.page === "app" && pageLoader.entry.id === id))
            readonly property string resultId: others.length > 0 ? others[others.length - 1] : ""
            readonly property var result: resultId !== "" ? root.backend.results[resultId] : null
            width: Math.min(implicitWidth, parent.width - 2 * Tokens.storeContentMargin)
            x: Math.round((parent.width - width) / 2)
            y: offlineNotice.y - height - (offlineNotice.visible ? Tokens.spacingSm : 0)
            text: {
                if (root.transientNotice !== "")
                    return root.transientNotice;
                if (result)
                    return qsTr("“%1”: %2").arg(result.name || resultId).arg(Store.resultText(result));
                return root.backend.staleLock ? qsTr("A package manager stopped mid-way and left its lock: nothing installs until it goes.") : "";
            }
            actions: {
                if (root.transientNotice !== "")
                    return [];
                if (result && Store.needsUpdate(result))
                    return [{id: "update", text: Store.updateActionText(result)}, {id: "close", text: qsTr("Close")}];
                if (result)
                    return (Store.needsRoom(result) ? [{id: "storage", text: qsTr("See Storage")}] : [])
                        .concat(Store.canTryAgain(result) ? [{id: "again", text: qsTr("Try Again")}] : [])
                        .concat([{id: "details", text: qsTr("Details…")}, {id: "close", text: qsTr("Close")}]);
                return root.backend.staleLock ? [{id: "lock", text: qsTr("Details…")}] : [];
            }
            onActed: id => {
                const r = result;
                const app = resultId;
                if (id === "again") {
                    root.backend.dismiss(app);
                    const a = Object.assign({id: app, name: r.name}, root.backend.app(app));
                    if (app === "store:translations")
                        root.installTranslations();
                    else if (r.kind === "remove")
                        root.requestUninstall(a);
                    else if (r.kind === "update" && app === "store:flatpak-updates")
                        root.updateAllFlatpaks();
                    else if (r.kind === "update")
                        root.requestUpdate(a);
                    else
                        root.requestGet(a);
                } else if (id === "storage") {
                    root.backend.openStorage();
                } else if (id === "details") {
                    root.showDetails(app);
                } else if (id === "update") {
                    root.updateFor(app, r);
                } else if (id === "close") {
                    root.backend.dismiss(app);
                } else if (id === "lock") {
                    textSheet.show(qsTr("A package manager stopped mid-way"),
                                   qsTr("pacman’s lock file is still there, but no pacman is running. If nothing is installing or updating (Updates in Settings included), remove the lock in a terminal, then try again:"),
                                   "sudo rm /var/lib/pacman/db.lck");
                }
            }
        }

        // Offline, or no Grassfield catalog (SR29): one line at the bottom of the page, until it is closed or no longer true. A
        // catalog older than 30 days is said in the Store's settings: nothing on the page depends on it.
        NoticeBar {
            id: offlineNotice
            objectName: "offlineNotice"
            width: Math.min(implicitWidth, parent.width - 2 * Tokens.storeContentMargin)
            x: Math.round((parent.width - width) / 2)
            y: parent.height - height - Tokens.storeNoticeBottom
            property string closed: "" // the notice the person closed: another one shows again
            readonly property string wanted: {
                const c = root.backend.catalog;
                if (!root.backend.online)
                    return c.inUse ? qsTr("This computer is offline. The catalogue is from %1.").arg(c.date) : qsTr("This computer is offline.");
                // No catalog, Discover from Arch's app data alone (ADR-0037 "Offline"); an empty page says it itself.
                if (!c.inUse && root.categories.length > 0)
                    return qsTr("The Grassfield catalogue isn’t available: Arch’s apps are shown.");
                return "";
            }
            text: wanted === closed ? "" : wanted
            actions: [{id: "close", text: qsTr("Close")}]
            onWantedChanged: if (wanted === "")
                closed = ""
            onActed: closed = wanted
        }

        // What was just done, over the foot of the page, above the notices (docs/design-system.md section 12.23).
        SaidCapsule {
            objectName: "said"
            z: 1
            text: root.said
            maximumWidth: parent.width - 2 * Tokens.storeContentMargin
            x: Math.round((parent.width - width) / 2)
            y: Math.min(parent.height - Tokens.storeSaidBottom, operationNotice.visible ? operationNotice.y - Tokens.spacingSm : Infinity,
                        offlineNotice.visible ? offlineNotice.y - Tokens.spacingSm : Infinity) - height
        }

        // A page loading (the catalogue, a refresh, a search that runs): the horizon line along the toolbar's bottom edge (owner
        // decision Q-53, docs/design-system.md section 12.22), indeterminate; a still full line under Reduce Motion. Never alone: the
        // page says "Loading apps…" while it has nothing to show, and the search page says it is searching.
        HorizonProgress {
            id: pageLoading
            objectName: "storePageLoading"
            readonly property bool searchRuns: pageLoader.page === "search" && ((pageLoader.item as SearchPage)?.searching ?? false)
            z: 1
            y: toolbar.height - height
            width: parent.width
            visible: root.backend.loading || root.backend.refreshing || pageLoading.searchRuns
            indeterminate: true
            accessibleName: qsTr("Loading")
        }

        UnifiedToolbar {
            id: toolbar
            width: parent.width
            window: root
            edges: "right"
            showTitle: false
            canMinimize: root.backend.canMinimize
            doubleClickAction: root.backend.titlebarDoubleClick

            // Back and forward: the toolbar's one group with its divider (docs/design-system.md section 12.9), shown once there is
            // somewhere to go.
            leading: ToolbarGroup {
                visible: root.canBack || root.canForward
                dividers: true
                Accessible.role: Accessible.Grouping
                Accessible.name: qsTr("Navigation")

                ToolButton {
                    capsule: true
                    navigation: "back"
                    enabled: root.canBack
                    accessibleName: qsTr("Back")
                    onClicked: root.goBack()
                }

                ToolButton {
                    capsule: true
                    navigation: "forward"
                    enabled: root.canForward
                    accessibleName: qsTr("Forward")
                    onClicked: root.goForward()
                }
            }

            // The queue and the settings: one toolbar group (docs/design-system.md section 12.9).
            trailing: ToolbarGroup {
                visible: root.backend.operations.length > 0 || !root.globalMenu

                // The queue (SR18): what runs and what waits; a waiting operation can leave it, a running Flatpak install stop.
                ToolButton {
                    id: queueButton
                    visible: root.backend.operations.length > 0
                    capsule: true
                    iconName: "arrow-down-circle"
                    accessibleName: qsTr("Installations: %1").arg(root.backend.operations.length)
                    onClicked: {
                        const items = [];
                        for (const op of root.backend.operations) {
                            items.push({id: "", text: (op.name || op.app) + " — " + Store.operationText(op), enabled: false});
                            if (op.state === "waiting")
                                items.push({id: op.id, text: op.kind === "remove" ? qsTr("Don’t Uninstall “%1”").arg(op.name) : qsTr("Don’t Install “%1”").arg(op.name)});
                            else if (op.stoppable)
                                items.push({id: "stop:" + op.id, text: op.kind === "update" ? qsTr("Stop Updating “%1”").arg(op.name)
                                                                                         : qsTr("Stop Installing “%1”").arg(op.name)});
                        }
                        queueMenu.items = items;
                        queueMenu.focusBack = queueButton;
                        const p = queueButton.mapToItem(root.contentItem, 0, queueButton.height + Tokens.spacingXs);
                        queueMenu.openAt(Math.min(p.x, root.width - queueMenu.width - Tokens.spacingSm), p.y);
                    }
                }

                // Without a global menu bar (no registrar), the way to the settings that File > Settings… gives.
                ToolButton {
                    id: settingsButton
                    visible: !root.globalMenu
                    capsule: true
                    iconName: "gear"
                    accessibleName: qsTr("Store Settings")
                    onClicked: root.openSettings()
                }
            }
        }
    }

    // ---- The pages.
    Component {
        id: sectionPage
        SectionPage {
            section: root.sections.find(s => s.id === pageLoader.entry.id) || root.sections[0] || ({id: "discover", builtIn: true, blocks: []})
            loading: root.backend.loading || root.listState === "loading"
            catalog: root.backend.catalog
            appData: root.backend.appData
            online: root.backend.online
            onOpened: id => root.openApp(id)
            categories: root.categories
            recent: root.recent
            onCategoryRequested: id => root.openCategory(id)
            onRetry: root.backend.refresh()
            onSoftwareUpdateRequested: root.backend.openSoftwareUpdate()
        }
    }

    Component {
        id: categoryPage
        CategoryPage {
            category: root.categories.find(c => c.id === pageLoader.entry.id) || ({})
            apps: root.dataRevision >= 0 ? root.backend.categoryApps(pageLoader.entry.id) : []
            kind: pageLoader.entry.kind || ""
            onOpened: id => root.openApp(id)
            onKindPicked: kind => root.nav = StoreNav.replace(root.nav, Object.assign({}, root.current, {kind: kind}))
        }
    }

    Component {
        id: productPage
        ProductPage {
            backend: root.backend
            app: root.dataRevision >= 0 ? root.backend.app(pageLoader.entry.id) : ({})
            onAppStale: root.dataRevision++
            onLinkRequested: url => root.backend.openLink(url)
            onBuildScriptRequested: app => root.showBuildScript(app)
            onUninstallRequested: app => root.requestUninstall(app)
            onDetailsRequested: id => root.showDetails(id)
            onSoftwareUpdateRequested: id => root.updateFor(id, root.backend.results[id])
            onTryAgainRequested: (app, kind) => {
                root.backend.dismiss(app.id);
                if (kind === "remove")
                    root.requestUninstall(app);
                else
                    root.requestGet(app);
            }
        }
    }

    Component {
        id: searchPage
        SearchPage {
            query: pageLoader.entry.query || ""
            searching: true
            aurOn: root.backend.sources.aur === true
            listState: root.listState
            problem: Store.unavailableReason(root.backend.catalog, root.backend.appData, root.backend.online)
            onOpened: id => root.openApp(id)
            onRetry: root.backend.refresh()
        }
    }

    Component {
        id: installedPage
        InstalledPage {
            groups: root.dataRevision >= 0 ? root.backend.installed() : []
            onOpened: id => root.openApp(id)
        }
    }

    Component {
        id: updatesPage
        UpdatesPage {
            updates: root.backend.updates
            onOpened: id => root.openApp(id)
            onCheckRequested: root.backend.checkUpdates()
            onSoftwareUpdateRequested: root.backend.openSoftwareUpdate()
            onFlatpakUpdateAllRequested: root.updateAllFlatpaks()
            Component.onCompleted: root.backend.updatesShown(true)
            Component.onDestruction: root.backend.updatesShown(false)
        }
    }

    Component {
        id: typePage
        TypePage {
            search: root.dataRevision >= 0 ? root.backend.typeSearch(pageLoader.entry ? pageLoader.entry.id : "") : ({})
            onOpened: id => root.openApp(id)
        }
    }

    // ---- Sheets and menus over the window.
    OperationSheet {
        id: opSheet
        backend: root.backend
    }

    TextSheet {
        id: textSheet
    }

    MenuPopup {
        id: appMenu
        property var app: null
        accessibleName: qsTr("App")
        onChosen: id => {
            if (id === "open")
                root.launchApp(appMenu.app);
            else if (id === "page")
                root.openApp(appMenu.app.id);
            else if (id === "uninstall")
                root.requestUninstall(appMenu.app);
        }
    }

    MenuPopup {
        id: queueMenu
        accessibleName: qsTr("Installations")
        onChosen: id => {
            if (id.startsWith("stop:"))
                root.backend.stopOperation(id.slice(5)); // a Flatpak install that runs (SD26)
            else if (id !== "")
                root.backend.removeWaiting(id);
        }
    }
}
