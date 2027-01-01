pragma ComponentBehavior: Bound
pragma Singleton
import qs.lib
import qs.store
import QtQuick
import Quickshell
import Grassfield.Ui
import "../dock/Geometry.js" as DockGeometry // layering-exception: GF-087

// User configuration facade over SettingsStore (grassfield.json, contract version 1).
// Keys are documented in docs/specs/ui.md.
Singleton {
    id: root

    // GRASSFIELD_CONFIG_HOME wins; otherwise $XDG_CONFIG_HOME/grassfield.
    readonly property string configDir: Mode.configDir

    // Validated by the store (out-of-range or unknown values fall back to the schema defaults).
    readonly property string appearance: store.appearance
    // What the shell renders: "auto" follows the fixed local schedule (AutoAppearance.js, dark 19:00 to 07:00 by default),
    // re-evaluated each minute while it is selected (a timer of the minute, not a poll of any service).
    property date now: new Date()
    readonly property bool dark: AutoAppearance.isDark(store.appearance, now, Tokens.autoAppearanceDarkFromHour, Tokens.autoAppearanceDarkToHour)
    readonly property real transparency: store.transparency
    readonly property string materialProfile: store.materialProfile
    readonly property string mistLevel: store.mistLevel
    readonly property bool materialLowered: store.materialLowered
    readonly property bool reduceTransparency: store.reduceTransparency
    readonly property bool reduceMotion: store.reduceMotion
    readonly property bool increaseContrast: store.increaseContrast
    readonly property real textSize: store.textSize
    readonly property string density: store.density
    readonly property bool zoomOn: store.zoomOn
    readonly property real zoomLevel: store.zoomLevel
    readonly property bool colorFilterOn: store.colorFilterOn
    readonly property string colorFilterKind: store.colorFilterKind
    readonly property real colorFilterStrength: store.colorFilterStrength
    readonly property bool autoRotate: store.autoRotate
    readonly property bool rotationLocked: store.rotationLocked
    readonly property bool reopenApps: store.reopenApps
    readonly property bool onScreenKeyboard: store.onScreenKeyboard
    readonly property bool visualAlert: store.visualAlert
    readonly property bool screenReader: store.screenReader
    readonly property bool showClicks: store.showClicks
    readonly property bool findPointer: store.findPointer
    readonly property var dockPinned: store.dockPinned
    readonly property int dockSize: store.dockSize
    readonly property string dockPosition: store.dockPosition
    // The Dock's form (cahier des charges R-4.2.6): "horizon" (the Horizon line, the default), "shelf" (the Mist shelf) or "open"
    // (Open air, Q-58), applied live; one form for every display (not in dockFor). There is no magnification (R-4.2.1).
    readonly property string dockForm: store.dockForm
    readonly property bool dockAutohide: store.dockAutohide
    readonly property bool dockAllDisplays: store.dockAllDisplays
    // Per-display overrides of size, position and auto-hide (DisplayScope; Settings > Desktop & Dock). The keys above are the
    // "All Displays" values; a display with an entry here reads its own fields over them.
    readonly property var dockOutputs: store.dockOutputs

    // The identity of an output by its name ({name, model, serial}); only the name when the output is not known.
    function displayOf(screenName: string): var {
        return DisplayScope.identity(Screens.list.find(x => x.name === screenName) || {name: screenName});
    }
    // The Dock settings that apply to `display` ({name, model, serial}): size, position, autohide.
    function dockFor(display: var): var {
        return DisplayScope.resolve(SettingsContract.DOCK_SCHEMA, {
            size: dockSize,
            position: dockPosition,
            autohide: dockAutohide
        }, dockOutputs, display);
    }
    // Per-display overrides of the menu bar's auto-hide and background, and of the screen corners (DisplayScope).
    readonly property var menubarOutputs: store.menubarOutputs
    readonly property var hotCornersOutputs: store.hotCornersOutputs
    // The menu bar settings that apply to the display `screenName`: autoHide, showBackground.
    function menubarForScreen(screenName: string): var {
        return DisplayScope.resolve(SettingsContract.MENUBAR_SCHEMA, {autoHide: menubarAutoHide, showBackground: menubarShowBackground}, menubarOutputs, displayOf(screenName));
    }
    // The action of each corner of the display `screenName`: topLeft, topRight, bottomLeft, bottomRight.
    function hotCornersForScreen(screenName: string): var {
        return DisplayScope.resolve(SettingsContract.HOTCORNERS_SCHEMA, {topLeft: hotCornerTopLeft, topRight: hotCornerTopRight, bottomLeft: hotCornerBottomLeft, bottomRight: hotCornerBottomRight}, hotCornersOutputs, displayOf(screenName));
    }
    function dockForScreen(screenName: string): var {
        return dockFor(displayOf(screenName));
    }
    // What the Dock keeps clear on `screenName`'s edge (the desktop icons, widgets, panels), at that display's own size and edge,
    // whether or not it hides; `inset` with `honourAutohide` is what a window may use right now (an auto-hidden Dock keeps nothing).
    function dockFootprintFor(screenName: string, honourAutohide: bool): var {
        const d = dockForScreen(screenName);
        return DockGeometry.footprint(d.position, DockGeometry.metrics(d.size, {
            iconSize: Tokens.dockIconSize,
            padding: Tokens.dockPadding,
            spacing: Tokens.dockSpacing,
            bottomMargin: Tokens.dockBottomMargin,
            separatorHeight: Tokens.dockSeparatorHeight,
            badgeSize: Tokens.dockBadgeSize,
            radiusIcon: Tokens.radiusDockIcon
        }), honourAutohide === true && d.autohide);
    }
    readonly property bool clipboardEnabled: store.clipboardEnabled
    readonly property string clipboardRetention: store.clipboardRetention
    readonly property bool clipboardKeepOnDisk: store.clipboardKeepOnDisk
    readonly property real clipboardClearedAt: store.clipboardClearedAt
    readonly property real clipboardPinnedClearedAt: store.clipboardPinnedClearedAt
    readonly property bool updatesAutomaticCheck: store.updatesAutomaticCheck
    readonly property bool energySlowHiddenApps: store.energySlowHiddenApps
    readonly property string soundAlert: store.soundAlert
    readonly property real soundAlertVolume: store.soundAlertVolume
    readonly property string soundEffectsOutput: store.soundEffectsOutput
    readonly property bool soundUiEffects: store.soundUiEffects
    readonly property bool soundVolumeFeedback: store.soundVolumeFeedback
    readonly property bool soundAbove100: store.soundAbove100
    readonly property bool soundNotifications: store.soundNotifications
    readonly property bool privacyOnlineArtwork: store.privacyOnlineArtwork
    readonly property var dockRecent: store.dockRecent
    readonly property var dockFolders: store.dockFolders
    readonly property var dockStackOptions: store.dockStackOptions
    readonly property bool dockShowRecents: store.dockShowRecents
    readonly property bool dockMinimizeIntoApp: store.dockMinimizeIntoApp
    readonly property bool dockClickMinimizes: store.dockClickMinimizes
    readonly property bool dockAnimateOpening: store.dockAnimateOpening
    readonly property bool dockShowIndicators: store.dockShowIndicators
    // The Dock's lines and window counts tell the windows of the current desktop only (cahier des charges R-4.2.5).
    readonly property bool dockCurrentDesktopOnly: store.dockCurrentDesktopOnly
    readonly property bool dockEndTask: store.dockEndTask
    readonly property string dockEffect: store.dockEffect

    readonly property string accentColor: store.accentColor
    readonly property string accentHighlight: store.accentHighlight
    // Terminal and Developer Apps (ADR-0045 OC-11): read by TerminalTheme.qml.
    readonly property bool terminalMatchAppearance: store.terminalMatchAppearance
    readonly property string terminalLightTheme: store.terminalLightTheme
    readonly property string terminalDarkTheme: store.terminalDarkTheme
    readonly property string terminalTheme: store.terminalTheme
    readonly property string keyboardShortcutStyle: store.keyboardShortcutStyle
    readonly property bool keyboardShowInputMenu: store.keyboardShowInputMenu
    // Dictation (ADR-0045 OC-5): config/hypr/grassfield/bindings.lua reads the file itself; the shell mirrors it like every key.
    readonly property bool keyboardDictation: store.keyboardDictation
    readonly property string regionFormats: store.regionFormats
    readonly property string regionFirstDayOfWeek: store.regionFirstDayOfWeek
    readonly property string iconMode: store.iconMode
    readonly property string iconTint: store.iconTint
    readonly property string folderColor: store.folderColor

    // grassfield.json has been read at least once.
    readonly property bool loaded: store.loaded
    // ... and is valid (false while it is malformed): the pointer theme acts on defaults only then.
    readonly property bool validRead: store.validRead
    // ... and was empty (every key at its default): the clipboard history deletes nothing on it.
    readonly property bool emptyFile: store.emptyFile
    readonly property bool writeBlocked: store.writeBlocked
    readonly property int pointerSize: store.pointerSize
    readonly property string pointerOutlineColor: store.pointerOutlineColor
    readonly property string pointerFillColor: store.pointerFillColor
    readonly property int doubleClickMs: store.doubleClickMs
    readonly property bool openWithOneClick: store.openWithOneClick

    // Wallpaper settings (ADR-0016), complete and valid; see ui/Grassfield/Ui/WallpaperConfig.js.
    readonly property var wallpaper: store.wallpaper

    // Calm (Q-42): the one mode that holds banners and the calls' sounds; its schedule and its allowed apps.
    readonly property bool calmOn: store.calmOn
    readonly property bool calmScheduled: store.calmScheduled
    readonly property int calmFrom: store.calmFrom
    readonly property int calmUntil: store.calmUntil
    readonly property string calmDays: store.calmDays
    readonly property var calmAllowedApps: store.calmAllowedApps
    readonly property bool dayCard: store.dayCard
    readonly property bool dayNotice: store.dayNotice
    readonly property int dayAt: store.dayAt
    readonly property int dayMeetings: store.dayMeetings
    readonly property string profilesActive: store.profilesActive
    readonly property var profilesList: store.profilesList
    readonly property string notificationsPreviews: store.notificationsPreviews
    readonly property var notificationsAppPreviews: store.notificationsAppPreviews
    readonly property var notificationsAppStyles: store.notificationsAppStyles
    readonly property string notificationsHistory: store.notificationsHistory
    readonly property string titlebarDoubleClick: store.titlebarDoubleClick
    readonly property string controlsSide: store.controlsSide
    readonly property bool windowsTilingEdges: store.windowsTilingEdges
    readonly property bool windowsTilingMenuBar: store.windowsTilingMenuBar
    readonly property bool windowsTilingOptionDrag: store.windowsTilingOptionDrag
    readonly property bool windowsTilingJoin: store.windowsTilingJoin
    readonly property bool windowsTilingShiftDrag: store.windowsTilingShiftDrag
    readonly property bool windowsTilingStrip: store.windowsTilingStrip
    readonly property bool windowsTilingMargins: store.windowsTilingMargins
    readonly property bool windowsTilingLayouts: store.windowsTilingLayouts
    readonly property bool windowsTilingSuggestions: store.windowsTilingSuggestions
    readonly property bool windowsTilingGroups: store.windowsTilingGroups
    readonly property bool windowsStages: store.windowsStages
    // Opt-in: the shell builds the compositor extension when none is made for the installed Hyprland (shell.qml).
    readonly property bool windowsRebuildExtension: store.windowsRebuildExtension
    readonly property int lockIdleMinutes: store.lockIdleMinutes
    readonly property int lockDisplayOffBattery: store.lockDisplayOffBattery
    readonly property string lockRequirePasswordAfterDisplayOff: store.lockRequirePasswordAfterDisplayOff
    readonly property int lockDisplayOffPower: store.lockDisplayOffPower
    readonly property bool lockShowUser: store.lockShowUser
    readonly property bool lockShowMessage: store.lockShowMessage
    readonly property string lockMessage: store.lockMessage
    readonly property bool energyPreventSleep: store.energyPreventSleep
    readonly property int energyBatterySleepMinutes: store.energyBatterySleepMinutes
    // Closing the lid, by power source: "sleep" or "stay" (LidChoice).
    readonly property string energyLidOnBattery: store.energyLidOnBattery
    readonly property string energyLidOnPower: store.energyLidOnPower
    readonly property bool searchShowApps: store.searchShowApps
    readonly property bool searchShowDocuments: store.searchShowDocuments
    readonly property bool searchShowRecents: store.searchShowRecents
    readonly property bool searchShowCalculator: store.searchShowCalculator
    readonly property bool searchShowConversions: store.searchShowConversions
    readonly property bool searchShowSettings: store.searchShowSettings
    readonly property bool searchShowCommands: store.searchShowCommands
    readonly property real searchHistoryResetAt: store.searchHistoryResetAt
    readonly property bool searchShowScripts: store.searchShowScripts
    readonly property var searchScriptFolders: store.searchScriptFolders
    readonly property bool searchLocalModelEnabled: store.searchLocalModelEnabled
    readonly property string searchLocalModelModel: store.searchLocalModelModel
    readonly property string joseAnswersWith: store.joseAnswersWith
    readonly property string joseScarf: store.joseScarf
    // She comes beside a selected text (ADR-0127 D-7).
    readonly property bool joseAtText: store.joseAtText
    readonly property bool joseReadAloud: store.joseReadAloud
    readonly property bool joseLooksInMemos: store.joseLooksInMemos
    readonly property bool joseLooksInMessages: store.joseLooksInMessages
    readonly property bool joseLooksInNotifications: store.joseLooksInNotifications
    readonly property bool agentsEnabled: store.agentsEnabled
    readonly property int screenSaverIdleMinutes: store.screenSaverIdleMinutes
    readonly property string screenSaverKind: store.screenSaverKind
    readonly property string screenSaverFolder: store.screenSaverFolder
    // The capture toolbar's mode and Options menu (ADR-0045 OC-1); the toolbar writes them through setCaptureOption.
    readonly property string captureMode: store.captureMode
    // Save to: the Screenshots folder (Videos for a recording) unless another place was chosen (SettingsStore.captureLocation).
    readonly property string captureLocation: store.captureLocation
    readonly property string captureFolder: store.captureFolder
    readonly property string captureTimer: store.captureTimer
    readonly property string captureMicrophone: store.captureMicrophone
    readonly property bool captureShowPointer: store.captureShowPointer
    readonly property string captureLastSelection: store.captureLastSelection
    readonly property bool captureRememberSelection: store.captureRememberSelection
    readonly property bool captureShowThumbnail: store.captureShowThumbnail
    readonly property int captureThumbnailSeconds: store.captureThumbnailSeconds
    readonly property string captureThumbnailSide: store.captureThumbnailSide
    readonly property bool captureFreeze: store.captureFreeze
    readonly property string captureColorFormat: store.captureColorFormat
    readonly property bool captureHideDesktopIcons: store.captureHideDesktopIcons
    readonly property bool captureRecordCalm: store.captureRecordCalm
    readonly property bool captureShowClicks: store.captureShowClicks


    readonly property bool desktopShowIcons: store.desktopShowIcons
    readonly property string desktopIconSize: store.desktopIconSize
    readonly property string desktopSortBy: store.desktopSortBy
    readonly property bool desktopShowVolumes: store.desktopShowVolumes
    readonly property bool desktopGroupKinds: store.desktopGroupKinds
    // Named desktops (cahier des charges § 6.4; ADR-0070): {workspace id: name}. Read and written through the Desktops service.
    readonly property var desktopNames: store.desktopNames
    readonly property var windowLayouts: store.windowLayouts
    readonly property var windowSets: store.windowSets
    readonly property bool windowsGroupsAuto: store.windowsGroupsAuto
    readonly property var windowsGroupsApps: store.windowsGroupsApps
    readonly property var activeLayoutsDisplays: store.activeLayoutsDisplays
    readonly property var activeLayoutsDesktops: store.activeLayoutsDesktops
    // The remembered choices of the main display (ui/Grassfield/Ui/DisplayRole.js); services/MainDisplay.qml resolves them.
    readonly property var displaysMain: store.displaysMain
    readonly property bool menubarShowBackground: store.menubarShowBackground
    readonly property string menubarAutoHide: store.menubarAutoHide
    readonly property bool menubarShowNowPlaying: store.menubarShowNowPlaying
    readonly property bool menubarShowAgentUsage: store.menubarShowAgentUsage
    readonly property bool menubarShowSearch: store.menubarShowSearch
    readonly property bool menubarShowWifi: store.menubarShowWifi
    readonly property bool menubarShowSound: store.menubarShowSound
    readonly property bool menubarShowBattery: store.menubarShowBattery
    readonly property bool menubarShowBatteryPercentage: store.menubarShowBatteryPercentage
    readonly property bool menubarShowCalm: store.menubarShowCalm
    readonly property bool menubarShowScreenCapture: store.menubarShowScreenCapture
    readonly property bool menubarShowWorldClock: store.menubarShowWorldClock
    readonly property bool menubarShowJose: store.menubarShowJose
    readonly property var menubarWorldClockZones: store.menubarWorldClockZones
    readonly property bool menubarShowSystemStats: store.menubarShowSystemStats
    readonly property bool menubarShowDesktop: store.menubarShowDesktop
    readonly property string menubarClockDate: store.menubarClockDate
    readonly property bool menubarClockShowAmPm: store.menubarClockShowAmPm
    readonly property bool menubarClockFlashSeparators: store.menubarClockFlashSeparators
    readonly property bool menubarShowTrayItems: store.menubarShowTrayItems
    readonly property int menubarRecentItems: store.menubarRecentItems
    readonly property bool menubarClockShowDayOfWeek: store.menubarClockShowDayOfWeek
    readonly property string menubarClockHours: store.menubarClockHours
    readonly property bool menubarClockShowSeconds: store.menubarClockShowSeconds
    readonly property string hotCornerTopLeft: store.hotCornerTopLeft
    readonly property string hotCornerTopRight: store.hotCornerTopRight
    readonly property string hotCornerBottomLeft: store.hotCornerBottomLeft
    readonly property string hotCornerBottomRight: store.hotCornerBottomRight

    function setHotCorner(corner: string, action: string): void {
        store.setHotCorner(corner, action);
    }

    function setStagesEnabled(value: bool): void {
        store.setStagesEnabled(value);
    }

    function setClipboardEnabled(value: bool): void {
        store.setClipboardEnabled(value);
    }

    function setDesktopShowIcons(value: bool): void {
        store.setDesktopShowIcons(value);
    }

    function setDesktopIconSize(value: string): void {
        store.setDesktopIconSize(value);
    }

    function setDesktopSortBy(value: string): void {
        store.setDesktopSortBy(value);
    }

    function setDesktopGroupKinds(value: bool): void {
        store.setDesktopGroupKinds(value);
    }

    function setMenubarShowBackground(value: bool): void {
        store.setMenubarShowBackground(value);
    }

    function setMenubarAutoHide(value: string): void {
        store.setMenubarAutoHide(value);
    }

    function setAppearance(value: string): void {
        store.setAppearance(value);
    }

    function setJoseScarf(value: string): void {
        store.setJoseScarf(value);
    }

    function setTransparency(value: real): void {
        store.setTransparency(value);
    }

    function setReduceTransparency(value: bool): void {
        store.setReduceTransparency(value);
    }

    function setReduceMotion(value: bool): void {
        store.setReduceMotion(value);
    }

    function applyDrawing(changes: var): void {
        store.applyDrawing(changes);
    }

    function setWallpaperPicture(path: string, screen: var): void {
        store.setWallpaperPicture(path, screen);
    }

    function setScreenReader(value: bool): void {
        store.setScreenReader(value);
    }

    function setIncreaseContrast(value: bool): void {
        store.setIncreaseContrast(value);
    }

    function setZoom(value: bool): void {
        store.setZoom(value);
    }

    function setOnScreenKeyboard(value: bool): void {
        store.setOnScreenKeyboard(value);
    }

    function setRotationLocked(value: bool): void {
        store.setRotationLocked(value);
    }

    function setColorFilter(value: bool): void {
        store.setColorFilter(value);
    }

    function setShowClicks(value: bool): void {
        store.setShowClicks(value);

    }

    function setZoomLevel(value: real): void {
        store.setZoomLevel(value);
    }

    function setTextSize(value: real): void {
        store.setTextSize(value);
    }

    function setDensity(value: string): void {
        store.setDensity(value);
    }

    function setDockAutohide(value: bool): void {
        store.setDockAutohide(value);
    }

    function setDockSize(value: real): void {
        store.setDockSize(value);
    }

    function setDockPosition(value: string): void {
        store.setDockPosition(value);
    }

    // "horizon", "shelf" or "open"; another value is the default form.
    function setDockForm(value: string): void {
        store.setDockForm(value);
    }

    // A Dock setting changed on the Dock of `screenName` (a size drag, the auto-hide shortcut): it is written where the display
    // reads that field from, its own override when it has one, else the All Displays value. `fields` is {size, position,
    // autohide}, any of them; another field is ignored.
    function setDockOn(screenName: string, fields: var): void {
        const display = displayOf(screenName);
        const own = {};
        const shared = {};
        for (const key of Object.keys(fields)) {
            if (DisplayScope.overridden(SettingsContract.DOCK_SCHEMA, dockOutputs, display, key))
                own[key] = fields[key];
            else
                shared[key] = fields[key];
        }
        if (Object.keys(own).length > 0)
            store.setDockOutputs(DisplayScope.withOverride(SettingsContract.DOCK_SCHEMA, dockOutputs, display, own));
        if ("size" in shared)
            setDockSize(shared.size);
        if ("position" in shared)
            setDockPosition(shared.position);
        if ("autohide" in shared)
            setDockAutohide(shared.autohide);
    }

    function setDockPinned(list: var): void {
        store.setDockPinned(list);
    }

    function setMenubarShowWorldClock(on: bool): void {
        store.setMenubarShowWorldClock(on);
    }

    function setMenubarWorldClockZones(list: var): void {
        store.setMenubarWorldClockZones(list);
    }

    function setDockRecent(list: var): void {
        store.setDockRecent(list);
    }

    function setDockFolders(list: var): void {
        store.setDockFolders(list);
    }

    function setDesktopNames(names: var): void {
        store.setDesktopNames(names);
    }

    function setWindowLayouts(layouts: var): void {
        store.setWindowLayouts(layouts);
    }

    function setWindowSets(sets: var): void {
        store.setWindowSets(sets);
    }

    function setActiveLayoutsDisplays(displays: var): void {
        store.setActiveLayoutsDisplays(displays);
    }

    function setActiveLayoutsDesktops(desktops: var): void {
        store.setActiveLayoutsDesktops(desktops);
    }

    function setDockStackOptions(options: var): void {
        store.setDockStackOptions(options);
    }

    function setIconMode(value: string): void {
        store.setIconMode(value);
    }

    function setIconTint(value: string): void {
        store.setIconTint(value);
    }

    function setFolderColor(value: string): void {
        store.setFolderColor(value);
    }

    function setWallpaperChoice(choice: var): void {
        store.setWallpaperChoice(choice);
    }

    function setProfilesActive(id: string): void {
        store.setProfilesActive(id);
    }

    function setWindowsGroupsAuto(value: bool): void {
        store.setWindowsGroupsAuto(value);
    }

    function setCalmOn(value: bool): void {
        store.setCalmOn(value);
    }

    function setNotificationsAppPreview(app: string, value: string): void {
        store.setNotificationsAppPreview(app, value);
    }

    function setNotificationsPreviews(value: string): void {
        store.setNotificationsPreviews(value);
    }

    // key: any capture.* key the toolbar writes: mode, location, timer, microphone, showPointer, lastSelection, rememberSelection, showThumbnail, hideDesktopIcons, recordCalm; an invalid value is refused.
    function setCaptureOption(key: string, value: var): void {
        store.setCaptureOption(key, value);
    }

    // On the wall clock's minute (UI audit of 2026-12-12, M2): the interval is what is left of the minute after each reading,
    // so the shell and every app with "auto" change appearance in the same second.
    Timer {
        interval: AutoAppearance.msToNextMinute(root.now)
        repeat: true
        running: store.appearance === "auto"
        triggeredOnStart: true
        onTriggered: root.now = new Date()
    }

    SettingsStore {
        id: store
        configDir: root.configDir
        keepDir: Mode.stateDir
    }
}
