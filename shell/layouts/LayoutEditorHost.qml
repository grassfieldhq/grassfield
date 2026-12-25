pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.lib
import qs.platform
import qs.services
import "../platform/ScreenChoice.js" as ScreenChoice

// Owns the Layout Editor (LayoutEditor.qml; docs/specs/tiling.md TL37): when it is open, on which display, and the layouts it
// was given. Opened from the layout menu, Settings › Windows and Search (Layouts.editorRequested); its window is built only while
// it is open (LayoutEditorWindow.qml). Save writes the whole list (Settings.setWindowLayouts); the plugin then places the windows
// of a changed layout again. Another full-attention surface or the lock closes it (shell.qml, ExclusiveSurfaces): the working
// copy waits then, and the next opening goes on with it unless the layouts changed meanwhile.
Scope {
    id: root

    property bool open: false
    property string screenName: ""
    // The layout shown first ("" for the first one).
    property string layoutId: ""
    // True while the session lock owns the screen (shell.qml binds it): the editor neither opens nor stays.
    property bool locked: false
    // A working copy with changes, set aside: {session, startedFrom, saved} (`saved`: the layouts it started from), or null.
    property var draft: null

    // Its surfaces, null while it is closed.
    readonly property LayoutEditorWindow window: loader.item as LayoutEditorWindow
    readonly property var screen: Screens.list.find(s => s.name === root.screenName) ?? null
    // The zones the editor offers beside one zone, and the first layout when the person has none: the display's built-in layouts.
    readonly property var templates: (Layouts.catalogue.classes[Compositor.outputClassOf(root.screenName)] || []).map(id => Layouts.builtIn(id))

    onOpenChanged: {
        if (root.open)
            FocusReturn.opened("layouts");
        else
            FocusReturn.closed("layouts", true);
    }
    onLockedChanged: {
        if (root.locked)
            root.hide();
    }

    function show(screenName: string, id: string): void {
        if (SessionState.refuses("layouts") || !Layouts.canEdit)
            return;
        // A security sheet holds the keyboard: nothing takes it over.
        if (SessionState.securityKeyboard)
            return;
        Popups.close();
        root.layoutId = id;
        root.screenName = ScreenChoice.pick("", screenName, Screens.names);
        root.open = root.screenName !== "";
    }

    // Closes it, the changes set aside for the next opening.
    function hide(): void {
        if (!root.open)
            return;
        const editor = root.window ? root.window.editor : null;
        root.draft = editor && editor.changed ? {session: editor.session, startedFrom: editor.startedFrom, saved: JSON.stringify(Settings.windowLayouts)} : null;
        root.open = false;
    }

    // The layouts the editor starts with: the working copy set aside, if the stored layouts are still the ones it started from.
    function begin(editor: LayoutEditor): void {
        const kept = root.draft;
        root.draft = null;
        if (kept !== null && kept.saved === JSON.stringify(Settings.windowLayouts))
            editor.resume(kept.session, kept.startedFrom);
        else
            editor.begin(Settings.windowLayouts, root.layoutId, Layouts.layoutOf(Layouts.activeOn(root.screenName, Layouts.desktopOf(root.screenName))));
    }

    function save(layouts: var): void {
        Settings.setWindowLayouts(layouts);
        root.close();
    }

    // Cancel, or Save done: nothing is kept.
    function close(): void {
        root.draft = null;
        root.open = false;
    }

    // The display went away: its changes wait.
    Connections {
        target: Screens

        function onListChanged(): void {
            if (root.open && ScreenChoice.gone(root.screenName, Screens.names))
                root.hide();
        }
    }

    Connections {
        target: Layouts

        function onEditorRequested(screenName: string, id: string): void {
            root.show(screenName, id);
        }
    }

    // The window stays until the keyboard is given back (KeyboardRelease) and the ground has faded.
    property bool built: false
    Binding {
        target: root
        property: "built"
        value: true
        when: root.open
        restoreMode: Binding.RestoreNone
    }

    LazyLoader {
        id: loader
        active: root.built

        LayoutEditorWindow {
            controller: root
            onGone: root.built = false
        }
    }
}
