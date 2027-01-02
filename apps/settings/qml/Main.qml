pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "MouseTrackpad.js" as MouseTrackpad
import "NavHistory.js" as NavHistory
import "Power.js" as Power
import "Restore.js" as Restore
import "Senders.js" as Senders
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
    // The plugin says where the clicks are and when the pointer is shaken (Accessibility > Display).
    property bool canShowClicks: false
    property bool canFindPointer: false
    // The title of the shown section (the toolbar's title, once the pane's heading has scrolled away; headingInView).
    readonly property string sectionTitle: {
        if (root.notificationApp !== "")
            return Senders.shownName(root.notificationApp);
        if (root.profile !== "")
            return ProfileRules.nameOf(ProfileRules.find(cfg.value("profiles.list"), root.profile));
        for (const e of root.sections) {
            if (e.id === root.selectedId)
                return e.title;
        }
        return qsTr("Appearance");
    }

    // The sidebar's sections in their groups (`group`: a gap before each new one; docs/specs/settings.md). Sub-panes name their
    // hub (`parent`): they are not in the sidebar, the hub's rows open them, and the search finds them and names their hub. The list
    // is the one the shell's Search offers too (Grassfield.Ui SearchIndex: one vocabulary for both).
    readonly property var sections: SearchIndex.pages()
    // An app's sub-pane of Notifications: "notifications/<app name>" (the name as the shell saw it).
    readonly property string notificationAppPrefix: "notifications/"
    readonly property string notificationApp: root.selectedId.indexOf(root.notificationAppPrefix) === 0 ? root.selectedId.substring(root.notificationAppPrefix.length) : ""
    // A profile's sub-pane of Profiles: "profiles/<id>".
    readonly property string profilePrefix: "profiles/"
    readonly property string profile: root.selectedId.indexOf(root.profilePrefix) === 0 ? root.selectedId.substring(root.profilePrefix.length) : ""
    property string selectedId: root.startSection !== "" ? root.pointerPane(root.paneOf(root.startSection)) : "appearance"
    property string query: ""
    // The state a pane shows under its title in the toolbar (Battery), "" for none.
    readonly property string pageSubtitle: root.pageMade("BatteryPage.qml")?.subtitle ?? ""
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
    readonly property var available: SearchIndex.available(root.sections, {battery: root.hasBattery, mouse: root.hasMouse, trackpad: root.hasTouchpad})
    readonly property bool searching: SearchIndex.fold(root.query) !== ""
    // Best match first while searching (accents, hyphens, word order and one typo do not count: SearchIndex.match), the settings that have
    // a name of their own among the pages (SearchIndex.places).
    readonly property var filtered: root.searching ? SearchIndex.matchPages(root.available.concat(SearchIndex.placesOf(root.available)), root.query).map(h => h.page)
        : root.available.filter(s => s.parent === undefined)
    // The place the pane was opened at ("search#clipboard"), "" for the pane itself: the search result it stands for stays chosen.
    property string shownPlace: ""
    // A place still to go to: its pane, or what the pane reads, is not there yet (openPlace).
    property string pendingPlace: root.placeOf(root.startSection)

    // The hub a sub-pane belongs to ("" for a sidebar section): the sidebar keeps the hub selected while one of its sub-panes is open.
    function parentOf(id: string): string {
        if (id.indexOf(root.notificationAppPrefix) === 0)
            return "notifications";
        if (id.indexOf(root.profilePrefix) === 0)
            return "profiles";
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
    // A damaged settings file: said in plain words, with what the person can do under it (the banner's buttons); the reason itself, a
    // sentence fragment, is behind Show Details. A trailing full stop (a JavaScript engine message) is dropped from a fragment so that
    // the sentences around it never show two.
    readonly property string bannerText: cfg.blocked ? qsTr("Your settings file is damaged, so nothing can be changed here for now. Your desktop keeps the last settings it could read.")
        : cfg.writeError !== "" ? qsTr("The change could not be saved: %1.").arg(root.fragment(cfg.writeError)) : ""

    function fragment(reason: string): string {
        return reason.trim().replace(/[.\s]+$/, "");
    }

    title: qsTr("Settings")
    width: Tokens.settingsWindowWidth
    height: Tokens.settingsWindowHeight
    minimumWidth: Tokens.settingsWindowMinWidth
    minimumHeight: Tokens.settingsWindowMinHeight
    visible: true
    color: Appearance.colors.windowBackground

    function readCapabilities(): void {
        const file = root.backend.readText(root.backend.capabilitiesFile);
        const text = file.exists && file.ok ? file.text : "";
        root.canMinimize = WindowActions.minimizeAvailable(text);
        root.canShowClicks = WindowActions.featureAvailable(text, "pointer-clicks");
        root.canFindPointer = WindowActions.featureAvailable(text, "pointer-shake");
    }

    // The window goes away, closed (Ctrl+W, its close light: src/main.cpp only hides it, and the app lives on while About This
    // Computer shows) or hidden any other way: what a sheet holds that must not outlive it ends now (security review of
    // ADR-0045, M-1). A fingerprint enrolment stops (fprintd releases the reader: nobody else's finger can be enrolled as the
    // owner's), the disk password's fields are emptied, the Wi-Fi code (it encodes the password) is dropped.
    function endPrivateSheets(): void {
        if (fingerprintEnroll.shown)
            fingerprintEnroll.sheet.cancel();
        root.backend.stopEnroll();
        if (diskPassword.shown)
            diskPassword.sheet.cancel();
        diskPassword.sheet?.clearFields();
        if (shareNetwork.shown)
            shareNetwork.sheet.close();
        if (joinNetwork.shown)
            joinNetwork.sheet.cancel();
        joinNetwork.sheet?.clearSecrets();
        if (vpnAccount.shown)
            vpnAccount.sheet.cancel();
        vpnAccount.sheet?.clearSecrets();
        if (hotspotSheet.shown)
            hotspotSheet.sheet.cancel();
        hotspotSheet.sheet?.clearSecrets();
        // Users (ADR-0077): the new passwords typed in Add Account… or Change Password….
        if (addAccount.shown)
            addAccount.sheet.cancel();
        addAccount.sheet?.clearPasswords();
        if (accountPassword.shown)
            accountPassword.sheet.cancel();
        accountPassword.sheet?.clearFields();
        // Backups (ADR-0104): a server's secret key and the recovery key typed in Add a Place… and Use Existing Backups….
        if (addBackupPlace.shown)
            addBackupPlace.sheet.cancel();
        addBackupPlace.sheet?.clearSecrets();
        // Agenda (ADR-0113): the password or the secret address of a calendar account.
        if (addAgendaAccount.shown)
            addAgendaAccount.sheet.cancel();
        addAgendaAccount.sheet?.clearSecrets();
    }

    onClosing: root.endPrivateSheets()
    onVisibleChanged: {
        if (!root.visible)
            root.endPrivateSheets();
    }

    Component.onCompleted: {
        // The first height fits the screen's free area (UI audit 2026-12-09 § 10.2, R-8.5; WindowActions.initialExtent, the free area
        // of placement.lua's fit): once, at creation, so a later change of screen never resizes a window the person sized.
        // The width grows by what the sidebar takes for its names, so the pane keeps its own.
        if (root.width === Tokens.settingsWindowWidth)
            root.width = Math.round(Tokens.settingsWindowWidth + Math.max(0, sidebar.width - Tokens.settingsSidebarWidth));
        if (root.height === Tokens.settingsWindowHeight) // a height given at creation is kept
            root.height = WindowActions.initialExtent(Tokens.settingsWindowHeight, Tokens.settingsWindowMinHeight, Screen.desktopAvailableHeight, Tokens.placementReservedHeight);
        root.readPointers();
        root.navState = NavHistory.start(root.selectedId);
        root.backend.watch(root.backend.capabilitiesFile);
        root.readCapabilities();
        root.backend.busQuery("power.state", "main.power");
        pageA.take(root.wantedPage);
        root.pagesStarted = true;
        root.shownPlace = root.pendingPlace;
        Qt.callLater(root.openPlace);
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

    // The pane the selection asks for: the section's id (an app of Notifications has its own), Battery or Energy by the computer; an
    // unknown id shows Appearance.
    readonly property string wantedPage: {
        const id = root.selectedId === "battery" || root.selectedId === "energy" ? (root.hasBattery ? "battery" : "energy") : root.selectedId;
        return root.pageOf(id) !== null ? id : "appearance";
    }
    // The loader in front (pageA or pageB), and whether the first page was built (later ones are built across frames). pageItem: the
    // page shown, which the sheets act on.
    property bool frontIsA: true
    property bool pagesStarted: false
    readonly property Item pageItem: (root.frontIsA ? pageA.item : pageB.item) as Item
    // A new page is being built behind the one shown.
    readonly property bool pageLoading: (root.frontIsA ? pageB : pageA).status === Loader.Loading

    // A pane of the window, or null for an id that names none: its file; `given`, what it is made with; `follow`, its properties that
    // go on following the window's; `on`, what its signals do. The window names no page as a type, here or in a cast: a type named in
    // this file is read, with everything it uses, before the window's first frame, whether its pane is ever opened or not.
    function pageOf(id: string): var {
        const machine = {backend: root.backend, system: sys};
        const settings = {store: cfg, backend: root.backend};
        const all = {store: cfg, backend: root.backend, system: sys};
        const openPane = {open: pane => root.select(pane)};
        if (id.indexOf(root.notificationAppPrefix) === 0)
            return {file: "NotificationAppPage.qml", given: {store: cfg, app: id.substring(root.notificationAppPrefix.length)}};
        if (id.indexOf(root.profilePrefix) === 0)
            return {file: "ProfilePage.qml", given: Object.assign({profile: id.substring(root.profilePrefix.length)}, all), on: {gone: () => root.select("profiles")}};
        switch (id) {
        case "wifi":
            return {file: "WifiPage.qml", given: machine, on: {
                passwordRequested: net => wifiPassword.made().openFor(net),
                accountRequested: net => joinNetwork.made().openFor(net),
                // The form asks again, filled in, with the reason in it: the page need not repeat it.
                joinFailed: (net, reason) => {
                    if (root.sheetShown())
                        return;
                    joinNetwork.made().reopen(net, reason);
                    if (joinNetwork.shown)
                        sys.clearError("wifi.act");
                },
                forgetRequested: net => forgetNetwork.made().openFor(net),
                detailsRequested: (net, device) => networkDetails.made().openFor(net, device)
            }};
        case "bluetooth":
            return {file: "BluetoothPage.qml", given: machine, on: {
                infoRequested: device => bluetoothDevice.made().openFor(device),
                forgetRequested: device => forgetDevice.made().openFor(device)
            }};
        // Grassfield Connect (cahier des charges section 6.16, ADR-0103): the phones, tablets and other computers of the same person.
        case "connect":
            return {file: "ConnectPage.qml", given: machine, on: {
                deviceRequested: device => connectDevice.made().openFor(device),
                // A device that asks while another sheet is up waits in the list, with its Answer… button. The guide that adds a phone is
                // waiting for it: the code opens above it.
                pairRequested: device => {
                    if (!root.sheets.some(s => s !== connectApp && s.shown))
                        connectPair.made().openFor(device);
                },
                addressRequested: () => connectAddress.made().openEmpty(),
                bluetoothRequested: () => root.select("bluetooth"),
                phoneRequested: () => connectPhone.made().open(),
                appRequested: () => connectApp.made().openFor("play"),
                // The sheet with the code closes in the same reading, and gives the keyboard back first.
                clipboardRequested: (device, name, handheld) => Qt.callLater(() => connectClipboard.made().openFor(device, name, handheld))
            }};
        case "network":
            return {file: "NetworkPage.qml", given: machine, on: {
                openRequested: pane => root.select(pane),
                detailsRequested: (name, device) => networkDetails.made().openForService(name, device),
                proxyRequested: proxy => proxySheet.made().openFor(proxy),
                setupRequested: setup => terminalSetup.made().openFor(setup)
            }};
        case "vpn":
            return {file: "VpnPage.qml", given: machine, on: {
                setupRequested: setup => terminalSetup.made().openFor(setup),
                accountRequested: vpn => vpnAccount.made().openFor(vpn),
                renameRequested: vpn => vpnRename.made().openFor(vpn),
                removeRequested: vpn => vpnRemove.made().openFor(vpn)
            }};
        case "battery":
            return {file: "BatteryPage.qml", given: all, on: {
                infoRequested: (topic, power) => batteryInfo.made().openFor(topic, power),
                setupRequested: setup => terminalSetup.made().openFor(setup),
                optionsRequested: () => powerOptionsSheet.made().open()
            }};
        // A computer without a battery: Energy Mode and Prevent automatic sleeping when the display is off.
        case "energy":
            return {file: "EnergyPage.qml", given: all, on: {setupRequested: setup => terminalSetup.made().openFor(setup)}};
        case "sound":
            return {file: "SoundPage.qml", given: all};
        case "displays":
            return {file: "DisplaysPage.qml", given: all, on: {
                setupRequested: setup => terminalSetup.made().openFor(setup),
                keepRequested: until => displayKeep.made().openFor(until),
                trialEnded: () => displayKeep.sheet?.close(),
                arrangeRequested: monitors => {
                    displayArrange.made().mainName = root.pageMade("DisplaysPage.qml")?.mainName ?? "";
                    displayArrange.made().openFor(monitors);
                },
                inputChangeRequested: (output, display, code, input) => inputChange.made().openFor(output, display, code, input)
            }};
        case "appearance":
            return {file: "AppearancePage.qml", given: all};
        case "wallpaper":
            return {file: "WallpaperPage.qml", given: settings, follow: {requestedDisplay: () => root.wallpaperDisplay},
                on: {screenSaverRequested: () => screenSaverSheet.made().open()}};
        case "accessibility":
            return {file: "AccessibilityPage.qml", on: openPane};
        case "accessibility-zoom":
            return {file: "AccessibilityZoomPage.qml", given: {store: cfg}};
        case "accessibility-display":
            return {file: "AccessibilityDisplayPage.qml", given: {store: cfg},
                follow: {canShowClicks: () => root.canShowClicks, canFindPointer: () => root.canFindPointer}};
        case "accessibility-screen-reader":
            return {file: "AccessibilityScreenReaderPage.qml", given: all};
        case "accessibility-motion":
            return {file: "AccessibilityMotionPage.qml", given: {store: cfg}};
        case "accessibility-alerts":
            return {file: "AccessibilityAlertsPage.qml", given: {store: cfg}};
        case "accessibility-keyboard":
            return {file: "AccessibilityKeyboardPage.qml", given: settings, on: {
                open: pane => root.select(pane),
                setupRequested: setup => terminalSetup.made().openFor(setup)
            }};
        case "desktop":
            return {file: "DesktopPage.qml", given: settings, follow: {requestedDisplay: () => root.desktopDisplay},
                on: {screenCornersRequested: () => screenCornersSheet.made().open()}};
        case "windows":
            return {file: "WindowsPage.qml", given: all, on: {
                logOutRequested: () => logOutSheet.made().open(),
                setupRequested: setup => terminalSetup.made().openFor(setup),
                appPickerRequested: (apps, texts, chosen) => appPicker.made().openWith(apps, texts, chosen)
            }};
        case "menubar":
            return {file: "MenuBarPage.qml", given: settings, follow: {hasBattery: () => root.hasBattery}, on: {
                clockOptionsRequested: () => clockSheet.made().open(),
                batteryOptionsRequested: () => batteryOptionsSheet.made().open()
            }};
        case "search":
            return {file: "SearchPage.qml", given: settings, on: {
                historyDeleteRequested: () => deleteSearchHistory.made().open(),
                clipboardClearRequested: () => {
                    clearClipboardHistory.made().alsoPinned = false;
                    clearClipboardHistory.made().open();
                }
            }};
        case "jose":
            return {file: "JosePage.qml", given: settings, on: {forgetAllRequested: () => forgetKept.made().open()}};
        case "notifications":
            return {file: "NotificationsPage.qml", given: settings, on: {appRequested: name => root.select(root.notificationAppPrefix + name)}};
        case "calm":
            return {file: "FocusPage.qml", given: settings};
        case "profiles":
            return {file: "ProfilesPage.qml", given: {store: cfg}, on: {profileRequested: id => root.select(root.profilePrefix + id)}};
        // The calendar accounts (cahier section 6.19, ADR-0113).
        case "agenda":
            return {file: "AgendaPage.qml", given: machine, on: {
                secretRequested: account => addAgendaAccount.made().openFor(account),
                removeRequested: account => removeAgendaAccount.made().openFor(account)
            }};
        case "lock":
            return {file: "LockPage.qml", given: {store: cfg}, follow: {hasBattery: () => root.hasBattery},
                on: {messageRequested: () => lockMessageSheet.made().open()}};
        case "privacy":
            return {file: "PrivacyPage.qml", given: {backend: root.backend, system: sys, store: cfg}, follow: {agentsOn: () => cfg.value("agents.enabled") === true}, on: {
                open: pane => root.select(pane),
                diskPasswordRequested: () => diskPassword.made().openSheet(),
                setupRequested: setup => terminalSetup.made().openFor(setup),
                noticeRequested: () => privacyNotice.made().open()
            }};
        // A category of Privacy & Security: the section names its key in the permission state (Privacy.js).
        case "privacy-location":
            return {file: "PrivacyCategoryPage.qml", given: {backend: root.backend, system: sys, key: "location", title: root.titleOf(id)}};
        case "privacy-screenshots":
            return {file: "PrivacyCategoryPage.qml", given: {backend: root.backend, system: sys, key: "screenshot", title: root.titleOf(id)}};
        case "privacy-wallpaper":
            return {file: "PrivacyCategoryPage.qml", given: {backend: root.backend, system: sys, key: "wallpaper", title: root.titleOf(id)}};
        case "privacy-background":
            return {file: "PrivacyCategoryPage.qml", given: {backend: root.backend, system: sys, key: "background", title: root.titleOf(id)}};
        case "privacy-camera":
            return {file: "PrivacyCategoryPage.qml", given: {backend: root.backend, system: sys, key: "camera", title: root.titleOf(id)}};
        case "privacy-remote-desktop":
            return {file: "PrivacyCategoryPage.qml", given: {backend: root.backend, system: sys, key: "remoteDesktop", title: root.titleOf(id)}};
        case "privacy-screen-sharing":
            return {file: "PrivacyCategoryPage.qml", given: {backend: root.backend, system: sys, key: "screencast", title: root.titleOf(id)}};
        case "privacy-agents":
            return {file: "AgentsPage.qml", given: {store: cfg}};
        // Fingerprint & Security Key (ADR-0045 OC-6): the pane, the enrolment sheet and the deletion's confirmation.
        case "fingerprint":
            return {file: "FingerprintPage.qml", given: machine, on: {
                setupRequested: setup => terminalSetup.made().openFor(setup),
                enrollRequested: (finger, stages) => fingerprintEnroll.made().openFor(finger, stages),
                fingerprintSetupRequested: () => fingerprintEnroll.made().openSetup(),
                deleteRequested: finger => deleteFingerprint.made().openFor(finger, root.pageMade("FingerprintPage.qml")?.fingerText(finger) ?? finger)
            }};
        // Users (Q-59, ADR-0077): the pane, an account's sheet, Add Account…, and the steps an account's sheet hands over to.
        case "users":
            return {file: "UsersPage.qml", given: machine, on: {
                accountRequested: uid => accountSheet.made().openFor(uid),
                addRequested: () => addAccount.made().openSheet()
            }};
        case "mouse":
            return {file: "MousePage.qml", given: settings, on: {openRequested: pane => root.select(pane)}};
        case "trackpad":
            return {file: "TrackpadPage.qml", given: settings, on: {openRequested: pane => root.select(pane)}};
        case "printers":
            return {file: "PrintersPage.qml", given: machine, on: {
                detailsRequested: printer => printerSheet.made().openFor(printer),
                addRequested: () => {
                    root.pageMade("PrintersPage.qml")?.startSearching();
                    addPrinter.made().openWith();
                }
            }};
        case "keyboard":
            return {file: "KeyboardPage.qml", given: settings, follow: {requestedCommand: () => root.shortcutCommand}, on: {
                shortcutsRequested: (binds, signs, command) => keyboardShortcuts.made().openWith(binds, signs, command),
                sourcesRequested: (sources, layouts, nextKeys) => inputSources.made().openWith(sources, layouts, nextKeys),
                setupRequested: setup => terminalSetup.made().openFor(setup)
            }};
        case "general":
            return {file: "GeneralPage.qml", given: machine, follow: {updateCount: () => updateState.count}, on: openPane};
        case "about":
            return {file: "AboutPage.qml", given: machine, on: {licencesRequested: () => licencesSheet.made().open()}};
        case "software-update":
            return {file: "SoftwareUpdatePage.qml", given: {updates: updateState, store: cfg, system: sys}, on: {
                infoRequested: topic => updateSheet.made().openFor(topic),
                paneRequested: id => root.select(id),
                setupRequested: setup => terminalSetup.made().openFor(setup),
                snapshotsRequested: () => snapshotsSheet.made().openSheet(),
                endSessionRequested: action => (action === "restart" ? restartSheet : logOutSheet).made().open()
            }};
        case "storage":
            return {file: "StoragePage.qml", given: machine, on: {
                allVolumesRequested: () => volumesSheet.made().open(),
                emptyTrashRequested: () => emptyTrash.made().open()
            }};
        case "backups":
            return {file: "BackupsPage.qml", given: machine, on: {
                addRequested: connect => addBackupPlace.made().openFor(connect),
                placeRequested: id => backupPlace.made().openFor(id),
                sheetRequested: () => recoverySheet.made().openSheet(),
                keepYearRequested: () => keepYear.made().openSheet(),
                exclusionsRequested: () => backupExclusions.made().openSheet(),
                restoreRequested: () => backupRestore.made().openSheet(),
                snapshotsRequested: () => snapshotsSheet.made().openSheet(),
                setupRequested: setup => terminalSetup.made().openFor(setup)
            }};
        case "datetime":
            return {file: "DateTimePage.qml", given: all, on: {setRequested: wall => timeSheet.made().openAt(wall)}};
        case "language":
            return {file: "LanguagePage.qml", given: all, on: {logOutRequested: () => logOutSheet.made().open()}};
        case "fonts":
            return {file: "FontsPage.qml", given: machine, on: {
                fontRequested: path => root.offerFont(path),
                allFontsRequested: () => allFonts.made().openSheet()
            }};
        case "login":
            return {file: "LoginItemsPage.qml", given: all, on: {addRequested: apps => appPicker.made().openWith(apps)}};
        // General > Sharing: Remote Login (ADR-0045 OC-7).
        case "sharing":
            return {file: "SharingPage.qml", given: machine, on: {
                setupRequested: setup => terminalSetup.made().openFor(setup),
                firewallRequested: (setup, shared) => terminalSetup.made().openForShared(setup, shared),
                openRequested: pane => root.select(pane),
                hotspotRequested: (spot, start, offer) => hotspotSheet.made().openFor(spot, start, offer)
            }};
        case "default-apps":
            return {file: "DefaultAppsPage.qml", given: {backend: root.backend}, on: {
                appPickerRequested: (apps, texts, chosen) => appPicker.made().openWith(apps, texts, chosen)
            }};
        }
        return null;
    }

    // The page in front when it is the one of `file` (else null): what the sheets give their answers to.
    function pageMade(file: string): var {
        return (root.frontIsA ? pageA : pageB).file === file ? root.pageItem : null;
    }

    function loadPage(): void {
        const front = root.frontIsA ? pageA : pageB;
        const back = root.frontIsA ? pageB : pageA;
        // Back to the page shown while another was being built: that one is dropped.
        if (front.page === root.wantedPage)
            back.drop();
        else
            back.take(root.wantedPage);
    }

    function pageLoaded(loader: PageLoader): void {
        const front = root.frontIsA ? pageA : pageB;
        if (loader === front || loader.page !== root.wantedPage)
            return;
        root.frontIsA = loader === pageA;
        front.drop();
        Qt.callLater(root.openPlace);
    }

    onWantedPageChanged: {
        if (root.pagesStarted)
            root.loadPage();
    }

    // One of the two places a pane is built in.
    component PageLoader: Loader {
        id: place
        // The section it holds and its page's file, "" while it holds none.
        property string page: ""
        property string file: ""

        function take(id: string): void {
            const wanted = root.pageOf(id);
            place.page = id;
            place.file = wanted.file;
            const given = Object.assign({}, wanted.given ?? {});
            for (const name of Object.keys(wanted.follow ?? {}))
                given[name] = Qt.binding(wanted.follow[name]);
            place.setSource(Qt.resolvedUrl(wanted.file), given);
        }

        function drop(): void {
            place.page = "";
            place.file = "";
            place.setSource("");
        }

        asynchronous: root.pagesStarted
        onLoaded: {
            const signals = root.pageOf(place.page)?.on ?? {};
            const made = place.item as QtObject;
            for (const name of Object.keys(signals))
                made[name].connect(signals[name]);
            root.bindFoot(place.item as SettingsPage, place.page);
            root.pageLoaded(place);
        }
    }

    // Back to the original settings, pane by pane or all of them from General (Restore.js): what the pane's foot shows, and what brings
    // back what was there before ({pane: {key: value}}), for as long as the window lives.
    property var restored: ({})

    function restore(pane: string): void {
        const keys = Restore.changed(pane, k => cfg.value(k));
        const before = {};
        for (const key of keys)
            before[key] = cfg.value(key);
        if (cfg.setMany(Restore.originals(keys)))
            root.restored = Object.assign({}, root.restored, {[pane]: before});
    }

    function undoRestore(pane: string): void {
        if (root.restored[pane] !== undefined && cfg.setMany(root.restored[pane])) {
            const left = Object.assign({}, root.restored);
            delete left[pane];
            root.restored = left;
        }
    }

    function bindFoot(page: SettingsPage, pane: string): void {
        if (page === null || Restore.keysOf(pane).length === 0)
            return;
        page.foot.everything = pane === "general";
        page.foot.changed = Qt.binding(() => Restore.changed(pane, k => cfg.value(k)).length > 0);
        page.foot.undoable = Qt.binding(() => root.restored[pane] !== undefined);
        page.foot.restoreRequested.connect(() => restoreSheet.made().openFor(pane));
        page.foot.undoRequested.connect(() => root.undoRestore(pane));
    }

    ConfigStore {
        id: cfg
        backend: root.backend
    }

    // Settings' own dates and numbers follow the region chosen on its page, at once (Backend::applyRegion).
    readonly property string regionFormats: cfg.value("region.formats") ?? "auto"
    onRegionFormatsChanged: root.backend?.applyRegion?.(root.regionFormats)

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

    // A section id may carry a display: "wallpaper@DP-2" opens Wallpaper on that output (the desktop's Change Wallpaper…), "desktop@DP-2"
    // Desktop & Dock (the Dock's own menu).
    // "keyboard=search:sys.lock Lock Screen" Keyboard, with the box that takes the keys of that command of Search.
    // It may name a place on the pane: "search#clipboard" (SearchIndex.places); an app of Notifications may be called anything.
    function paneOf(id: string): string {
        if (id.indexOf(root.notificationAppPrefix) === 0)
            return id;
        const pane = id.split(/[@#=+]/)[0];
        // The former ids of Calm (Focus, and Quiet's sub-pane before Q-42 made them one mode) still open it.
        return pane === "focus" || pane === "dnd" ? "calm" : pane;
    }

    // "+jose" after it: José leads there, and says "Here" beside the row (Here.qml).
    readonly property string leads: "+jose"
    property bool led: root.startSection.endsWith(root.leads)
    function placeOf(id: string): string {
        const place = id.endsWith(root.leads) ? id.slice(0, -root.leads.length) : id;
        return place.indexOf(root.notificationAppPrefix) !== 0 && place.indexOf("#") >= 0 && SearchIndex.known(place) ? place : "";
    }

    // Goes to the place asked for, once its pane is the one shown: the sheet that holds it, or its row, scrolled to and marked.
    function openPlace(): void {
        const place = root.pendingPlace;
        if (place === "" || root.pageLoading || root.settingsPage === null || root.paneOf(place) !== root.selectedId)
            return;
        switch (place) {
        case "wallpaper#screen-saver":
            screenSaverSheet.made().open();
            break;
        case "users#add":
            addAccount.made().openSheet();
            break;
        case "users#password": {
            // Their own account, once AccountsService has said which it is.
            if (root.usersState === null)
                return;
            const mine = root.usersState.accounts.find(a => a.self);
            if (mine !== undefined)
                accountPassword.made().openFor(mine);
            break;
        }
        default:
            root.settingsPage.scarf = cfg.value("jose.scarf");
            root.settingsPage.showPlace(place.substring(place.indexOf("#") + 1), root.led);
        }
        root.pendingPlace = "";
    }

    // A font file to show and to offer for installing (Fonts, or a font opened from Files: src/main.cpp).
    function offerFont(path: string): void {
        // A sheet that waits for an answer keeps the window.
        if (root.sheetShown())
            return;
        root.select("fonts");
        installFont.made().openFor(path);
    }

    onUsersStateChanged: root.openPlace()

    function displayOf(id: string): string {
        const i = id.indexOf("@");
        return i < 0 ? "" : id.substring(i + 1);
    }

    // The output Wallpaper is asked to show; set again, to the same name too, at each request.
    property string wallpaperDisplay: root.displayOf(root.startSection)
    // The same for Desktop & Dock (the Dock's own menu, Dock Settings… for that Dock's display).
    property string desktopDisplay: root.paneOf(root.startSection) === "desktop" ? root.displayOf(root.startSection) : ""

    // And Keyboard, a command of Search to give keys to (OwnShortcuts.commandAction), "" for none.
    property string shortcutCommand: root.commandOf(root.startSection)

    function commandOf(id: string): string {
        const action = id.substring("keyboard=".length);
        return id.startsWith("keyboard=") && Bindings.commandOf(action) !== "" ? action : "";
    }

    // A sheet is over the window. Its answer goes to the page under it, so the pane does not change meanwhile (the global
    // menu's View items and a request from another process still reach select: the Wi-Fi password typed, or a display trial
    // to keep, would be dropped with the page).
    function sheetShown(): bool {
        return root.sheets.some(s => s.shown);
    }

    function select(id: string): void {
        if (root.sheetShown())
            return;
        const shown = root.pointerPane(root.paneOf(id));
        root.shownPlace = root.placeOf(id);
        root.led = id.endsWith(root.leads);
        root.pendingPlace = root.shownPlace;
        root.wallpaperDisplay = "";
        root.wallpaperDisplay = root.paneOf(id) === "wallpaper" ? root.displayOf(id) : "";
        root.desktopDisplay = "";
        root.desktopDisplay = root.paneOf(id) === "desktop" ? root.displayOf(id) : "";
        root.shortcutCommand = "";
        root.shortcutCommand = root.commandOf(id);
        root.navState = NavHistory.visit(root.navState, shown);
        root.selectedId = shown;
        Qt.callLater(root.openPlace);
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

    readonly property bool canGoBack: NavHistory.canBack(root.navState)
    readonly property bool canGoForward: NavHistory.canForward(root.navState)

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

    // Global menu (T1). Its shortcuts duplicate those below; see GlobalMenu.qml for the single dispatch.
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

    // The pane before, and the one after: the keys of Files and of the Store, and the mouse's side buttons (audit 2, A2b-22).
    Shortcut {
        sequences: ["Ctrl+[", "Alt+Left"]
        enabled: root.canGoBack
        onActivated: root.navBack()
        onActivatedAmbiguously: root.navBack()
    }

    Shortcut {
        sequences: ["Ctrl+]", "Alt+Right"]
        enabled: root.canGoForward
        onActivated: root.navForward()
        onActivatedAmbiguously: root.navForward()
    }

    // As in Files (HistoryButtons.qml): over the whole window, and nothing under it loses a click or a hover.
    Item {
        anchors.fill: parent
        z: 1

        TapHandler {
            longPressThreshold: 0
            acceptedButtons: Qt.BackButton
            acceptedDevices: PointerDevice.Mouse
            onTapped: root.navBack()
        }
        TapHandler {
            longPressThreshold: 0
            acceptedButtons: Qt.ForwardButton
            acceptedDevices: PointerDevice.Mouse
            onTapped: root.navForward()
        }
    }

    // Whether the sidebar's (or the search's) line stands for what is shown: the place, the pane, or the hub of the sub-pane.
    function isShown(id: string): bool {
        return root.shownPlace !== "" && root.filtered.some(s => s.id === root.shownPlace) ? id === root.shownPlace
            : id === root.selectedId || id === root.parentOf(root.selectedId);
    }

    // The arrows go to a place's page and mark its row, but open no sheet: one would take the keyboard away in the middle of the list.
    function stepSection(direction: int): void {
        // The pane itself before its hub, when a search lists both.
        let index = root.filtered.findIndex(s => s.id === root.selectedId && root.isShown(s.id));
        if (index < 0)
            index = root.filtered.findIndex(s => root.isShown(s.id));
        const next = Math.max(0, Math.min(root.filtered.length - 1, index + direction));
        if (root.filtered.length > 0)
            root.stepTo(root.filtered[next].id);
    }

    readonly property list<string> sheetPlaces: ["wallpaper#screen-saver", "users#add", "users#password"]
    function stepTo(id: string): void {
        root.select(id);
        if (root.sheetPlaces.indexOf(id) >= 0)
            root.pendingPlace = "";
    }

    Item {
        id: sidebar
        z: 1 // above the detail pane
        // Whole device pixels (223 is 278.75 at 1.25: the sidebar's edge and the detail pane on half a pixel; PixelGrid, P9).
        // As wide as its longest name asks (SidebarPanel.fittedWidth): the French names and a larger Text Size are not cut.
        width: panel.fittedWidth
        height: parent.height

        // The sidebar, edge to edge in Mist (cahier des charges § 6.3, docs/design-system.md section 12.9), the detail pane
        // straight beside it. Everything below keeps window coordinates (the capsule and the search field where they were).
        SidebarPanel {
            id: panel
            anchors.fill: parent
            baseWidth: Tokens.settingsSidebarWidth
            labels: root.available.filter(s => s.parent === undefined).map(s => s.title)
            labelRoom: Tokens.windowSidebarPanelInset + 2 * Tokens.settingsSidebarInset + Appearance.symbolSize(Tokens.settingsSidebarIconSize) + 3 * Tokens.spacingSm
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
                // Where the rows stood in the floating panel of before: the window's inset, then the sidebar's own; less the room
                // of the focus ring, which the list would clip (its own margins below).
                leftMargin: Tokens.windowSidebarPanelInset + Tokens.settingsSidebarInset - list.ringRoom
                rightMargin: Tokens.settingsSidebarInset - list.ringRoom
                bottomMargin: Tokens.windowSidebarPanelInset
            }
            // The keyboard's ring with its gap, whole on every side of a row (audit 2, A2b-23: the list cut it on the left and the right).
            readonly property real ringRoom: PixelGrid.ringRoom(Tokens.controlFocusOutline, Tokens.controlFocusGap, PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
            model: root.filtered
            spacing: 0
            // Room for the focus ring outside the rows, on every side (the list clips).
            topMargin: list.ringRoom
            bottomMargin: list.ringRoom
            leftMargin: list.ringRoom
            rightMargin: list.ringRoom
            clip: true
            // The wheel and two-finger scrolling move the list, stopping at the ends; the mouse never drags it, so a
            // click on a row always selects it. The shared overlay scroll bar sits on the right edge (faint when idle).
            acceptedButtons: Qt.NoButton
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: false
            // The selected row holds the list's focus, so a screen reader says the page the list is entered on and each one the arrows
            // open (R-8.2); without it the focus stayed on the first row. The view itself is moved by showSelected alone.
            currentIndex: root.filtered.findIndex(e => e.id === root.selectedId || e.id === root.parentOf(root.selectedId))
            highlightFollowsCurrentItem: false
            // Nothing to move to while the search finds nothing.
            activeFocusOnTab: root.filtered.length > 0
            Accessible.role: Accessible.List
            Accessible.name: qsTr("Sections")
            ScrollBar.vertical: ScrollBar {}

            // The selected row stays in view whoever selected it: keys, a click, search, a deep link, back and forward.
            // Its focus ring (outside the row) stays inside the clipped list too, which positionViewAtIndex does not allow for.
            // Not before the list has room for that row: while the window is still being laid out its height is none or below
            // zero, and the row "contained" in it would leave the rows above it scrolled away once the list has its height.
            function showSelected(): void {
                if (list.height < Tokens.settingsSidebarItemHeight + 2 * list.ringRoom)
                    return;
                for (let i = 0; i < root.filtered.length; i++) {
                    if (root.isShown(root.filtered[i].id)) {
                        const ring = list.ringRoom;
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
                if (!root.searching) {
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
            // The first heights the list gets, while the window is laid out, bring the selected row into view from the top: a height of
            // a few rows only would leave the rows above it scrolled away once the list has its own (audit 2, A2a-24). From the first
            // frame on, or as soon as the person scrolls, a later height (a window resize) moves nothing: a deferred call must never
            // undo a scroll under way.
            property bool placed: false
            Connections {
                target: root
                enabled: !list.placed
                function onFrameSwapped(): void {
                    list.placeOnce();
                    list.placed = list.height >= Tokens.settingsSidebarItemHeight + 2 * list.ringRoom;
                }
            }
            onMovementStarted: list.placed = true
            onHeightChanged: {
                if (!list.placed)
                    Qt.callLater(list.placeOnce);
            }
            function placeOnce(): void {
                if (list.placed || list.height < Tokens.settingsSidebarItemHeight + 2 * list.ringRoom)
                    return;
                list.contentY = list.originY - list.topMargin;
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
                const current = root.filtered.findIndex(e => root.isShown(e.id));
                const typed = TypeAhead.key(typeState, event.text, chord, root.filtered.map(e => e.title), current, Date.now(), Tokens.controlTypeAheadResetMs);
                typeState = typed;
                if (typed.taken) {
                    if (typed.index >= 0)
                        root.stepTo(root.filtered[typed.index].id);
                    event.accepted = true;
                } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && root.shownPlace !== "") {
                    root.select(root.shownPlace);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Up) {
                    root.stepSection(-1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down) {
                    root.stepSection(1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Home && root.filtered.length > 0) {
                    root.stepTo(root.filtered[0].id);
                    event.accepted = true;
                } else if (event.key === Qt.Key_End && root.filtered.length > 0) {
                    root.stepTo(root.filtered[root.filtered.length - 1].id);
                    event.accepted = true;
                }
            }

            delegate: Item {
                id: entry

                required property var modelData
                required property int index
                readonly property bool selected: root.isShown(entry.modelData.id)
                // The first row of a new sidebar group: a gap above it. Search results are one list, without gaps.
                readonly property bool searching: root.searching
                readonly property real gap: !entry.searching && entry.index > 0 && root.filtered[entry.index - 1].group !== entry.modelData.group
                    ? Tokens.settingsSidebarGroupGap : 0
                // Among search results, a sub-pane names its hub (UI audit of 2026-12-09, 5.10: two "Keyboard" rows were one).
                readonly property string hubTitle: entry.searching && entry.modelData.parent !== undefined ? root.titleOf(entry.modelData.parent) : ""
                readonly property string spokenTitle: entry.hubTitle !== "" ? qsTr("%1, in %2").arg(entry.modelData.title).arg(entry.hubTitle) : entry.modelData.title

                width: ListView.view.width - 2 * list.ringRoom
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

        // Nothing answers the search: said where the results would be (R-8.4).
        StateMessage {
            objectName: "searchEmpty"
            visible: root.searching && root.filtered.length === 0
            y: search.y + search.height
            width: parent.width
            glyph: "search"
            text: qsTr("No settings for “%1”").arg(root.query.trim())
            detail: qsTr("Try another word, or fewer letters.")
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
                    enabled: root.canGoBack
                    accessibleName: qsTr("Back")
                    onClicked: root.navBack()
                }

                ToolButton {
                    capsule: true
                    navigation: "forward"
                    enabled: root.canGoForward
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

        // What a damaged settings file leaves the person to do (audit 2, A1-19), under the banner: never a dead end.
        Column {
            id: repairs
            visible: cfg.blocked
            x: Tokens.spacingLg
            y: banner.y + banner.height + Tokens.spacingMd
            width: parent.width - 2 * Tokens.spacingLg
            spacing: Tokens.spacingSm
            property bool detailsShown: false

            Flow {
                width: parent.width
                spacing: Tokens.spacingSm

                Button {
                    objectName: "repairLast"
                    // Read again each time the file is found damaged.
                    visible: cfg.blocked && cfg.last() !== null
                    push: true
                    primary: true
                    text: qsTr("Go Back to My Last Settings")
                    onClicked: cfg.repair(false)
                }
                Button {
                    objectName: "repairAll"
                    push: true
                    text: qsTr("Reset Everything…")
                    onClicked: resetSheet.made().open()
                }
                Button {
                    push: true
                    text: repairs.detailsShown ? qsTr("Hide Details") : qsTr("Show Details")
                    onClicked: repairs.detailsShown = !repairs.detailsShown
                }
            }

            Text {
                objectName: "repairDetails"
                visible: repairs.detailsShown
                width: parent.width
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyCaptionLineHeight
                text: cfg.path + "\n" + root.fragment(cfg.error)
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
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
        PageLoader {
            id: pageA
            anchors.fill: pageArea
            enabled: pageArea.enabled
            opacity: pageArea.opacity
            visible: root.frontIsA
        }

        PageLoader {
            id: pageB
            anchors.fill: pageArea
            enabled: pageArea.enabled
            opacity: pageArea.opacity
            visible: !root.frontIsA
        }

        Item {
            id: pageArea
            anchors {
                top: repairs.visible ? repairs.bottom : banner.visible ? banner.bottom : detailToolbar.bottom
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            // A malformed file makes every control inert (nothing is written).
            enabled: !cfg.blocked
            opacity: cfg.blocked ? Tokens.materialDisabledOpacity : 1
        }
    }

    // A sheet of the window, made the first time it is asked for and kept: forty sheets made before the window's first frame were a
    // quarter of what opening Settings cost (audit 2, A9-05). `file` names it, never its type (pageOf says why), or `form` writes it
    // here; `given`, `follow` and `on` are pageOf's. While it is not made, `sheet` is null and there is nothing to close or to empty.
    component LazySheet: QtObject {
        id: door

        property string file: ""
        property Component form: null
        property var given: ({})
        property var follow: ({})
        property var on: ({})
        property var sheet: null
        readonly property bool shown: door.sheet !== null && door.sheet.shown

        // The sheet, made now when it was not yet.
        function made(): var {
            if (door.sheet !== null)
                return door.sheet;
            const form = door.form ?? Qt.createComponent(Qt.resolvedUrl(door.file));
            if (form.status === Component.Error)
                console.error(form.errorString());
            const values = Object.assign({}, door.given);
            for (const name of Object.keys(door.follow))
                values[name] = Qt.binding(door.follow[name]);
            const sheet = form.createObject(root.contentItem, values) as Sheet;
            const below = sheet.z;
            // As it appears it takes note of what has the keyboard (the page's button that opened it; Sheet.open shows the sheet before it
            // moves the focus into its panel), and gives it back when it closes; and it stands over a sheet it was opened from.
            sheet.shownChanged.connect(() => {
                if (!sheet.shown)
                    return;
                sheet.focusBack = root.activeFocusItem;
                sheet.z = root.sheets.reduce((top, s) => s !== door && s.shown ? Math.max(top, s.sheet.z + 1) : top, below);
            });
            for (const name of Object.keys(door.on))
                (sheet as QtObject)[name].connect(door.on[name]);
            door.sheet = sheet;
            return sheet;
        }
    }

    // Battery > Options…: Prevent automatic sleeping when the display is off (on battery and on the power adapter).
    LazySheet {
        id: powerOptionsSheet
        file: "PowerOptionsSheet.qml"
        given: ({store: cfg})
    }

    // Battery > (i): Battery Health, Charging (the charge limit goes back to the page).
    LazySheet {
        id: batteryInfo
        file: "BatteryInfoSheet.qml"
        follow: ({live: () => root.pageMade("BatteryPage.qml")?.power ?? null})
        on: ({limitRequested: on => root.pageMade("BatteryPage.qml")?.setLimit(on)})
    }

    // Wi-Fi: a secured network's password, Details…, Forget This Network…: sheets over the whole window; the page acts on the
    // answers. Network shows an Ethernet service's addresses in the same details sheet.
    LazySheet {
        id: wifiPassword
        file: "WifiPasswordSheet.qml"
        on: ({join: (net, psk) => root.pageMade("WifiPage.qml")?.join(net, psk)})
    }

    LazySheet {
        id: joinNetwork
        file: "JoinNetworkSheet.qml"
        on: ({join: (net, spec) => root.pageMade("WifiPage.qml")?.joinOther(net, spec)})
    }

    LazySheet {
        id: networkDetails
        file: "NetworkDetailsSheet.qml"
        on: ({
                disconnectRequested: () => root.pageMade("WifiPage.qml")?.disconnect(),
                forgetRequested: net => forgetNetwork.made().openFor(net),
                shareRequested: net => shareNetwork.made().openFor(net),
                addressesRequested: (name, device) => networkAddress.made().openFor(name, device),
                // Share Network… where Omarchy's omarchy-network-qr is installed, looked for when the sheet opens (ADR-0045 OC-10);
                // never in a dev session, whose Wi-Fi pane shows the owner's real network (its code would draw the owner's password
                // into the evidence screenshots; the Backend refuses the query there too: security review of ADR-0045, M-2).
                shownChanged: () => {
                    if (networkDetails.sheet.shown)
                        networkDetails.sheet.canShare = !sys.dev && root.backend.hasCommand("omarchy-network-qr");
                }
            })
    }

    // Wi-Fi > Details > Share Network…: the current network's QR code (ADR-0045 OC-10).
    LazySheet {
        id: shareNetwork
        file: "ShareNetworkSheet.qml"
        given: ({backend: root.backend})
    }

    LazySheet {
        id: forgetNetwork
        file: "ForgetNetworkSheet.qml"
        on: ({forget: net => root.pageMade("WifiPage.qml")?.forget(net)})
    }

    // José > What José Keeps > Forget Everything…
    LazySheet {
        id: forgetKept
        file: "ForgetKeptSheet.qml"
        on: ({accepted: () => root.pageMade("JosePage.qml")?.forgetKept("all")})
    }

    // Network > a connection > Address and DNS…, and Network > Proxy.
    LazySheet {
        id: networkAddress
        file: "NetworkAddressSheet.qml"
        given: ({backend: root.backend, system: sys})
    }

    LazySheet {
        id: proxySheet
        file: "ProxySheet.qml"
        given: ({backend: root.backend, system: sys})
        on: ({applied: () => root.pageMade("NetworkPage.qml")?.readProxy()})
    }

    // VPN: the (…) menu of one: the name and password it signs in with, its name, and its removal, asked first.
    LazySheet {
        id: vpnAccount
        file: "VpnAccountSheet.qml"
        on: ({answered: (uuid, user, password) => root.pageMade("VpnPage.qml")?.signIn(uuid, user, password)})
    }

    LazySheet {
        id: vpnRename
        form: Component {
            Sheet {
                id: renameVpn
                property var vpn: null
                title: renameVpn.vpn ? qsTr("Rename “%1”").arg(renameVpn.vpn.name) : ""
                withField: true
                placeholder: qsTr("Name")
                confirmText: qsTr("Rename")
                confirmHandler: text => text.trim() === "" ? qsTr("Type a name.") : ""
                onAccepted: root.pageMade("VpnPage.qml")?.rename(renameVpn.vpn.uuid, renameVpn.fieldText)

                function openFor(vpn: var): void {
                    renameVpn.vpn = vpn;
                    renameVpn.setField(vpn.name);
                    renameVpn.open();
                }
            }
        }
    }

    LazySheet {
        id: vpnRemove
        form: Component {
            Sheet {
                id: removeVpn
                property var vpn: null
                title: removeVpn.vpn ? qsTr("Remove the VPN “%1”?").arg(removeVpn.vpn.name) : ""
                message: qsTr("Its settings and passwords are removed from this computer. To use it again, add its file again.")
                confirmText: qsTr("Remove")
                destructive: true
                onAccepted: root.pageMade("VpnPage.qml")?.remove(removeVpn.vpn.uuid)

                function openFor(vpn: var): void {
                    removeVpn.vpn = vpn;
                    removeVpn.open();
                }
            }
        }
    }

    // Bluetooth: a device's sheet and Forget This Device…; the page acts on the answers.
    LazySheet {
        id: bluetoothDevice
        file: "BluetoothDeviceSheet.qml"
        on: ({
                connectRequested: device => root.pageMade("BluetoothPage.qml")?.connectDevice(device),
                forgetRequested: device => forgetDevice.made().openFor(device)
            })
    }

    LazySheet {
        id: forgetDevice
        file: "ForgetDeviceSheet.qml"
        on: ({forget: device => root.pageMade("BluetoothPage.qml")?.forget(device)})
    }

    // Connect: a device's sheet, the code to compare, the clipboard's question, Unpair…, Add Phone…, Add iPhone… and Add Address…; the page
    // acts on the answers.
    LazySheet {
        id: connectDevice
        file: "ConnectDeviceSheet.qml"
        follow: ({page: () => root.pageMade("ConnectPage.qml")})
        on: ({
                unpairRequested: (device, name) => unpairDevice.made().openFor(device, name),
                // Opened from the guide, which has the keyboard again after it.
                shownChanged: () => {
                    if (!connectDevice.shown)
                        connectApp.sheet?.resume();
                }
            })
    }

    LazySheet {
        id: connectApp
        file: "ConnectAppSheet.qml"
        follow: ({page: () => root.pageMade("ConnectPage.qml")})
        on: ({iphoneRequested: () => connectPhone.made().open()})
    }

    // It opens above the guide, which has the keyboard again after it.
    LazySheet {
        id: connectPair
        file: "ConnectPairSheet.qml"
        follow: ({page: () => root.pageMade("ConnectPage.qml")})
        on: ({
                shownChanged: () => {
                    if (!connectPair.shown)
                        connectApp.sheet?.resume();
                }
            })
    }

    LazySheet {
        id: unpairDevice
        file: "UnpairDeviceSheet.qml"
        on: ({
                unpair: device => root.pageMade("ConnectPage.qml")?.unpair(device),
                shownChanged: () => {
                    if (!unpairDevice.shown)
                        connectApp.sheet?.resume();
                }
            })
    }

    LazySheet {
        id: connectClipboard
        file: "ConnectClipboardSheet.qml"
        on: ({
                share: device => root.pageMade("ConnectPage.qml")?.allow(device, "clipboard", true),
                shownChanged: () => {
                    if (!connectClipboard.shown)
                        connectApp.sheet?.resume();
                }
            })
    }

    LazySheet {
        id: connectPhone
        file: "ConnectPhoneSheet.qml"
        follow: ({page: () => root.pageMade("ConnectPage.qml")})
        on: ({appRequested: () => connectApp.made().openFor("appstore")})
    }

    LazySheet {
        id: connectAddress
        file: "ConnectAddressSheet.qml"
        on: ({add: address => root.pageMade("ConnectPage.qml")?.setAddress(address, true)})
    }

    // Displays (ADR-0031): keep or revert a change while the shell counts down; Arrange… for several displays.
    LazySheet {
        id: displayKeep
        file: "DisplayKeepSheet.qml"
        follow: ({canKeep: () => root.pageMade("DisplaysPage.qml")?.trialApplied ?? false})
        on: ({
                keep: () => root.pageMade("DisplaysPage.qml")?.keep(),
                revert: () => root.pageMade("DisplaysPage.qml")?.revert()
            })
    }

    LazySheet {
        id: displayArrange
        file: "ArrangeSheet.qml"
        follow: ({live: () => root.pageMade("DisplaysPage.qml")?.monitors ?? []})
        on: ({
                arranged: positions => root.pageMade("DisplaysPage.qml")?.arrange(positions),
                // The menu bar dragged to another display (ADR-0044): that display becomes the main one, at once.
                mainChosen: name => root.pageMade("DisplaysPage.qml")?.makeMain(name)
            })
    }

    // The question before a display changes its input (ADR-0079).
    LazySheet {
        id: inputChange
        file: "InputChangeSheet.qml"
        on: ({change: (output, code) => root.pageMade("DisplaysPage.qml")?.changeInput(output, code)})
    }

    // Privacy & Security > Disk Encryption > Change Password… through UDisks2 (ADR-0045 OC-8).
    LazySheet {
        id: diskPassword
        file: "DiskPasswordSheet.qml"
        given: ({system: sys, backend: root.backend})
    }

    LazySheet {
        id: fingerprintEnroll
        file: "FingerprintEnrollSheet.qml"
        given: ({backend: root.backend, system: sys})
        on: ({
                ended: () => root.pageMade("FingerprintPage.qml")?.refresh(),
                terminalRequested: () => terminalSetup.made().openFor("fingerprint-setup")
            })
    }

    // Delete…: asked first: a deleted fingerprint must be enrolled again.
    LazySheet {
        id: deleteFingerprint
        form: Component {
            Sheet {
                id: deletePrint
                property string finger: ""
                property string name: ""
                title: qsTr("Delete the fingerprint “%1”?").arg(deletePrint.name)
                message: qsTr("This finger will no longer unlock this computer, approve administrator prompts or run sudo.")
                confirmText: qsTr("Delete")
                destructive: true

                function openFor(finger: string, name: string): void {
                    deletePrint.finger = finger;
                    deletePrint.name = name;
                    deletePrint.open();
                }

                onAccepted: sys.act("delete fingerprint", {op: "fprint.delete", finger: deletePrint.finger}, "fprint.act")
            }
        }
    }

    // Users: the page's state, for the sheets (null while another pane is shown).
    readonly property var usersState: root.pageMade("UsersPage.qml")?.accountsState ?? null

    LazySheet {
        id: accountSheet
        file: "AccountSheet.qml"
        given: ({system: sys})
        follow: ({accountsState: () => root.usersState, generation: () => root.pageMade("UsersPage.qml")?.generation ?? 0})
        on: ({
                renameRequested: account => renameAccount.made().openFor(account),
                passwordRequested: account => accountPassword.made().openFor(account),
                removeRequested: account => removeAccount.made().openFor(account),
                revokeRequested: account => revokeAdmin.made().openFor(account)
            })
    }

    LazySheet {
        id: addAccount
        file: "AddAccountSheet.qml"
        given: ({system: sys, backend: root.backend})
        follow: ({accountsState: () => root.usersState})
        on: ({created: name => {
                const page = root.pageMade("UsersPage.qml");
                if (page)
                    page.done = qsTr("The account of %1 is ready.").arg(name);
            }})
    }

    LazySheet {
        id: accountPassword
        file: "AccountPasswordSheet.qml"
        given: ({system: sys})
        on: ({changed: name => {
                const page = root.pageMade("UsersPage.qml");
                if (page)
                    page.done = name === "" ? qsTr("Your password was changed.") : qsTr("The password of %1 was changed.").arg(name);
            }})
    }

    LazySheet {
        id: removeAccount
        file: "RemoveAccountSheet.qml"
        given: ({system: sys})
    }

    // The full name: the sheet's own field, filled with the name it has.
    LazySheet {
        id: renameAccount
        form: Component {
            Sheet {
                id: rename
                property var account: null
                title: rename.account ? qsTr("Change the full name of “%1”").arg(rename.account.name) : ""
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
                    if (rename.account === null || text.trim() === rename.account.fullName)
                        return "";
                    if (!sys.act("rename account", {op: "account.setName", uid: rename.account.uid, fullName: text.trim()}, "accounts.act") && sys.dev)
                        return qsTr("Not applied in a dev session.");
                    return "";
                }

                function openFor(account: var): void {
                    rename.account = account;
                    rename.errorText = "";
                    rename.setField(account.fullName);
                    rename.open();
                }
            }
        }
    }

    // Removing the administrator right: asked first, as every change that cannot be taken back by the same person.
    LazySheet {
        id: revokeAdmin
        form: Component {
            Sheet {
                id: revoke
                property var account: null
                title: revoke.account ? qsTr("Make “%1” a standard account?").arg(Users.shownName(revoke.account)) : ""
                message: revoke.account && revoke.account.self
                    ? qsTr("You will no longer be able to install apps, change system settings or manage these accounts. Only another administrator can give the right back.")
                    : revoke.account ? qsTr("%1 will no longer be able to install apps, change system settings or manage these accounts. An administrator can give the right back.").arg(Users.shownName(revoke.account)) : ""
                confirmText: qsTr("Make Standard")
                destructive: true

                function openFor(account: var): void {
                    revoke.account = account;
                    revoke.open();
                }

                onAccepted: {
                    if (revoke.account !== null)
                        sys.act("remove administrator", {op: "account.setAdmin", uid: revoke.account.uid, admin: false}, "accounts.act");
                }
            }
        }
    }

    // The setups only Omarchy's terminal can do, behind the sheet that says why (ADR-0045 OC-0.4, OC-0.7): Keyboard's
    // Dictation, Battery's Hibernation, Privacy & Security's disk password without UDisks2, Fingerprint & Security Key, Sharing's
    // first Remote Login.
    LazySheet {
        id: terminalSetup
        file: "TerminalSetupSheet.qml"
        given: ({system: sys, backend: root.backend})
    }

    // Sharing: the shared connection's name and password.
    LazySheet {
        id: hotspotSheet
        file: "HotspotSheet.qml"
        given: ({backend: root.backend, system: sys})
        on: ({answered: (name, password, start) => root.pageMade("SharingPage.qml")?.saveHotspot(name, password, start)})
    }

    // Fonts: a font file and the question whether to install it, and every family there is.
    LazySheet {
        id: installFont
        file: "FontSheet.qml"
        given: ({backend: root.backend})
        on: ({installed: () => root.pageMade("FontsPage.qml")?.readOwn()})
    }

    LazySheet {
        id: allFonts
        file: "FontListSheet.qml"
    }

    // Printers: a printer's sheet, Remove Printer…'s confirmation and Add Printer…; the page acts on the answers.
    LazySheet {
        id: printerSheet
        file: "PrinterSheet.qml"
        given: ({backend: root.backend, system: sys})
        follow: ({live: () => root.pageMade("PrintersPage.qml")?.detailsOf(printerSheet.sheet?.printer?.name ?? "") ?? null})
        on: ({
                removeRequested: printer => removePrinter.made().openFor(printer),
                resumeRequested: name => root.pageMade("PrintersPage.qml")?.resume(name)
            })
    }

    LazySheet {
        id: removePrinter
        file: "RemovePrinterSheet.qml"
        on: ({remove: name => root.pageMade("PrintersPage.qml")?.remove(name)})
    }

    LazySheet {
        id: addPrinter
        file: "AddPrinterSheet.qml"
        follow: ({
                found: () => root.pageMade("PrintersPage.qml")?.found ?? [],
                answered: () => root.pageMade("PrintersPage.qml")?.foundAnswered ?? false
            })
        on: ({
                picked: printer => root.pageMade("PrintersPage.qml")?.add(printer),
                shownChanged: () => {
                    if (!addPrinter.sheet.shown)
                        root.pageMade("PrintersPage.qml")?.stopSearching();
                }
            })
    }

    // Keyboard: the shortcuts, read-only; Input Sources and the layout to add (the page writes each change).
    LazySheet {
        id: keyboardShortcuts
        file: "KeyboardShortcutsSheet.qml"
        given: ({backend: root.backend})
        on: ({changeRequested: (shortcuts, changes, signs, entry, title) => shortcutChange.made().openFor(shortcuts, changes, signs, entry, title)})
    }

    LazySheet {
        id: shortcutChange
        file: "ShortcutChangeSheet.qml"
        given: ({backend: root.backend})
        on: ({chosen: raw => {
                const failure = keyboardShortcuts.sheet.change(shortcutChange.sheet.entry, raw);
                if (failure !== "")
                    shortcutChange.sheet.errorText = failure;
            }})
    }

    LazySheet {
        id: inputSources
        file: "InputSourcesSheet.qml"
        given: ({system: sys, backend: root.backend})
        on: ({
                changed: list => root.pageMade("KeyboardPage.qml")?.setSources(list),
                addRequested: (layouts, used, offered) => layoutPicker.made().openWith(layouts, used, offered),
                methodRequested: id => terminalSetup.made().openFor(id)
            })
    }

    LazySheet {
        id: layoutPicker
        file: "LayoutPickerSheet.qml"
        on: ({picked: source => inputSources.made().add(source)})
    }

    // Updates' sheets: the release notes and the other updates.
    LazySheet {
        id: updateSheet
        file: "SoftwareUpdateSheet.qml"
        given: ({updates: updateState})
    }

    // Software Update > Log Out…, Restart… (U14): asked first, in the words of the Grassfield menu; then the session ends the way
    // that menu ends it (grassfield-session-end: every application may keep its window to save its work).
    LazySheet {
        id: logOutSheet
        form: Component {
            Sheet {
                title: qsTr("Are you sure you want to quit all apps and log out now?")
                message: qsTr("Open apps will be closed.")
                confirmText: qsTr("Log Out")
                onAccepted: updateState.endSession("logout")
            }
        }
    }

    LazySheet {
        id: restartSheet
        form: Component {
            Sheet {
                title: qsTr("Are you sure you want to restart your computer now?")
                message: qsTr("Open apps will be closed.")
                confirmText: qsTr("Restart")
                onAccepted: updateState.endSession("restart")
            }
        }
    }

    // Update Now's end (U29, owner decision SU-M1): when the run this window watched asks for a restart or a log out, it asks
    // once; Later keeps the pane's row. Nothing restarts by itself.
    LazySheet {
        id: finishSheet
        form: Component {
            Sheet {
                id: finish
                property string action: "restart"
                title: finish.action === "restart" ? qsTr("Restart your computer to finish updating") : qsTr("Log out to finish updating Grassfield")
                message: finish.action === "restart" ? qsTr("The updates are installed. Open apps will be closed when the computer restarts.")
                    : qsTr("The new version of Grassfield starts when you log in again. Open apps will be closed.")
                cancelText: finish.action === "restart" ? qsTr("Restart Later") : qsTr("Log Out Later")
                confirmText: finish.action === "restart" ? qsTr("Restart") : qsTr("Log Out")
                onAccepted: updateState.endSession(finish.action)
            }
        }
    }

    Connections {
        target: updateState
        function onRunFinished(result: string, restart: string): void {
            if (result === "done" && (restart === "restart" || restart === "logout") && !updateState.restartBlocked) {
                finishSheet.made().action = restart;
                finishSheet.made().open();
            }
        }
    }

    // Storage > All Volumes…: a sheet over the whole window.
    LazySheet {
        id: volumesSheet
        file: "VolumesSheet.qml"
        given: ({backend: root.backend})
    }

    // Storage > Trash > Empty…: asked first, in Files' words: what is in it goes for good.
    LazySheet {
        id: emptyTrash
        form: Component {
            Sheet {
                title: qsTr("Empty the Trash?")
                message: qsTr("The items in the Trash are deleted for good. You cannot get them back.")
                confirmText: qsTr("Empty the Trash")
                destructive: true
                onAccepted: root.pageMade("StoragePage.qml")?.emptyTrash()
            }
        }
    }

    // About > Licences….
    LazySheet {
        id: licencesSheet
        file: "LicencesSheet.qml"
        given: ({backend: root.backend})
    }

    // Privacy & Security > What Grassfield Sends and Keeps.
    LazySheet {
        id: privacyNotice
        file: "PrivacyNoticeSheet.qml"
        given: ({backend: root.backend})
    }

    // Login Items > +: a sheet over the whole window; the page writes the choice.
    LazySheet {
        id: appPicker
        file: "AppPickerSheet.qml"
        on: ({chosen: app => root.pageMade("LoginItemsPage.qml")?.add(app)})
    }

    // Date & Time > Set…: a sheet over the whole window; the page sends the answer to timedate1.
    LazySheet {
        id: timeSheet
        file: "SetDateTimeSheet.qml"
        on: ({chosen: wall => root.pageMade("DateTimePage.qml")?.setWallClock(wall)})
    }

    // Menu Bar > Clock Options…: a sheet over the whole window.
    LazySheet {
        id: clockSheet
        file: "ClockOptionsSheet.qml"
        given: ({store: cfg})
    }

    // Search > Delete Search History…: asked first; Search forgets the results picked before now.
    LazySheet {
        id: deleteSearchHistory
        form: Component {
            Sheet {
                title: qsTr("Delete your search history?")
                message: qsTr("Search forgets the results you picked, so it no longer puts them first.")
                confirmText: qsTr("Delete")
                destructive: true
                onAccepted: cfg.set("search.historyResetAt", Date.now())
            }
        }
    }

    // Search > Clear Clipboard History…: asked first (Clear Clipboard History, then Clear). The shell's clipboard
    // history deletes the items not pinned; with "Also delete pinned items" the pinned ones too, from memory and the disk
    // (ADR-0034 §6). SearchPage.clearClipboard writes both keys at once.
    LazySheet {
        id: clearClipboardHistory
        form: Component {
            Sheet {
                id: clearClipboard
                title: qsTr("Clear your clipboard history?")
                message: qsTr("The items you copied are deleted from Search. Pinned items stay unless you delete them too.")
                confirmText: qsTr("Clear")
                destructive: true
                // "Also delete pinned items" (the check box of the body, built at the first opening).
                property bool alsoPinned: false
                onAccepted: root.pageMade("SearchPage.qml")?.clearClipboard(clearClipboard.alsoPinned)

                bodyComponent: Component {
                    CheckBox {
                        id: alsoPinned
                        text: qsTr("Also delete pinned items")
                        onToggled: clearClipboard.alsoPinned = alsoPinned.checked

                        Binding {
                            target: alsoPinned
                            property: "checked"
                            value: clearClipboard.alsoPinned
                        }
                    }
                }
            }
        }
    }

    // Wallpaper > Screen Saver… (ADR-0032); Lock Screen Settings… in its note opens the Lock Screen pane.
    LazySheet {
        id: screenSaverSheet
        file: "ScreenSaverSheet.qml"
        given: ({store: cfg})
        follow: ({hasBattery: () => root.hasBattery})
        on: ({lockScreenRequested: () => {
                screenSaverSheet.sheet.close();
                root.select("lock");
            }})
    }

    // Lock Screen > Show message when locked > Set…
    LazySheet {
        id: lockMessageSheet
        file: "LockMessageSheet.qml"
        given: ({store: cfg})
    }

    // Menu Bar > Battery Options…
    LazySheet {
        id: batteryOptionsSheet
        file: "BatteryOptionsSheet.qml"
        given: ({store: cfg})
    }

    // Desktop & Dock > Screen Corners…
    LazySheet {
        id: screenCornersSheet
        file: "ScreenCornersSheet.qml"
        given: ({store: cfg, backend: root.backend})
    }

    LazySheet {
        id: addAgendaAccount
        file: "AddAgendaAccountSheet.qml"
        given: ({system: sys})
    }

    LazySheet {
        id: removeAgendaAccount
        file: "RemoveAgendaAccountSheet.qml"
        given: ({system: sys})
    }

    // General > Backups (ADR-0104). What the pane last read goes to the sheets.
    function backupsState(): var {
        return root.pageMade("BackupsPage.qml")?.backups ?? null;
    }

    LazySheet {
        id: addBackupPlace
        file: "AddBackupPlaceSheet.qml"
        given: ({system: sys})
        follow: ({hasRclone: () => root.backupsState()?.rclone ?? false})
        // The first place makes the key: its recovery sheet comes next, before any automatic backup (ADR-0104 section 4).
        on: ({added: sheetSaved => {
                if (!sheetSaved)
                    recoverySheet.made().openSheet();
            }, setupRequested: setup => terminalSetup.made().openFor(setup)})
    }

    LazySheet {
        id: recoverySheet
        file: "RecoverySheet.qml"
        given: ({system: sys})
        follow: ({backups: () => root.backupsState()})
    }

    LazySheet {
        id: keepYear
        file: "KeepYearSheet.qml"
        given: ({system: sys})
    }

    LazySheet {
        id: backupPlace
        file: "BackupPlaceSheet.qml"
        follow: ({backups: () => root.backupsState()})
        on: ({removeRequested: place => removeBackupPlace.made().openFor(place)})
    }

    LazySheet {
        id: removeBackupPlace
        file: "RemoveBackupPlaceSheet.qml"
        given: ({system: sys})
    }

    LazySheet {
        id: backupExclusions
        file: "BackupExclusionsSheet.qml"
        given: ({system: sys})
        follow: ({backups: () => root.backupsState()})
    }

    LazySheet {
        id: backupRestore
        file: "BackupRestoreSheet.qml"
        given: ({system: sys})
        follow: ({backups: () => root.backupsState()})
    }

    // The system's snapshots (ADR-0105): the list, then the restart into one, which ends the session as Restart… does.
    LazySheet {
        id: snapshotsSheet
        file: "SnapshotsSheet.qml"
        given: ({system: sys})
        on: ({startRequested: item => startSnapshot.made().openFor(item)})
    }

    LazySheet {
        id: startSnapshot
        file: "StartSnapshotSheet.qml"
        given: ({system: sys})
        on: ({armed: () => updateState.endSession("restart")})
    }

    // A pane's Restore Original Settings…: asked first, and undone from the same place.
    LazySheet {
        id: restoreSheet
        form: Component {
            Sheet {
                id: restoring
                property string pane: ""
                title: restoring.pane === "general" ? qsTr("Restore all the original settings?") : qsTr("Restore the original settings of “%1”?").arg(root.titleOf(restoring.pane))
                message: {
                    const kept = restoring.pane === "general" ? qsTr("The computer’s own settings (network, displays, keyboard, date, accounts), the apps and folders in the Dock, the clipboard history and the screen reader stay as they are.")
                        : restoring.pane === "desktop" ? qsTr("The apps and folders in the Dock stay.") : restoring.pane === "search" ? qsTr("The clipboard history stays as it is.") : "";
                    return [restoring.pane === "general" ? qsTr("What you chose in every pane goes back to how it was at first.") : qsTr("What you chose in this pane goes back to how it was at first."), kept,
                        qsTr("You can undo it at the end of the pane.")].filter(t => t !== "").join(" ");
                }
                confirmText: qsTr("Restore")

                function openFor(pane: string): void {
                    restoring.pane = pane;
                    restoring.open();
                }

                onAccepted: root.restore(restoring.pane)
            }
        }
    }

    // The damaged settings file's Reset Everything….
    LazySheet {
        id: resetSheet
        form: Component {
            Sheet {
                title: qsTr("Reset every setting of Grassfield?")
                message: qsTr("Everything goes back to how it was at first, the apps in the Dock too. The damaged file is kept beside the new one.")
                confirmText: qsTr("Reset Everything")
                destructive: true
                onAccepted: cfg.repair(true)
            }
        }
    }

    // Every sheet of the window, made or not.
    readonly property list<LazySheet> sheets: [batteryInfo, wifiPassword, joinNetwork, networkDetails, forgetNetwork, networkAddress, proxySheet, vpnAccount, vpnRename, vpnRemove, bluetoothDevice, forgetDevice,
        connectDevice, connectApp, connectPair, unpairDevice, connectClipboard, connectPhone, connectAddress,
        displayKeep, displayArrange, inputChange, printerSheet, removePrinter, addPrinter, keyboardShortcuts, shortcutChange, inputSources, layoutPicker,
        volumesSheet, emptyTrash, licencesSheet, privacyNotice, appPicker, timeSheet, clockSheet, deleteSearchHistory, clearClipboardHistory, screenSaverSheet,
        lockMessageSheet, batteryOptionsSheet, powerOptionsSheet, screenCornersSheet, updateSheet, logOutSheet, restartSheet, finishSheet,
        shareNetwork, diskPassword, fingerprintEnroll, deleteFingerprint, terminalSetup, accountSheet, addAccount, accountPassword,
        removeAccount, renameAccount, revokeAdmin, restoreSheet, resetSheet, installFont, allFonts, hotspotSheet,
        addBackupPlace, recoverySheet, keepYear, backupPlace, removeBackupPlace, backupExclusions, backupRestore, snapshotsSheet, startSnapshot,
        addAgendaAccount, removeAgendaAccount]
}
