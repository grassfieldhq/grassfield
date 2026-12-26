pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Grassfield.Ui
import qs.lib

// The keys of the session as the person has them (cahier des charges R-6.14.11; Chords.js): the shortcuts of bindings.lua, system.lua and
// forwarding.lua, and shortcuts.lua next to grassfield.json, which Settings writes (its ShortcutTable is this one's twin). The menus name
// the person's own keys with it. Hyprland reads the same file as data (config/hypr/grassfield/shortcuts.lua); this one only shows.
Singleton {
    id: root

    readonly property string hyprDir: Mode.dev ? Quickshell.shellDir + "/../config/hypr/grassfield" : "/usr/share/grassfield/hypr/grassfield"
    // The person's file: {id: chord}; {} without one, or when it is not what Settings writes (the session then ignores it whole too).
    property var chords: ({})
    // The Lua files are read when the person has a chord of their own: without one, the menus know the defaults.
    readonly property var list: Object.keys(root.chords).length > 0 ? root.table() : []
    readonly property var accepted: Chords.resolve(root.list, root.chords)

    function table(): var {
        return Chords.table(bindings.text() + "\n" + system.text(), forwarding.text());
    }

    // The person's own keys for these shortcuts, by the names the caller gives them ({name: id}): {name: "Super+J"}, without the ones that
    // have their defaults.
    function own(ids: var): var {
        const out = {};
        for (const name in ids) {
            if (root.accepted[ids[name]] !== undefined)
                out[name] = Chords.text(root.accepted[ids[name]], k => qsTranslate("Bindings", k));
        }
        return out;
    }

    FileView {
        id: bindings
        path: root.hyprDir + "/bindings.lua"
        preload: false
        blockLoading: true
    }

    FileView {
        id: system
        path: root.hyprDir + "/system.lua"
        preload: false
        blockLoading: true
    }

    FileView {
        id: forwarding
        path: root.hyprDir + "/forwarding.lua"
        preload: false
        blockLoading: true
    }

    FileView {
        path: Mode.configDir + "/shortcuts.lua"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.chords = Chords.readFile(text()) || {}
        onLoadFailed: root.chords = {}
    }
}
