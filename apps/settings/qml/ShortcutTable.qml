import QtQuick
import Grassfield.Ui

// The shortcuts of the session and the person's own chords (cahier des charges R-6.14.11, ADR-0079 section 6; docs/specs/settings.md
// "Shortcuts"): the lines of bindings.lua, system.lua and forwarding.lua (Chords.js), and shortcuts.lua next to grassfield.json, the
// Grassfield-owned file this is the one writer of. The session reads it as data (config/hypr/grassfield/shortcuts.lua) when the shell
// sees it change (shell/platform/SessionConfig.qml), so a change applies at once. Whoever shows shortcuts has one, reads it when
// it appears (reload) and follows the file from then on.
QtObject {
    id: root

    required property var backend

    readonly property string path: root.backend ? root.backend.configFile.replace(/[^/]*$/, "shortcuts.lua") : ""
    // Chords.table: every shortcut, in the files' order; empty when bindings.lua cannot be read.
    property var list: []
    // The person's file: {id: chord}. `broken`: it is there but is not what Settings writes, so the session ignores it whole.
    property var chords: ({})
    property bool broken: false
    // The chords that hold (Chords.resolve): a later version of Grassfield may have taken one.
    readonly property var accepted: Chords.resolve(root.list, root.chords)
    readonly property bool changed: Object.keys(root.chords).length > 0

    function read(path: string): string {
        const file = root.backend.readText(path);
        return file.ok ? file.text : "";
    }

    function reload(): void {
        const near = name => root.read(root.backend.bindingsFile.replace(/bindings\.lua$/, name));
        root.list = Chords.table(near("bindings.lua") + "\n" + near("system.lua"), near("forwarding.lua"));
        root.readOwn();
        root.backend.watch(root.path);
    }

    function readOwn(): void {
        const file = root.backend.readText(root.path);
        const own = file.ok ? Chords.readFile(file.text) : {};
        root.broken = own === null || (file.exists === true && !file.ok);
        root.chords = own || {};
    }

    function shortcut(id: string): var {
        return root.list.find(s => s.id === id) || null;
    }

    function chordText(keys: string): string {
        return MenuShortcut.label(Chords.text(keys, k => qsTranslate("Bindings", k)), Appearance.shortcutStyle);
    }

    // The keys a shortcut answers now, one text each, as the menus write them.
    function texts(id: string): var {
        const s = root.shortcut(id);
        return s ? Chords.texts(s, root.accepted, k => qsTranslate("Bindings", k)).map(t => MenuShortcut.label(t, Appearance.shortcutStyle)) : [];
    }

    function name(description: string): string {
        return qsTranslate("Bindings", Chords.uiName(description));
    }

    // Omarchy's own bindings, read as text when a chord is proposed: none is active in this session, but the person has them in the
    // other one (the files of Omarchy 4.0 and 4.5).
    function omarchyKeys(): var {
        return Chords.foreign(["applications", "clipboard", "media", "tiling", "utilities", "dictation", "voxtype", "input-method", "jis"]
            .map(n => root.read("/usr/share/omarchy/default/hypr/bindings/" + n + ".lua")).join("\n"));
    }

    function save(next: var): string {
        const failure = root.backend.writeText(root.path, Chords.writeFile(next));
        if (failure !== "")
            return qsTr("The change could not be saved: %1.").arg(failure.replace(/[.\s]+$/, ""));
        root.chords = next;
        root.broken = false;
        return "";
    }

    // Gives a shortcut a chord: "" once it is written, else why not, in words. `code`: the keycode pressed (0 when unknown).
    function set(id: string, chord: string, code: int): string {
        const own = Chords.foreign(root.read(root.backend.homeDir + "/.config/grassfield/hypr/user.lua"));
        const no = Chords.conflict(root.list, root.chords, id, chord, code, own, root.omarchyKeys());
        if (no === null)
            return root.save(Chords.withChord(root.list, root.chords, id, chord));
        const keys = root.chordText(chord);
        switch (no.why) {
        case "modifier":
            return qsTr("Add Super, Ctrl or Alt to %1.").arg(keys);
        case "apps":
            return qsTr("%1 belongs to the apps. Add Super or Alt.").arg(keys);
        case "console":
            return qsTr("%1 opens a console. Choose other keys.").arg(keys);
        case "same":
            return qsTr("This shortcut already has %1.").arg(keys);
        case "shortcut":
            return qsTr("%1 is used by “%2”.").arg(keys).arg(root.name(no.description));
        case "own":
            return qsTr("%1 is used by your own additions to the session.").arg(keys);
        case "omarchy":
            return no.description !== "" ? qsTr("%1 is used by Omarchy for “%2”.").arg(keys).arg(no.description) : qsTr("%1 is used by Omarchy.").arg(keys);
        }
        return qsTr("A shortcut can’t use this key.");
    }

    // Back to the shortcut's own keys: "" once written, else why not (another shortcut took them meanwhile).
    function reset(id: string): string {
        const by = Chords.defaultTakenBy(root.list, root.chords, id);
        if (by !== "")
            return qsTr("“%1” uses these keys now. Change it first.").arg(root.name(by));
        const next = Object.assign({}, root.chords);
        delete next[id];
        return root.save(next);
    }

    function resetAll(): string {
        return root.save({});
    }

    readonly property Connections ownFile: Connections {
        target: root.backend

        function onFileChanged(path: string): void {
            if (path === root.path)
                root.readOwn();
        }
    }
}
