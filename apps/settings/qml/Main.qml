pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "MouseTrackpad.js" as MouseTrackpad
import "NavHistory.js" as NavHistory
import "Power.js" as Power
import "Users.js" as Users

// Grassfield Settings: sidebar with search and sections on the left, detail pane on the right (cahier des charges § 6.3,
// ADR-0024). App windows are opaque (master-prompt 5.5): the sidebar is the Mist of the sidebar class over the window's paper.
Window {
    id: root


    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(root, Screen.devicePixelRatio)
    // Set by the launcher (src/main.cpp).
    required property var backend
    // The registrar is there (kept up to date by src/main.cpp): the window exports its menus to the global menu bar.
    required property bool globalMenu
    // Section to open first (--section=<id> on the command line); "" opens Appearance.
    property string startSection: ""
    // Drawn as key (ADR-0039 step 17): active, or held while a shell menu or the Control Center is open (Appearance.looksKey).
    readonly property bool keyLook: Appearance.looksKey(root, root.active)
    readonly property alias searchField: search
    // ADR-0015: this window draws its own chrome (lights and toolbar below); the apps' tagger (apps/windowchrome.h)
    // names its role for the compositor, whose plugin then draws no titlebar on it.
    property string gfChromeRole: "settings"
    // False when the shell says the compositor plugin is absent: the minimize light is greyed (ADR-0015 Q4b).
    property bool canMinimize: true
    // The title of the shown section (the toolbar's title, once the pane's heading has scrolled away; headingInView).
    readonly property string sectionTitle: {
        if (root.notificationApp !== "")
            return root.notificationApp;
        for (const e of root.sections) {
            if (e.id === root.selectedId)
                return e.title;
        }
        return qsTr("Appearance");
    }

    // The sidebar's sections in their groups (`group`: a gap before each new one; docs/specs/settings.md). Sub-panes name their
    // hub (`parent`): they are not in the sidebar, the hub's rows open them, and the search finds them and names their hub.
    // One symbol, one meaning (UI audit of 2026-12-09, 5.10): no two sections share a symbol (Calm alone takes the moon the menu
    // bar and the Feed show for it; Q-42 made Calm and the former Quiet one mode and one pane).
    readonly property var sections: [
        {id: "wifi", group: 1, title: qsTr("Wi-Fi"), icon: "wifi-3", keywords: qsTr("wireless network internet networkmanager")},
        {id: "bluetooth", group: 1, title: qsTr("Bluetooth"), icon: "bluetooth", keywords: qsTr("devices headphones pair connect")},
        // Grassfield Connect (cahier des charges section 6.14, ADR-0093): the phones, tablets and other computers of the same person.
        {id: "connect", group: 1, title: qsTr("Connect"), icon: "phone", keywords: qsTr("connect phone tablet android iphone computer pair share files send notifications calls messages media kde connect")},
        {id: "network", group: 1, title: qsTr("Network"), icon: "network-wired", keywords: qsTr("ethernet wired ip address router dns firewall")},
        {id: "vpn", group: 1, title: qsTr("VPN"), icon: "vpn", keywords: qsTr("vpn wireguard openvpn tunnel")},
        {id: "battery", group: 1, title: qsTr("Battery"), icon: "battery", keywords: qsTr("battery power low power mode energy health charging charge limit hibernation hibernate swap")},
        // A computer without a battery shows Energy in its place: Energy Mode and Prevent automatic sleeping.
        {id: "energy", group: 1, title: qsTr("Energy"), icon: "bolt", keywords: qsTr("energy power mode low power high power performance sleep prevent automatic sleeping display off hibernation hibernate swap")},
        {id: "general", group: 2, title: qsTr("General"), icon: "gear", keywords: qsTr("about updates software update storage date time language region login items startup")},
        {id: "accessibility", group: 2, title: qsTr("Accessibility"), icon: "person", keywords: qsTr("vision hearing physical motor zoom display motion alert flash keyboard")},
        {id: "appearance", group: 2, title: qsTr("Appearance"), icon: "appearance", keywords: qsTr("dark light theme transparency material motion icons tint terminal")},
        {id: "desktop", group: 2, title: qsTr("Desktop & Dock"), icon: "desktop", keywords: qsTr("dock form horizon line mist shelf size position autohide hide indicators recent apps end task folders stacks desktop icons items screen corners")},
        // Split from Desktop & Dock (UI audit of 2026-12-09, 5.10): how windows minimize, their controls, tiling, Plateaus.
        {id: "windows", group: 2, title: qsTr("Windows"), icon: "overview", keywords: qsTr("window minimize animation fold shrink controls capsule left right titlebar title bar double-click tile tiling layouts suggestions margins plateaus window groups compositor extension rebuild")},
        {id: "displays", group: 2, title: qsTr("Displays"), icon: "display", keywords: qsTr("monitor screen resolution refresh scale arrangement brightness external display ddc")},
        {id: "menubar", group: 2, title: qsTr("Menu Bar"), icon: "control-center", keywords: qsTr("menu bar clock date time seconds 24-hour hide status items battery percentage wifi sound calm focus now playing background transparent")},
        {id: "search", group: 2, title: qsTr("Search"), icon: "search", keywords: qsTr("search results history calculator conversions documents commands clipboard copy paste")},
        {id: "wallpaper", group: 2, title: qsTr("Wallpaper"), icon: "wallpaper", keywords: qsTr("background picture photo image folder slideshow shuffle colour color desktop picture")},
        {id: "notifications", group: 3, title: qsTr("Notifications"), icon: "bell", keywords: qsTr("the feed calm do not disturb previews banners")},
        {id: "sound", group: 3, title: qsTr("Sound"), icon: "volume-3", keywords: qsTr("volume output input speakers microphone mute audio alert sound effects beep feedback")},
        // Calm, the one mode (Q-42): the former names stay lower-case keywords, so a habit still finds it.
        {id: "calm", group: 3, title: qsTr("Calm"), icon: "moon", keywords: qsTr("calm quiet focus do not disturb silence banners schedule allowed apps")},
        {id: "lock", group: 4, title: qsTr("Lock Screen"), icon: "lock", keywords: qsTr("idle inactivity password")},
        {id: "privacy", group: 4, title: qsTr("Privacy & Security"), icon: "hand", keywords: qsTr("privacy permissions location camera background screen sharing remote desktop apps flatpak portal security encryption disk password disk encryption luks")},
        // ADR-0045 OC-6: the fingerprint reader and security keys.
        {id: "fingerprint", group: 4, title: qsTr("Fingerprint & Key"), icon: "fingerprint", keywords: qsTr("fingerprint reader enrol finger security key fido2 sudo administrator unlock password")},
        // Q-59, ADR-0077: the accounts of this computer.
        {id: "users", group: 4, title: qsTr("Users"), icon: "people", keywords: qsTr("users accounts people person add new remove delete administrator admin standard password picture photo full name login")},
        {id: "keyboard", group: 5, title: qsTr("Keyboard"), icon: "keyboard", keywords: qsTr("shortcuts keys bindings dictation voice typing speech model voxtype")},
        {id: "mouse", group: 5, title: qsTr("Mouse"), icon: "mouse", keywords: qsTr("pointer tracking speed scrolling natural wheel bluetooth")},
        {id: "trackpad", group: 5, title: qsTr("Trackpad"), icon: "trackpad", keywords: qsTr("touchpad pointer tracking speed scrolling natural tap click secondary right click gestures swipe pinch")},
        {id: "printers", group: 5, title: qsTr("Printers"), icon: "printer", keywords: qsTr("printer printing print queue cups paper size default printer add remove airprint ipp everywhere")},
        {id: "about", parent: "general", title: qsTr("About"), icon: "info", keywords: qsTr("version system hardware processor memory computer name graphics serial")},
        {id: "software-update", parent: "general", title: qsTr("Updates"), icon: "arrow-down-circle", keywords: qsTr("software update upgrade new version release notes beta omarchy packages automatic")},
        {id: "storage", parent: "general", title: qsTr("Storage"), icon: "drive", keywords: qsTr("disk space volume free used documents downloads pictures music videos trash")},
        {id: "datetime", parent: "general", title: qsTr("Date & Time"), icon: "clock", keywords: qsTr("clock time zone city automatic network time ntp 24-hour")},
        {id: "login", parent: "general", title: qsTr("Login Items"), icon: "list", keywords: qsTr("login items startup autostart open at login background services")},
        {id: "language", parent: "general", title: qsTr("Language & Region"), icon: "globe", keywords: qsTr("language region formats locale date number first day of week calendar text in images text recognition qr code")},
        {id: "default-apps", parent: "general", title: qsTr("Default Apps"), icon: "apps", keywords: qsTr("default apps web browser email mail reader terminal open documents with spreadsheets presentations pdf pictures music videos archives text code")},
        {id: "sharing", parent: "general", title: qsTr("Sharing"), icon: "transfer", keywords: qsTr("sharing remote login ssh server")},
        {id: "accessibility-zoom", parent: "accessibility", title: qsTr("Zoom"), icon: "zoom-in", keywords: qsTr("accessibility magnify magnifier zoom level larger screen")},
        {id: "accessibility-display", parent: "accessibility", title: qsTr("Display"), icon: "eye", keywords: qsTr("accessibility contrast transparency text size larger pointer cursor size mouse large color colour outline fill")},
        {id: "accessibility-motion", parent: "accessibility", title: qsTr("Motion"), icon: "motion", keywords: qsTr("accessibility reduce motion animations")},
        {id: "accessibility-alerts", parent: "accessibility", title: qsTr("Alerts"), icon: "flag", keywords: qsTr("accessibility hearing deaf alert sound flash screen edge visual alert")},
        {id: "accessibility-keyboard", parent: "accessibility", title: qsTr("Keyboard"), icon: "key", keywords: qsTr("accessibility sticky keys slow keys")},
        {id: "privacy-location", parent: "privacy", title: qsTr("Location Services"), icon: "location", keywords: qsTr("privacy location where apps allow")},
        {id: "privacy-background", parent: "privacy", title: qsTr("Background Apps"), icon: "background", keywords: qsTr("privacy background apps running allow")},
        {id: "privacy-camera", parent: "privacy", title: qsTr("Camera"), icon: "camera", keywords: qsTr("privacy camera webcam video apps allow")},
        {id: "privacy-remote-desktop", parent: "privacy", title: qsTr("Remote Desktop"), icon: "remote-desktop", keywords: qsTr("privacy remote desktop control saved choices")},
        {id: "privacy-screen-sharing", parent: "privacy", title: qsTr("Screen Sharing"), icon: "screen-share", keywords: qsTr("privacy screen sharing recording window saved choices")}
    ]
    // An app's sub-pane of Notifications: "notifications/<app name>" (the name as the shell saw it).
    readonly property string notificationAppPrefix: "notifications/"
    readonly property string notificationApp: root.selectedId.indexOf(root.notificationAppPrefix) === 0 ? root.selectedId.substring(root.notificationAppPrefix.length) : ""
    property string selectedId: root.startSection !== "" ? root.pointerPane(root.paneOf(root.startSection)) : "appearance"
    property string query: ""
    // The state a pane shows under its title in the toolbar (Battery), "" for none.
    readonly property string pageSubtitle: (root.pageItem as BatteryPage)?.subtitle ?? ""
    // The pane shows its title as its heading (SettingsPage, cahier des charges R-5.3.2): the toolbar shows the title only once
    // that heading has scrolled under it, so the title is never shown twice.
    readonly property SettingsPage settingsPage: root.pageItem as SettingsPage
    readonly property bool headingInView: root.settingsPage !== null && root.settingsPage.showHeading
        && root.settingsPage.contentY < root.settingsPage.headingBottom
    // Battery is there only on a computer with a laptop battery; Energy on the others (UPower
    // reports no battery, or does not answer).
    property bool hasBattery: false
    // The pane shown follows the battery (Power.paneFor): the sidebar's selection moves to Battery or Energy without a new
    // history entry.
    onHasBatteryChanged: {
        const shown = root.pointerPane(root.selectedId);
        if (shown === root.selectedId)
            return;
        root.navState = Object.assign({}, root.navState, {current: shown});
        root.selectedId = shown;
    }
    // Mouse while a mouse is connected and Trackpad where there is one: MouseTrackpad.pointers of the kernel's input
    // devices, read again with the system state while the window is active.
    property bool hasMouse: false
    property bool hasTouchpad: false
    readonly property var available: root.sections.filter(s => (s.id !== "battery" || root.hasBattery) && (s.id !== "energy" || !root.hasBattery)
        && (s.id !== "mouse" || root.hasMouse) && (s.id !== "trackpad" || root.hasTouchpad))
    readonly property var filtered: {
        const q = root.query.trim().toLowerCase();
        if (q === "")
            return root.available.filter(s => s.parent === undefined);
        return root.available.filter(s => s.title.toLowerCase().indexOf(q) >= 0 || s.keywords.toLowerCase().indexOf(q) >= 0);
    }

    // The hub a sub-pane belongs to ("" for a sidebar section): the sidebar keeps the hub selected while one of its sub-panes is open.
    function parentOf(id: string): string {
        if (id.indexOf(root.notificationAppPrefix) === 0)
            return "notifications";
        for (const e of root.sections) {
            if (e.id === id)
                return e.parent !== undefined ? e.parent : "";
        }
        return "";
    }

    // A section's title ("" for an unknown id): a search result names the hub of a sub-pane with it.
    function titleOf(id: string): string {
        for (const e of root.sections) {
            if (e.id === id)
                return e.title;
        }
        return "";
    }
    // The reasons are sentence fragments; a trailing full stop (a JavaScript engine message) is dropped so that the
    // sentences around them never show two.
    readonly property string bannerText: cfg.blocked
        ? qsTr("grassfield.json cannot be used: %1. Settings are read-only until the file is fixed; the file has not been changed.").arg(root.fragment(cfg.error))
        : cfg.writeError !== "" ? qsTr("The change could not be saved: %1.").arg(root.fragment(cfg.writeError)) : ""

    function fragment(reason: string): string {
        return reason.trim().replace(/[.\s]+$/, "");
    }

    title: qsTr("Grassfield Settings")
    width: Tokens.settingsWindowWidth
    height: Tokens.settingsWindowHeight
    minimumWidth: Tokens.settingsWindowMinWidth
    minimumHeight: Tokens.settingsWindowMinHeight
    visible: true
    color: Appearance.colors.windowBackground

    function readCapabilities(): void {
        const file = root.backend.readText(root.backend.capabilitiesFile);
        root.canMinimize = WindowActions.minimizeAvailable(file.exists && file.ok ? file.text : "");
    }

    // The window goes away, closed (Ctrl+W, its close light: src/main.cpp only hides it, and the app lives on while About This
    // Computer shows) or hidden any other way: what a sheet holds that must not outlive it ends now (security review of
    // ADR-0045, M-1). A fingerprint enrolment stops (fprintd releases the reader: nobody else's finger can be enrolled as the
    // owner's), the disk password's fields are emptied, the Wi-Fi code (it encodes the password) is dropped.
    function endPrivateSheets(): void {
        if (fingerprintEnroll.shown)
            fingerprintEnroll.cancel();
        root.backend.stopEnroll();
        if (diskPassword.shown)
            diskPassword.cancel();
        diskPassword.clearFields();
        if (shareNetwork.shown)
            shareNetwork.close();
        // Users (ADR-0077): the new passwords typed in Add Account… or Change Password….
        if (addAccount.shown)
            addAccount.cancel();
        addAccount.clearPasswords();
        if (accountPassword.shown)
            accountPassword.cancel();
        accountPassword.clearFields();
    }

    onClosing: root.endPrivateSheets()
    onVisibleChanged: {
        if (!root.visible)
            root.endPrivateSheets();
    }

    Component.onCompleted: {
        // The first height fits the screen's free area (UI audit 2026-12-09 § 10.2, R-8.5; WindowActions.initialExtent, the free area
        // of placement.lua's fit): once, at creation, so a later change of screen never resizes a window the person sized.
        if (root.height === Tokens.settingsWindowHeight) // a height given at creation is kept
            root.height = WindowActions.initialExtent(Tokens.settingsWindowHeight, Tokens.settingsWindowMinHeight, Screen.desktopAvailableHeight, Tokens.placementReservedHeight);
        root.readPointers();
        root.navState = NavHistory.start(root.selectedId);
        root.backend.watch(root.backend.capabilitiesFile);
        root.readCapabilities();
        root.backend.busQuery("power.state", "main.power");
        pageA.sourceComponent = root.wantedPage;
        root.pagesStarted = true;
    }

    Connections {
        target: root.backend
        function onFileChanged(path: string): void {
            if (path === root.backend.capabilitiesFile)
                root.readCapabilities();
        }
        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "main.power") {
                const power = ok ? Power.parseState(output) : null;
                root.hasBattery = power !== null && power.present;
            }
        }
    }

    // The page the selection asks for, the loader in front (pageA or pageB), and whether the first page was built (later ones
    // are built across frames). pageItem: the page shown, which the sheets act on.
    readonly property Component wantedPage: {
                if (root.notificationApp !== "")
                    return notificationAppPage;
                switch (root.selectedId) {
                case "wifi":
                    return wifiPage;
                case "bluetooth":
                    return bluetoothPage;
                case "connect":
                    return connectPage;
                case "network":
                    return networkPage;
                case "vpn":
                    return vpnPage;
                case "battery":
                case "energy":
                    return root.hasBattery ? batteryPage : energyPage;
                case "sound":
                    return soundPage;
                case "displays":
                    return displaysPage;
                case "wallpaper":
                    return wallpaperPage;
                case "accessibility":
                    return accessibilityPage;
                case "accessibility-zoom":
                    return accessibilityZoomPage;
                case "accessibility-display":
                    return accessibilityDisplayPage;
                case "accessibility-motion":
                    return accessibilityMotionPage;
                case "accessibility-alerts":
                    return accessibilityAlertsPage;
                case "accessibility-keyboard":
                    return accessibilityKeyboardPage;
                case "desktop":
                    return desktopPage;
                case "windows":
                    return windowsPage;
                case "menubar":
                    return menuBarPage;
                case "search":
                    return searchPage;
                case "notifications":
                    return notificationsPage;
                case "calm":
                    return calmPage;
                case "lock":
                    return lockPage;
                case "privacy":
                    return privacyPage;
                case "fingerprint":
                    return fingerprintPage;
                case "users":
                    return usersPage;
                case "privacy-location":
                case "privacy-background":
                case "privacy-camera":
                case "privacy-remote-desktop":
                case "privacy-screen-sharing":
                    return privacyCategoryPage;
                case "mouse":
                    return mousePage;
                case "trackpad":
                    return trackpadPage;
                case "printers":
                    return printersPage;
                case "keyboard":
                    return keyboardPage;
                case "general":
                    return generalPage;
                case "about":
                    return aboutPage;
                case "software-update":
                    return softwareUpdatePage;
                case "storage":
                    return storagePage;
                case "datetime":
                    return dateTimePage;
                case "language":
                    return languagePage;
                case "login":
                    return loginItemsPage;
                case "sharing":
                    return sharingPage;
                case "default-apps":
                    return defaultAppsPage;
                }
        return appearancePage;
    }
    property bool frontIsA: true
    property bool pagesStarted: false
    readonly property Item pageItem: (root.frontIsA ? pageA.item : pageB.item) as Item
    // A new page is being built behind the one shown.
    readonly property bool pageLoading: (root.frontIsA ? pageB : pageA).status === Loader.Loading

    function loadPage(): void {
        const front = root.frontIsA ? pageA : pageB;
        const back = root.frontIsA ? pageB : pageA;
        // Back to the page shown while another was being built: that one is dropped.
        back.sourceComponent = front.sourceComponent === root.wantedPage ? null : root.wantedPage;
    }

    function pageLoaded(loader: Loader): void {
        const front = root.frontIsA ? pageA : pageB;
        if (loader === front || loader.sourceComponent !== root.wantedPage)
            return;
        root.frontIsA = loader === pageA;
        front.sourceComponent = null;
    }

    onWantedPageChanged: {
        if (root.pagesStarted)
            root.loadPage();
    }

    ConfigStore {
        id: cfg
        backend: root.backend
    }

    SystemService {
        id: sys
        backend: root.backend
    }

    // Software Update (ADR-0033): what the shell found, for the pane and the badges of the General rows (U19).
    SoftwareUpdateState {
        id: updateState
        backend: root.backend
        system: sys
    }

    // Appearance from grassfield.json, live (shared with the About This Computer window).
    SettingsAppearance {
        backend: root.backend
        config: cfg
    }

    // Back and forward through the panes (the toolbar's capsule): NavHistory.js.
    property var navState: ({back: [], forward: [], current: ""})

    // A section id may carry a display: "wallpaper@DP-2" opens Wallpaper on that output (the desktop's Change Wallpaper…).
    function paneOf(id: string): string {
        const i = id.indexOf("@");
        const pane = i < 0 ? id : id.substring(0, i);
        // The former ids of Calm (Focus, and Quiet's sub-pane before Q-42 made them one mode) still open it.
        return pane === "focus" || pane === "dnd" ? "calm" : pane;
    }

    function displayOf(id: string): string {
        const i = id.indexOf("@");
        return i < 0 ? "" : id.substring(i + 1);
    }

    // The output Wallpaper is asked to show; set again, to the same name too, at each request.
    property string wallpaperDisplay: root.displayOf(root.startSection)

    // A sheet is over the window. Its answer goes to the page under it, so the pane does not change meanwhile (the global
    // menu's View items and a request from another process still reach select: the Wi-Fi password typed, or a display trial
    // to keep, would be dropped with the page).
    function sheetShown(): bool {
        for (let i = 0; i < root.sheets.length; i++) {
            if ((root.sheets[i] as Sheet)?.shown === true)
                return true;
        }
        return false;
    }

    function select(id: string): void {
        if (root.sheetShown())
            return;
        const shown = root.pointerPane(root.paneOf(id));
        root.wallpaperDisplay = "";
        root.wallpaperDisplay = root.paneOf(id) === "wallpaper" ? root.displayOf(id) : "";
        root.navState = NavHistory.visit(root.navState, shown);
        root.selectedId = shown;
    }

    // Asked for Mouse without a mouse, or for Trackpad without a touchpad, the other is shown when it is there; asked for
    // Battery without a battery, Energy, and the other way round (Power.paneFor).
    function pointerPane(id: string): string {
        return Power.paneFor(MouseTrackpad.paneFor(id, {mouse: root.hasMouse, touchpad: root.hasTouchpad}), root.hasBattery);
    }

    function readPointers(): void {
        const found = MouseTrackpad.pointers(root.backend.readText("/proc/bus/input/devices").text);
        root.hasMouse = found.mouse;
        root.hasTouchpad = found.touchpad;
        if (root.pointerPane(root.selectedId) !== root.selectedId)
            root.select(root.selectedId);
    }

    Timer {
        interval: Tokens.settingsSystemRefreshMs
        running: root.active
        repeat: true
        onTriggered: root.readPointers()
    }

    function navBack(): void {
        if (root.sheetShown())
            return;
        root.navState = NavHistory.back(root.navState);
        root.selectedId = root.pointerPane(root.navState.current);
    }

    function navForward(): void {
        if (root.sheetShown())
            return;
        root.navState = NavHistory.forward(root.navState);
        root.selectedId = root.pointerPane(root.navState.current);
    }

    // Return in the search field: the first result opens and the list takes the keyboard.
    function pickFirstResult(event: var): void {
        list.keyboardRing = true;
        if (root.filtered.length > 0)
            root.select(root.filtered[0].id);
        list.forceActiveFocus();
        event.accepted = true;
    }

    function focusSearch(): void {
        search.forceActiveFocus();
        search.selectAll();
    }

    // Global menu (T1). Its shortcuts duplicate the two below; see GlobalMenu.qml for the single dispatch.
    Loader {
        active: root.globalMenu
        sourceComponent: GlobalMenu {
            win: root
        }
    }

    Shortcut {
        sequence: "Ctrl+F"
        onActivated: root.focusSearch()
        onActivatedAmbiguously: root.focusSearch()
    }

    Shortcut {
        sequence: "Ctrl+W"
        onActivated: root.close()
        onActivatedAmbiguously: root.close()
    }

    function stepSection(direction: int): void {
        let index = -1;
        const hub = root.parentOf(root.selectedId);
        for (let i = 0; i < root.filtered.length; i++) {
            if (root.filtered[i].id === root.selectedId || (index < 0 && root.filtered[i].id === hub))
                index = i;
        }
        const next = Math.max(0, Math.min(root.filtered.length - 1, index + direction));
        if (root.filtered.length > 0)
            root.select(root.filtered[next].id);
    }

    Item {
        id: sidebar
        z: 1 // above the detail pane
        // Whole device pixels (223 is 278.75 at 1.25: the sidebar's edge and the detail pane on half a pixel; PixelGrid, P9).
        width: PixelGrid.snap(Tokens.settingsSidebarWidth, root.pixelRatio)
        height: parent.height

        // The sidebar, edge to edge in Mist (cahier des charges § 6.3, docs/design-system.md section 12.9), the detail pane
        // straight beside it. Everything below keeps window coordinates (the capsule and the search field where they were).
        SidebarPanel {
            id: panel
            anchors.fill: parent
        }

        // The window lights, in the corner of the sidebar panel (ADR-0015); the toolbar over the detail pane holds the title.
        UnifiedToolbar {
            id: sidebarToolbar
            width: parent.width
            edges: "left"
            window: root
            showTitle: false
            canMinimize: root.canMinimize
            doubleClickAction: cfg.value("windows.titlebarDoubleClick")
        }

        // The search field, as wide as the selection: the shared SearchField (with a clear button; ADR-0039 step 14). Tab,
        // Shift+Tab, Down and Return hand the focus to the list by the keyboard.
        SearchField {
            id: search
            x: Tokens.windowSidebarPanelInset + Tokens.settingsSidebarInset
            y: sidebarToolbar.height + Tokens.spacingSm
            width: panel.width - Tokens.windowSidebarPanelInset - 2 * Tokens.settingsSidebarInset
            activeFocusOnTab: true
            accessibleName: qsTr("Search settings")
            onTextChanged: root.query = text

            Keys.onTabPressed: event => {
                list.keyboardRing = true;
                event.accepted = false;
            }
            Keys.onBacktabPressed: event => {
                list.keyboardRing = true;
                event.accepted = false;
            }
            Keys.onDownPressed: event => {
                list.keyboardRing = true;
                list.forceActiveFocus();
                event.accepted = true;
            }
            Keys.onReturnPressed: event => root.pickFirstResult(event)
            Keys.onEnterPressed: event => root.pickFirstResult(event)
        }

        ListView {
            id: list
            anchors {
                top: search.bottom
                topMargin: Tokens.spacingMd
                left: parent.left
                right: parent.right
                bottom: panel.bottom
                // Where the rows stood in the floating panel of before: the window's inset, then the sidebar's own.
                leftMargin: Tokens.windowSidebarPanelInset + Tokens.settingsSidebarInset
                rightMargin: Tokens.settingsSidebarInset
                bottomMargin: Tokens.windowSidebarPanelInset
            }
            model: root.filtered
            spacing: 0
            // Room for the focus ring outside the first and last rows (the list clips).
            topMargin: Tokens.controlFocusOutline
            bottomMargin: Tokens.controlFocusOutline
            clip: true
            // The wheel and two-finger scrolling move the list, stopping at the ends; the mouse never drags it, so a
            // click on a row always selects it. The shared overlay scroll bar sits on the right edge (faint when idle).
            acceptedButtons: Qt.NoButton
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: false
            activeFocusOnTab: true
            Accessible.role: Accessible.List
            Accessible.name: qsTr("Sections")
            ScrollBar.vertical: ScrollBar {}

            // The selected row stays in view whoever selected it: keys, a click, search, a deep link, back and forward.
            // Its focus ring (outside the row) stays inside the clipped list too, which positionViewAtIndex does not allow for.
            // Not before the list has room for that row: while the window is still being laid out its height is none or below
            // zero, and the row "contained" in it would leave the rows above it scrolled away once the list has its height.
            function showSelected(): void {
                if (list.height < Tokens.settingsSidebarItemHeight + 2 * Tokens.controlFocusOutline)
                    return;
                const hub = root.parentOf(root.selectedId);
                for (let i = 0; i < root.filtered.length; i++) {
                    if (root.filtered[i].id === root.selectedId || root.filtered[i].id === hub) {
                        const ring = Tokens.controlFocusOutline;
                        const inView = row => row !== null && row.y + row.height - Tokens.settingsSidebarItemHeight - ring >= list.contentY
                            && row.y + row.height + ring <= list.contentY + list.height;
                        // Already in view: nothing moves (a scroll under way, by the wheel or the keys, goes on).
                        if (inView(list.itemAtIndex(i)))
                            return;
                        list.positionViewAtIndex(i, ListView.Contain);
                        const item = list.itemAtIndex(i);
                        if (item) {
                            const top = item.y + item.height - Tokens.settingsSidebarItemHeight - ring;
                            const bottom = item.y + item.height + ring;
                            if (top < list.contentY)
                                list.contentY = top;
                            else if (bottom > list.contentY + list.height)
                                list.contentY = bottom - list.height;
                        }
                        return;
                    }
                }
            }

            // Search results start at the top; clearing the search brings the selected section back into view.
            function showResults(): void {
                if (root.query.trim() === "") {
                    list.showSelected();
                } else {
                    list.positionViewAtBeginning();
                    list.contentY = list.originY - list.topMargin;
                }
            }

            Connections {
                target: root
                function onSelectedIdChanged(): void {
                    list.showSelected();
                }
                function onFilteredChanged(): void {
                    Qt.callLater(list.showResults);
                }
            }

            Component.onCompleted: Qt.callLater(list.placeOnce)
            // The first height the list can use brings the selected row into view, once. After that, or as soon as the person
            // scrolls, a later height (a window resize) moves nothing: a deferred call must never undo a scroll under way.
            property bool placed: false
            onMovementStarted: list.placed = true
            onHeightChanged: {
                if (!list.placed)
                    Qt.callLater(list.placeOnce);
            }
            function placeOnce(): void {
                if (list.placed || list.height < Tokens.settingsSidebarItemHeight + 2 * Tokens.controlFocusOutline)
                    return;
                list.placed = true;
                list.showSelected();
            }

            // The focus ring is for the keyboard (docs/design-system.md section 11): it appears with the first key that moves the focus or the selection
            // (Tab, Down, Return in the search field; the arrows here) and goes with the focus, so a click on a row or the focus
            // coming back when the window is activated again shows none.
            property bool keyboardRing: false
            onActiveFocusChanged: if (!activeFocus)
                keyboardRing = false

            // Type to select (TypeAhead): the first letters of a pane's name select it, as the arrows do.
            property var typeState: null

            Keys.onPressed: event => {
                keyboardRing = true;
                const chord = (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) !== 0;
                const current = root.filtered.findIndex(e => e.id === root.selectedId || e.id === root.parentOf(root.selectedId));
                const typed = TypeAhead.key(typeState, event.text, chord, root.filtered.map(e => e.title), current, Date.now(), Tokens.controlTypeAheadResetMs);
                typeState = typed;
                if (typed.taken) {
                    if (typed.index >= 0)
                        root.select(root.filtered[typed.index].id);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Up) {
                    root.stepSection(-1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down) {
                    root.stepSection(1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Home && root.filtered.length > 0) {
                    root.select(root.filtered[0].id);
                    event.accepted = true;
                } else if (event.key === Qt.Key_End && root.filtered.length > 0) {
                    root.select(root.filtered[root.filtered.length - 1].id);
                    event.accepted = true;
                }
            }

            delegate: Item {
                id: entry

                required property var modelData
                required property int index
                readonly property bool selected: entry.modelData.id === root.selectedId || entry.modelData.id === root.parentOf(root.selectedId)
                // The first row of a new sidebar group: a gap above it. Search results are one list, without gaps.
                readonly property bool searching: root.query.trim() !== ""
                readonly property real gap: !entry.searching && entry.index > 0 && root.filtered[entry.index - 1].group !== entry.modelData.group
                    ? Tokens.settingsSidebarGroupGap : 0
                // Among search results, a sub-pane names its hub (UI audit of 2026-12-09, 5.10: two "Keyboard" rows were one).
                readonly property string hubTitle: entry.searching && entry.modelData.parent !== undefined ? root.titleOf(entry.modelData.parent) : ""
                readonly property string spokenTitle: entry.hubTitle !== "" ? qsTr("%1, in %2").arg(entry.modelData.title).arg(entry.hubTitle) : entry.modelData.title

                width: ListView.view.width
                height: Tokens.settingsSidebarItemHeight + entry.gap
                Accessible.role: Accessible.ListItem
                Accessible.name: countBadge.count > 0 ? entry.spokenTitle + ", " + countBadge.spoken : entry.spokenTitle
                Accessible.selectable: true
                Accessible.selected: entry.selected
                Accessible.onPressAction: root.select(entry.modelData.id)

                // The row itself, below the group gap.
                Item {
                    y: entry.gap
                    width: parent.width
                    height: Tokens.settingsSidebarItemHeight

                    // The selection (R-4.1.8; docs/design-system.md sections 2.2 and 12.9): the one sidebar row (SidebarRow), the
                    // accent while the window is key, the inactive selection role while it is not; the hover ink under the
                    // pointer; the keyboard's ring outside the selected row (docs/design-system.md section 11).
                    SidebarRow {
                        id: plate
                        objectName: "sidebarSelection"
                        anchors.fill: parent
                        selected: entry.selected
                        hovered: hover.containsMouse
                        keyLook: root.keyLook
                        keyboardFocus: entry.selected && list.activeFocus && list.keyboardRing
                    }

                    // The section's symbol, monochrome on the Mist, on no tile (docs/design-system.md section 10; UI audit of
                    // 2026-12-09, 5.10): the window's secondary ink, the selection's text colour on the accent. Its box sits on whole
                    // device pixels in WINDOW coordinates (the row itself does not: the panel, the list and the row heights are
                    // fractional at 1.25), so the symbol's strokes stay crisp. `origin` is the row's place in the window; it is read
                    // again when the row moves (scrolling, a group gap).
                    Item {
                        id: glyph
                        objectName: "sidebarGlyph"
                        readonly property real pixelRatio: PixelGrid.ratio(glyph.Window.window, Screen.devicePixelRatio)
                        readonly property point origin: {
                            void entry.y;
                            void entry.gap;
                            void list.contentY;
                            void list.y;
                            void list.x;
                            void search.height;
                            return glyph.parent.mapToItem(null, 0, 0);
                        }
                        readonly property color ink: plate.symbolColor
                        x: PixelGrid.snap(glyph.origin.x + Tokens.spacingSm, glyph.pixelRatio) - glyph.origin.x
                        y: PixelGrid.snap(glyph.origin.y + (glyph.parent.height - height) / 2, glyph.pixelRatio) - glyph.origin.y
                        width: Tokens.settingsSidebarIconSize
                        height: Tokens.settingsSidebarIconSize

                        Icon {
                            anchors.centerIn: parent
                            name: entry.modelData.icon
                            size: Tokens.settingsSidebarGlyphSize
                            color: glyph.ink
                        }
                    }

                    // The name, and among search results the hub of a sub-pane after it in the secondary ink (two "Keyboard" rows
                    // read "Keyboard" and "Keyboard  Accessibility"); the hub's name gives way first when the row is short.
                    ElidedText {
                        id: titleText
                        objectName: "sidebarTitle"
                        readonly property real room: (countBadge.visible ? countBadge.x : parent.width) - Tokens.spacingSm - x
                        textFormat: Text.PlainText
                        x: glyph.x + glyph.width + Tokens.spacingSm
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, titleText.room)
                        text: entry.modelData.title
                        color: plate.textColor
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyBodySize
                        font.weight: Tokens.typographyMenuWeight
                    }

                    ElidedText {
                        objectName: "sidebarHub"
                        visible: entry.hubTitle !== "" && width > 0
                        textFormat: Text.PlainText
                        x: titleText.x + titleText.width + Tokens.spacingXs
                        anchors.baseline: titleText.baseline
                        width: Math.max(0, titleText.room - titleText.width - Tokens.spacingXs)
                        text: entry.hubTitle
                        color: glyph.ink
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCalloutSize
                    }

                    // Available updates (U19): a red count on General, and on Software Update among search results.
                    CountBadge {
                        id: countBadge
                        anchors.right: parent.right
                        // Clear of the overlay scroll bar (its width plus the gap it keeps).
                        anchors.rightMargin: Tokens.controlScrollbarWidth + Tokens.spacingXs
                        anchors.verticalCenter: parent.verticalCenter
                        count: entry.modelData.id === "general" || entry.modelData.id === "software-update" ? updateState.count : 0
                    }

                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            list.keyboardRing = false;
                            list.forceActiveFocus();
                            root.select(entry.modelData.id);
                        }
                    }
                }
            }
        }
    }

    Item {
        id: detail
        x: sidebar.width
        width: parent.width - sidebar.width
        height: parent.height

        UnifiedToolbar {
            id: detailToolbar
            objectName: "detailToolbar"
            width: parent.width
            window: root
            edges: "right"
            title: root.sectionTitle
            canMinimize: root.canMinimize
            doubleClickAction: cfg.value("windows.titlebarDoubleClick")

            // Back and forward: the toolbar's one group with its divider (docs/design-system.md section 12.9).
            leading: ToolbarGroup {
                dividers: true
                Accessible.role: Accessible.Grouping
                Accessible.name: qsTr("Navigation")

                ToolButton {
                    capsule: true
                    navigation: "back"
                    enabled: NavHistory.canBack(root.navState)
                    accessibleName: qsTr("Back")
                    onClicked: root.navBack()
                }

                ToolButton {
                    capsule: true
                    navigation: "forward"
                    enabled: NavHistory.canForward(root.navState)
                    accessibleName: qsTr("Forward")
                    onClicked: root.navForward()
                }
            }

            // A pane with a state to show under its title (Battery: "Fully Charged" with the battery glyph): the title
            // moves up and the state goes under it.
            showTitle: root.pageSubtitle === "" && !root.headingInView

            Item {
                visible: root.pageSubtitle !== "" && !root.headingInView
                x: detailToolbar.titleStart
                width: detailToolbar.titleEnd - x
                height: detailToolbar.height
                Accessible.role: Accessible.Heading
                Accessible.name: root.sectionTitle + ", " + root.pageSubtitle

                ElidedText {
                    textFormat: Text.PlainText
                    y: Tokens.settingsToolbarSubtitleTitleBaseline - baselineOffset
                    width: parent.width
                    text: root.sectionTitle
                    color: Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.windowTitleSize
                    font.weight: Tokens.typographyTitleWeight
                }

                Icon {
                    id: subtitleGlyph
                    anchors.verticalCenter: subtitleText.verticalCenter
                    name: "battery"
                    size: Tokens.settingsWifiGlyphSize
                    color: Appearance.windowSecondary
                }

                ElidedText {
                    id: subtitleText
                    textFormat: Text.PlainText
                    x: subtitleGlyph.width + Tokens.settingsToolbarSubtitleGlyphGap
                    y: Tokens.settingsToolbarSubtitleBaseline - baselineOffset
                    width: parent.width - x
                    text: root.pageSubtitle
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                }
            }
        }

        Rectangle {
            id: banner
            visible: root.bannerText !== ""
            x: Tokens.spacingLg
            y: detailToolbar.height + Tokens.spacingLg
            width: parent.width - 2 * Tokens.spacingLg
            height: visible ? bannerLabel.implicitHeight + 2 * Tokens.spacingMd : 0
            radius: Tokens.radiusGroup
            // Destructive colour: the file is refused (or a change failed), nothing is written.
            color: Appearance.colors.destructive
            Accessible.role: Accessible.AlertMessage
            Accessible.name: root.bannerText

            Text {
                id: bannerLabel
                textFormat: Text.PlainText
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    margins: Tokens.spacingMd
                }
                text: root.bannerText
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                color: Appearance.colors.destructiveText
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
            }
        }

        // The toolbar's edge: a hairline once the page's content has scrolled under the toolbar (ADR-0039 D3, Files' behaviour;
        // until ADR-0024's scroll-edge glass), above the page.
        Rectangle {
            id: toolbarRule
            objectName: "toolbarRule"
            readonly property Flickable flick: root.pageItem as Flickable
            anchors.top: detailToolbar.bottom
            width: parent.width
            height: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)
            z: 1
            visible: !banner.visible && toolbarRule.flick !== null && toolbarRule.flick.contentY > toolbarRule.flick.originY
            color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
        }

        // The pane is built across frames (Loader.asynchronous: the 2026 audit's notes, a page's construction and its reads no
        // longer stall the window), in the loader at the back while the page shown stays, then swapped in: never a blank pane.
        // The first page is built at once, for the window's first frame.
        Loader {
            id: pageA
            anchors.fill: pageArea
            enabled: pageArea.enabled
            opacity: pageArea.opacity
            visible: root.frontIsA
            asynchronous: root.pagesStarted
            onLoaded: root.pageLoaded(pageA)
        }

        Loader {
            id: pageB
            anchors.fill: pageArea
            enabled: pageArea.enabled
            opacity: pageArea.opacity
            visible: !root.frontIsA
            asynchronous: root.pagesStarted
            onLoaded: root.pageLoaded(pageB)
        }

        Item {
            id: pageArea
            anchors {
                top: banner.visible ? banner.bottom : detailToolbar.bottom
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            // A malformed file makes every control inert (nothing is written).
            enabled: !cfg.blocked
            opacity: cfg.blocked ? Tokens.materialDisabledOpacity : 1
        }
    }

    Component {
        id: wifiPage
        WifiPage {
            backend: root.backend
            system: sys
            onPasswordRequested: net => wifiPassword.openFor(net)
            onForgetRequested: net => forgetNetwork.openFor(net)
            onDetailsRequested: (net, device) => networkDetails.openFor(net, device)
        }
    }

    Component {
        id: networkPage
        NetworkPage {
            backend: root.backend
            system: sys
            onOpenRequested: id => root.select(id)
            onDetailsRequested: (name, device) => networkDetails.openForService(name, device)
        }
    }

    Component {
        id: vpnPage
        VpnPage {
            backend: root.backend
            system: sys
        }
    }

    Component {
        id: batteryPage
        BatteryPage {
            backend: root.backend
            system: sys
            onInfoRequested: (topic, power) => batteryInfo.openFor(topic, power)
            onSetupRequested: id => terminalSetup.openFor(id)
            onOptionsRequested: powerOptionsSheet.open()
        }
    }

    // A computer without a battery (the Energy pane): Energy Mode and Prevent automatic sleeping when the display is off.
    Component {
        id: energyPage
        EnergyPage {
            backend: root.backend
            system: sys
            store: cfg
            onSetupRequested: id => terminalSetup.openFor(id)
        }
    }

    // Battery > Options…: Prevent automatic sleeping when the display is off (on battery and on the power adapter).
    PowerOptionsSheet {
        id: powerOptionsSheet
        store: cfg
    }

    // Battery > (i): Battery Health, Charging (the charge limit goes back to the page).
    BatteryInfoSheet {
        id: batteryInfo
        onLimitRequested: on => {
            (root.pageItem as BatteryPage)?.setLimit(on);
            batteryInfo.close();
        }
    }

    // Wi-Fi: a secured network's password, Details…, Forget This Network…: sheets over the whole window; the page acts on the
    // answers. Network shows an Ethernet service's addresses in the same details sheet.
    WifiPasswordSheet {
        id: wifiPassword
        onJoin: (net, psk) => (root.pageItem as WifiPage)?.join(net, psk)
    }

    NetworkDetailsSheet {
        id: networkDetails
        onForgetRequested: net => forgetNetwork.openFor(net)
        onShareRequested: net => shareNetwork.openFor(net)
        // Share Network… where Omarchy's omarchy-network-qr is installed, looked for when the sheet opens (ADR-0045 OC-10); never
        // in a dev session, whose Wi-Fi pane shows the owner's real network (its code would draw the owner's password into the
        // evidence screenshots; the Backend refuses the query there too: security review of ADR-0045, M-2).
        onShownChanged: {
            if (networkDetails.shown)
                networkDetails.canShare = !sys.dev && root.backend.hasCommand("omarchy-network-qr");
        }
    }

    // Wi-Fi > Details > Share Network…: the current network's QR code (ADR-0045 OC-10).
    ShareNetworkSheet {
        id: shareNetwork
        backend: root.backend
    }

    ForgetNetworkSheet {
        id: forgetNetwork
        onForget: net => (root.pageItem as WifiPage)?.forget(net)
    }

    Component {
        id: bluetoothPage
        BluetoothPage {
            backend: root.backend
            system: sys
            onInfoRequested: device => bluetoothDevice.openFor(device)
            onForgetRequested: device => forgetDevice.openFor(device)
        }
    }

    // Bluetooth: a device's sheet and Forget This Device…; the page acts on the answers.
    BluetoothDeviceSheet {
        id: bluetoothDevice
        onConnectRequested: device => (root.pageItem as BluetoothPage)?.connectDevice(device)
        onForgetRequested: device => forgetDevice.openFor(device)
    }

    ForgetDeviceSheet {
        id: forgetDevice
        onForget: device => (root.pageItem as BluetoothPage)?.forget(device)
    }

    Component {
        id: connectPage
        ConnectPage {
            backend: root.backend
            system: sys
            onDeviceRequested: id => connectDevice.openFor(id)
            // A device that asks while another sheet is up waits in the list, with its Answer… button.
            onPairRequested: id => {
                if (!root.sheets.some(s => (s as Sheet).shown))
                    connectPair.openFor(id);
            }
            onAddressRequested: connectAddress.openEmpty()
            onBluetoothRequested: root.select("bluetooth")
            onPhoneRequested: connectPhone.open()
            // The sheet with the code closes in the same reading, and gives the keyboard back first.
            onClipboardRequested: (id, name) => Qt.callLater(() => connectClipboard.openFor(id, name))
        }
    }

    // Connect: a device's sheet, the code to compare, the clipboard's question, Unpair…, Add iPhone… and Add Address…; the page acts on the answers.
    ConnectDeviceSheet {
        id: connectDevice
        page: root.pageItem as ConnectPage
        onUnpairRequested: (id, name) => unpairDevice.openFor(id, name)
    }

    ConnectPairSheet {
        id: connectPair
        page: root.pageItem as ConnectPage
    }

    UnpairDeviceSheet {
        id: unpairDevice
        onUnpair: id => (root.pageItem as ConnectPage)?.unpair(id)
    }

    ConnectClipboardSheet {
        id: connectClipboard
        onShare: id => (root.pageItem as ConnectPage)?.allow(id, "clipboard", true)
    }

    ConnectPhoneSheet {
        id: connectPhone
        page: root.pageItem as ConnectPage
    }

    ConnectAddressSheet {
        id: connectAddress
        onAdd: address => (root.pageItem as ConnectPage)?.setAddress(address, true)
    }

    Component {
        id: soundPage
        SoundPage {
            backend: root.backend
            system: sys
            store: cfg
        }
    }

    Component {
        id: displaysPage
        DisplaysPage {
            backend: root.backend
            system: sys
            store: cfg
            onKeepRequested: until => displayKeep.openFor(until)
            onTrialEnded: displayKeep.close()
            onArrangeRequested: monitors => {
                displayArrange.mainName = mainName;
                displayArrange.openFor(monitors);
            }
        }
    }

    // Displays (ADR-0031): keep or revert a change while the shell counts down; Arrange… for several displays.
    DisplayKeepSheet {
        id: displayKeep
        canKeep: (root.pageItem as DisplaysPage)?.trialApplied ?? false
        onKeep: (root.pageItem as DisplaysPage)?.keep()
        onRevert: (root.pageItem as DisplaysPage)?.revert()
    }

    ArrangeSheet {
        id: displayArrange
        onArranged: positions => (root.pageItem as DisplaysPage)?.arrange(positions)
        // The menu bar dragged to another display (ADR-0044): that display becomes the main one, at once.
        onMainChosen: name => (root.pageItem as DisplaysPage)?.makeMain(name)
    }

    Component {
        id: appearancePage
        AppearancePage {
            store: cfg
            backend: root.backend
            system: sys
        }
    }

    Component {
        id: wallpaperPage
        WallpaperPage {
            store: cfg
            requestedDisplay: root.wallpaperDisplay
            backend: root.backend
            onScreenSaverRequested: screenSaverSheet.open()
        }
    }

    Component {
        id: accessibilityPage
        AccessibilityPage {
            onOpen: id => root.select(id)
        }
    }

    Component {
        id: accessibilityZoomPage
        AccessibilityZoomPage {
            store: cfg
        }
    }

    Component {
        id: accessibilityDisplayPage
        AccessibilityDisplayPage {
            store: cfg
        }
    }

    Component {
        id: accessibilityMotionPage
        AccessibilityMotionPage {
            store: cfg
        }
    }

    Component {
        id: accessibilityAlertsPage
        AccessibilityAlertsPage {
            store: cfg
        }
    }

    Component {
        id: accessibilityKeyboardPage
        AccessibilityKeyboardPage {}
    }

    Component {
        id: desktopPage
        DesktopPage {
            store: cfg
            backend: root.backend
            onScreenCornersRequested: screenCornersSheet.open()
        }
    }

    Component {
        id: windowsPage
        WindowsPage {
            store: cfg
        }
    }

    Component {
        id: defaultAppsPage
        DefaultAppsPage {
            backend: root.backend
            onAppPickerRequested: (apps, texts, chosen) => appPicker.openWith(apps, texts, chosen)
        }
    }

    Component {
        id: menuBarPage
        MenuBarPage {
            store: cfg
            hasBattery: root.hasBattery
            backend: root.backend
            onClockOptionsRequested: clockSheet.open()
            onBatteryOptionsRequested: batteryOptionsSheet.open()
        }
    }

    Component {
        id: notificationsPage
        NotificationsPage {
            store: cfg
            backend: root.backend
            onAppRequested: name => root.select(root.notificationAppPrefix + name)
        }
    }

    Component {
        id: searchPage
        SearchPage {
            store: cfg
            onHistoryDeleteRequested: deleteSearchHistory.open()
            onClipboardClearRequested: {
                clearClipboardHistory.alsoPinned = false;
                clearClipboardHistory.open();
            }
        }
    }

    Component {
        id: notificationAppPage
        NotificationAppPage {
            store: cfg
            app: root.notificationApp
        }
    }

    Component {
        id: calmPage
        FocusPage {
            store: cfg
            backend: root.backend
        }
    }

    Component {
        id: lockPage
        LockPage {
            store: cfg
            hasBattery: root.hasBattery
            onMessageRequested: lockMessageSheet.open()
        }
    }

    Component {
        id: privacyPage
        PrivacyPage {
            backend: root.backend
            system: sys
            onOpen: id => root.select(id)
            onDiskPasswordRequested: diskPassword.openSheet()
            onSetupRequested: id => terminalSetup.openFor(id)
        }
    }

    // Privacy & Security > Disk Encryption > Change Password… through UDisks2 (ADR-0045 OC-8).
    DiskPasswordSheet {
        id: diskPassword
        system: sys
        backend: root.backend
    }

    // Fingerprint & Security Key (ADR-0045 OC-6): the pane, the enrolment sheet and the deletion's confirmation.
    Component {
        id: fingerprintPage
        FingerprintPage {
            backend: root.backend
            system: sys
            onSetupRequested: id => terminalSetup.openFor(id)
            onEnrollRequested: (finger, stages) => fingerprintEnroll.openFor(finger, stages)
            onDeleteRequested: finger => deleteFingerprint.openFor(finger)
        }
    }

    FingerprintEnrollSheet {
        id: fingerprintEnroll
        backend: root.backend
        system: sys
        onEnded: (root.pageItem as FingerprintPage)?.refresh()
    }

    // Delete…: asked first: a deleted fingerprint must be enrolled again.
    Sheet {
        id: deleteFingerprint
        property string finger: ""
        title: qsTr("Delete the fingerprint “%1”?").arg(fingerprintEnroll.fingerText(deleteFingerprint.finger))
        message: qsTr("This finger will no longer unlock this computer, approve administrator prompts or run sudo.")
        confirmText: qsTr("Delete")
        destructive: true

        function openFor(finger: string): void {
            deleteFingerprint.finger = finger;
            deleteFingerprint.open();
        }

        onAccepted: sys.act("delete fingerprint", {op: "fprint.delete", finger: deleteFingerprint.finger}, "fprint.act")
    }

    // Users (Q-59, ADR-0077): the pane, an account's sheet, Add Account…, and the steps an account's sheet hands over to.
    Component {
        id: usersPage
        UsersPage {
            backend: root.backend
            system: sys
            onAccountRequested: uid => accountSheet.openFor(uid)
            onAddRequested: addAccount.openSheet()
        }
    }

    // The page's state, for the sheets (null while another pane is shown).
    readonly property var usersState: (root.pageItem as UsersPage)?.accountsState ?? null

    AccountSheet {
        id: accountSheet
        system: sys
        accountsState: root.usersState
        generation: (root.pageItem as UsersPage)?.generation ?? 0
        onRenameRequested: account => renameAccount.openFor(account)
        onPasswordRequested: account => accountPassword.openFor(account)
        onRemoveRequested: account => removeAccount.openFor(account)
        onRevokeRequested: account => revokeAdmin.openFor(account)
    }

    AddAccountSheet {
        id: addAccount
        system: sys
        accountsState: root.usersState
    }

    AccountPasswordSheet {
        id: accountPassword
        system: sys
    }

    RemoveAccountSheet {
        id: removeAccount
        system: sys
    }

    // The full name: the sheet's own field, filled with the name it has.
    Sheet {
        id: renameAccount
        property var account: null
        title: renameAccount.account ? qsTr("Change the full name of “%1”").arg(renameAccount.account.name) : ""
        message: qsTr("The full name is shown on the login and lock screens and in this list.")
        withField: true
        placeholder: qsTr("Full name")
        confirmText: qsTr("Change Name")
        confirmHandler: text => {
            const problem = Users.fullNameProblem(text);
            if (problem === "empty")
                return qsTr("Type a name.");
            if (problem === "long")
                return qsTr("This name is too long.");
            if (problem === "characters")
                return qsTr("A full name cannot hold a comma or a colon.");
            if (renameAccount.account === null || text.trim() === renameAccount.account.fullName)
                return "";
            if (!sys.act("rename account", {op: "account.setName", uid: renameAccount.account.uid, fullName: text.trim()}, "accounts.act") && sys.dev)
                return qsTr("Not applied in a dev session.");
            return "";
        }

        function openFor(account: var): void {
            renameAccount.account = account;
            renameAccount.errorText = "";
            renameAccount.setField(account.fullName);
            renameAccount.open();
        }
    }

    // Removing the administrator right: asked first, as every change that cannot be taken back by the same person.
    Sheet {
        id: revokeAdmin
        property var account: null
        title: revokeAdmin.account ? qsTr("Make “%1” a standard account?").arg(Users.shownName(revokeAdmin.account)) : ""
        message: revokeAdmin.account && revokeAdmin.account.self
            ? qsTr("You will no longer be able to install apps, change system settings or manage these accounts. Only another administrator can give the right back.")
            : revokeAdmin.account ? qsTr("%1 will no longer be able to install apps, change system settings or manage these accounts. An administrator can give the right back.").arg(Users.shownName(revokeAdmin.account)) : ""
        confirmText: qsTr("Make Standard")
        destructive: true

        function openFor(account: var): void {
            revokeAdmin.account = account;
            revokeAdmin.open();
        }

        onAccepted: {
            if (revokeAdmin.account !== null)
                sys.act("remove administrator", {op: "account.setAdmin", uid: revokeAdmin.account.uid, admin: false}, "accounts.act");
        }
    }

    // The setups only Omarchy's terminal can do, behind the sheet that says why (ADR-0045 OC-0.4, OC-0.7): Keyboard's
    // Dictation, Battery's Hibernation, Privacy & Security's disk password without UDisks2, Fingerprint & Security Key, Sharing's
    // first Remote Login.
    TerminalSetupSheet {
        id: terminalSetup
        system: sys
        backend: root.backend
    }

    // A category of Privacy & Security: the section id names its key in the permission state (Privacy.js).
    Component {
        id: privacyCategoryPage
        PrivacyCategoryPage {
            backend: root.backend
            system: sys
            key: ({"privacy-location": "location", "privacy-background": "background", "privacy-camera": "camera",
                    "privacy-remote-desktop": "remoteDesktop", "privacy-screen-sharing": "screencast"})[root.selectedId] ?? "location"
        }
    }

    Component {
        id: mousePage
        MousePage {
            backend: root.backend
            onOpenRequested: id => root.select(id)
        }
    }

    Component {
        id: trackpadPage
        TrackpadPage {
            backend: root.backend
            onOpenRequested: id => root.select(id)
        }
    }

    Component {
        id: printersPage
        PrintersPage {
            backend: root.backend
            system: sys
            onDetailsRequested: printer => printerSheet.openFor(printer)
            onAddRequested: {
                (root.pageItem as PrintersPage)?.startSearching();
                addPrinter.openWith();
            }
        }
    }

    // Printers: a printer's sheet, Remove Printer…'s confirmation and Add Printer…; the page acts on the answers.
    PrinterSheet {
        id: printerSheet
        onRemoveRequested: printer => removePrinter.openFor(printer)
        onResumeRequested: name => (root.pageItem as PrintersPage)?.resume(name)
    }

    RemovePrinterSheet {
        id: removePrinter
        onRemove: name => (root.pageItem as PrintersPage)?.remove(name)
    }

    AddPrinterSheet {
        id: addPrinter
        found: (root.pageItem as PrintersPage)?.found ?? []
        answered: (root.pageItem as PrintersPage)?.foundAnswered ?? false
        onPicked: printer => (root.pageItem as PrintersPage)?.add(printer)
        onShownChanged: {
            if (!addPrinter.shown)
                (root.pageItem as PrintersPage)?.stopSearching();
        }
    }

    Component {
        id: keyboardPage
        KeyboardPage {
            backend: root.backend
            store: cfg
            onShortcutsRequested: list => keyboardShortcuts.openWith(list, root.backend.bindingsFile)
            onSourcesRequested: (sources, layouts) => inputSources.openWith(sources, layouts)
            onSetupRequested: id => terminalSetup.openFor(id)
        }
    }

    // Keyboard: the shortcuts, read-only; Input Sources and the layout to add (the page writes each change).
    KeyboardShortcutsSheet {
        id: keyboardShortcuts
    }

    InputSourcesSheet {
        id: inputSources
        onChanged: list => (root.pageItem as KeyboardPage)?.setSources(list)
        onAddRequested: (layouts, used) => layoutPicker.openWith(layouts, used)
    }

    LayoutPickerSheet {
        id: layoutPicker
        onPicked: source => inputSources.add(source)
    }

    Component {
        id: generalPage
        GeneralPage {
            updateCount: updateState.count
            onOpen: id => root.select(id)
        }
    }

    Component {
        id: softwareUpdatePage
        SoftwareUpdatePage {
            updates: updateState
            store: cfg
            system: sys
            onInfoRequested: topic => updateSheet.openFor(topic)
            onEndSessionRequested: action => (action === "restart" ? restartSheet : logOutSheet).open()
        }
    }

    // Software Update's (i) sheets, More Info… and the other updates.
    SoftwareUpdateSheet {
        id: updateSheet
        updates: updateState
        store: cfg
    }

    // Software Update > Log Out…, Restart… (U14): asked first, in the words of the Grassfield menu; then the session ends the way
    // that menu ends it (grassfield-session-end: every application may keep its window to save its work).
    Sheet {
        id: logOutSheet
        title: qsTr("Are you sure you want to quit all applications and log out now?")
        message: qsTr("Open applications will be closed.")
        confirmText: qsTr("Log Out")
        onAccepted: updateState.endSession("logout")
    }

    Sheet {
        id: restartSheet
        title: qsTr("Are you sure you want to restart your computer now?")
        message: qsTr("Open applications will be closed.")
        confirmText: qsTr("Restart")
        onAccepted: updateState.endSession("restart")
    }

    // Update Now's end (U29, owner decision SU-M1): when the run this window watched asks for a restart or a log out, it asks
    // once; Later keeps the pane's row. Nothing restarts by itself.
    Sheet {
        id: finishSheet
        property string action: "restart"
        title: finishSheet.action === "restart" ? qsTr("Restart your computer to finish updating") : qsTr("Log out to finish updating Grassfield")
        message: finishSheet.action === "restart" ? qsTr("The updates are installed. Open applications will be closed when the computer restarts.")
            : qsTr("The new version of Grassfield starts when you log in again. Open applications will be closed.")
        cancelText: finishSheet.action === "restart" ? qsTr("Restart Later") : qsTr("Log Out Later")
        confirmText: finishSheet.action === "restart" ? qsTr("Restart") : qsTr("Log Out")
        onAccepted: updateState.endSession(finishSheet.action)
    }

    Connections {
        target: updateState
        function onRunFinished(result: string, restart: string): void {
            if (result === "done" && (restart === "restart" || restart === "logout") && !updateState.restartBlocked) {
                finishSheet.action = restart;
                finishSheet.open();
            }
        }
    }

    Component {
        id: aboutPage
        AboutPage {
            backend: root.backend
            system: sys
        }
    }

    Component {
        id: dateTimePage
        DateTimePage {
            backend: root.backend
            system: sys
            store: cfg
            onSetRequested: wall => timeSheet.openAt(wall)
        }
    }

    Component {
        id: storagePage
        StoragePage {
            backend: root.backend
            onAllVolumesRequested: volumesSheet.open()
        }
    }

    // Storage > All Volumes…: a sheet over the whole window.
    VolumesSheet {
        id: volumesSheet
        backend: root.backend
    }

    Component {
        id: loginItemsPage
        LoginItemsPage {
            backend: root.backend
            system: sys
            onAddRequested: apps => appPicker.openWith(apps)
        }
    }

    // General > Sharing: Remote Login (ADR-0045 OC-7).
    Component {
        id: sharingPage
        SharingPage {
            backend: root.backend
            system: sys
            onSetupRequested: id => terminalSetup.openFor(id)
        }
    }

    // Login Items > +: a sheet over the whole window; the page writes the choice.
    AppPickerSheet {
        id: appPicker
        onChosen: app => (root.pageItem as LoginItemsPage)?.add(app)
    }

    Component {
        id: languagePage
        LanguagePage {
            backend: root.backend
            system: sys
            store: cfg
        }
    }

    // Date & Time > Set…: a sheet over the whole window; the page sends the answer to timedate1.
    SetDateTimeSheet {
        id: timeSheet
        onChosen: wall => (root.pageItem as DateTimePage)?.setWallClock(wall)
    }

    // Menu Bar > Clock Options…: a sheet over the whole window.
    ClockOptionsSheet {
        id: clockSheet
        store: cfg
    }

    // Search > Delete Search History…: asked first; Search forgets the results picked before now.
    Sheet {
        id: deleteSearchHistory
        title: qsTr("Delete your search history?")
        message: qsTr("Search forgets the results you picked, so it no longer puts them first.")
        confirmText: qsTr("Delete")
        destructive: true
        onAccepted: cfg.set("search.historyResetAt", Date.now())
    }

    // Search > Clear Clipboard History…: asked first (Clear Clipboard History, then Clear). The shell's clipboard
    // history deletes the items not pinned; with "Also delete pinned items" the pinned ones too, from memory and the disk
    // (ADR-0034 §6). SearchPage.clearClipboard writes both keys at once.
    Sheet {
        id: clearClipboardHistory
        title: qsTr("Clear your clipboard history?")
        message: qsTr("The items you copied are deleted from Search. Pinned items stay unless you delete them too.")
        confirmText: qsTr("Clear")
        destructive: true
        // "Also delete pinned items" (the check box of the body, built at the first opening).
        property bool alsoPinned: false
        onAccepted: (root.pageItem as SearchPage)?.clearClipboard(clearClipboardHistory.alsoPinned)

        bodyComponent: Component {
            CheckBox {
                id: alsoPinned
                text: qsTr("Also delete pinned items")
                onToggled: clearClipboardHistory.alsoPinned = alsoPinned.checked

                Binding {
                    target: alsoPinned
                    property: "checked"
                    value: clearClipboardHistory.alsoPinned
                }
            }
        }
    }

    // Wallpaper > Screen Saver… (ADR-0032); Lock Screen Settings… in its note opens the Lock Screen pane.
    ScreenSaverSheet {
        id: screenSaverSheet
        store: cfg
        hasBattery: root.hasBattery
        onLockScreenRequested: {
            screenSaverSheet.close();
            root.select("lock");
        }
    }

    // Lock Screen > Show message when locked > Set…
    LockMessageSheet {
        id: lockMessageSheet
        store: cfg
    }

    // Menu Bar > Battery Options…
    BatteryOptionsSheet {
        id: batteryOptionsSheet
        store: cfg
    }

    // Desktop & Dock > Screen Corners…
    ScreenCornersSheet {
        id: screenCornersSheet
        store: cfg
        backend: root.backend
    }

    // Every sheet of the window. Each gives the keyboard focus back, when it closes, to what had it as the sheet appeared (the
    // page's button that opened it; Sheet.open shows the sheet before it moves the focus into its panel): focusBack.
    readonly property list<Item> sheets: [batteryInfo, wifiPassword, networkDetails, forgetNetwork, bluetoothDevice, forgetDevice, connectDevice, connectPair, unpairDevice, connectClipboard, connectPhone, connectAddress,
        displayKeep, displayArrange, printerSheet, removePrinter, addPrinter, keyboardShortcuts, inputSources, layoutPicker,
        volumesSheet, appPicker, timeSheet, clockSheet, deleteSearchHistory, clearClipboardHistory, screenSaverSheet,
        lockMessageSheet, batteryOptionsSheet, powerOptionsSheet, screenCornersSheet, updateSheet, logOutSheet, restartSheet, finishSheet,
        shareNetwork, diskPassword, fingerprintEnroll, deleteFingerprint, terminalSetup, accountSheet, addAccount, accountPassword,
        removeAccount, renameAccount, revokeAdmin]

    Instantiator {
        model: root.sheets

        delegate: Connections {
            id: opener
            required property Sheet modelData
            target: opener.modelData

            function onShownChanged(): void {
                if (opener.modelData.shown)
                    opener.modelData.focusBack = root.activeFocusItem;
            }
        }
    }
}
