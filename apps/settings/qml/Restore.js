.pragma library
.import Grassfield.Ui as Tree

// Back to the original settings (audit 2, A2b-29): the keys of grassfield.json each pane sets, whose original values are the schema's
// defaults (SettingsContract.DEFAULTS). A pane that is not here sets nothing in that file: the network, the displays, the keyboard's
// layouts, the date and the accounts are the computer's, and Grassfield does not know what they were at first.
//
// Never here: what the person put there rather than set (the apps and the folders in the Dock), and the clipboard history's switches,
// because turning them back off deletes what was copied, which no undo brings back; and the screen reader, without which who needs it
// could not find Undo.
var PANES = {
    appearance: ["appearance", "material.level", "material.transparency", "material.profile", "density", "accent.color", "accent.highlight", "icons.mode",
                 "icons.tint", "icons.folderColor", "terminal.matchAppearance", "terminal.lightTheme", "terminal.darkTheme"],
    wallpaper: ["wallpaper.source", "wallpaper.path", "wallpaper.color", "wallpaper.fit", "wallpaper.interval", "wallpaper.shuffle", "wallpaper.artwork",
                "wallpaper.artworkVariant", "wallpaper.moving", "wallpaper.videoOnBattery", "wallpaper.outputs", "screensaver.kind", "screensaver.idleMinutes",
                "screensaver.folder"],
    desktop: ["dock.form", "dock.size", "dock.position", "dock.autohide", "dock.outputs", "dock.minimizeIntoApp", "dock.allDisplays", "dock.clickMinimizes",
              "dock.animateOpening", "dock.showIndicators", "dock.currentDesktopOnly", "dock.showRecents", "dock.endTask", "desktop.showIcons", "hotCorners.topLeft",
              "hotCorners.topRight", "hotCorners.bottomLeft", "hotCorners.bottomRight", "hotCorners.outputs"],
    windows: ["windows.dockEffect", "windows.titlebarDoubleClick", "windows.controlsSide", "windows.tilingEdges", "windows.tilingMenuBar", "windows.tilingOptionDrag",
              "windows.tilingMargins", "windows.tilingLayouts", "windows.tilingSuggestions", "windows.tilingGroups", "windows.stages", "windows.rebuildExtension", "windows.groups.auto", "windows.groups.apps"],
    menubar: ["menubar.showBackground", "menubar.autoHide", "menubar.showNowPlaying", "menubar.showSearch", "menubar.showWifi", "menubar.showSound", "menubar.showBattery",
              "menubar.showBatteryPercentage", "menubar.showCalm", "menubar.showScreenCapture", "menubar.showAgentUsage", "menubar.showSystemStats", "menubar.showWorldClock", "menubar.showJose", "menubar.showDesktop", "menubar.showTrayItems", "menubar.recentItems",
              "menubar.clockDate", "menubar.clockShowDayOfWeek", "menubar.clockHours", "menubar.clockShowAmPm", "menubar.clockFlashSeparators", "menubar.clockShowSeconds",
              "menubar.outputs"],
    search: ["search.showApps", "search.showDocuments", "search.showRecents", "search.showCalculator", "search.showConversions", "search.showSettings", "search.showCommands",
             "search.localModel.enabled", "search.localModel.model", "search.askServices.claude", "search.askServices.codex", "jose.readAloud",
             "jose.looksIn.memos", "jose.looksIn.messages", "jose.looksIn.notifications"],
    notifications: ["notifications.previews", "notifications.history", "notifications.appStyles", "notifications.appPreviews",
                    "day.card", "day.notice", "day.at", "day.meetings"],
    calm: ["calm.on", "calm.scheduled", "calm.from", "calm.until", "calm.days", "calm.allowedApps"],
    profiles: ["profiles.active", "profiles.list"],
    lock: ["lock.idleMinutes", "lock.displayOffBattery", "lock.displayOffPower", "lock.requirePasswordAfterDisplayOff", "lock.showUser", "lock.showMessage", "lock.message"],
    sound: ["sound.alert", "sound.alertVolume", "sound.effectsOutput", "sound.uiEffects", "sound.volumeFeedback", "sound.notifications"],
    battery: ["energy.lidOnBattery", "energy.lidOnPower", "energy.preventSleep", "energy.batterySleepMinutes", "energy.slowHiddenApps"],
    energy: ["energy.preventSleep"],
    language: ["region.formats", "region.firstDayOfWeek", "preview.textInImages"],
    displays: ["displays.autoRotate", "displays.rotationLocked"],
    login: ["session.reopenApps"],
    privacy: ["privacy.onlineArtwork"],
    "privacy-agents": ["agents.enabled"],
    "accessibility-display": ["accessibility.increaseContrast", "accessibility.reduceTransparency", "accessibility.textSize", "accessibility.colorFilter",
                              "accessibility.colorFilterKind", "accessibility.colorFilterStrength", "pointer.size", "pointer.outlineColor",
                              "pointer.fillColor"],
    "accessibility-zoom": ["accessibility.zoom", "accessibility.zoomLevel"],
    "accessibility-keyboard": ["accessibility.onScreenKeyboard"],
    "accessibility-motion": ["accessibility.reduceMotion"],
    "accessibility-alerts": ["accessibility.visualAlert"]
};

// General brings every pane's back at once.
function keysOf(pane) {
    if (pane !== "general")
        return PANES[pane] || [];
    const all = [];
    for (const id of Object.keys(PANES)) {
        for (const key of PANES[id]) {
            if (all.indexOf(key) < 0)
                all.push(key);
        }
    }
    return all;
}

// The keys of a pane that are not as they were at first. `value(key)`: what the setting reads now.
function changed(pane, value) {
    return keysOf(pane).filter(key => JSON.stringify(value(key)) !== JSON.stringify(Tree.SettingsContract.DEFAULTS[key]));
}

// {key: its original value} for the keys given.
function originals(keys) {
    const out = {};
    for (const key of keys)
        out[key] = JSON.parse(JSON.stringify(Tree.SettingsContract.DEFAULTS[key]));
    return out;
}
