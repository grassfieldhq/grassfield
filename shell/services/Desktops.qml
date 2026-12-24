pragma Singleton
import QtQuick
import Quickshell
import Grassfield.Ui
import qs.platform
import "../lib/DesktopNames.js" as DesktopNames

// Named desktops (cahier des charges § 6.4, R-4.2.5, R-4.8.5 « Bureaux nommés » / "Named desktops"; ADR-0070): what a desktop is
// called on every surface (the Overview, the menu bar, the Window menu, the layout menu, the Dock's menu), its renaming, and its
// name's life. A desktop is a Hyprland workspace of id > 0, given as {id, number, split, appIds} (Compositor.desktopsOn,
// spacesOn). Its name lives in grassfield.json (`desktops.names`, Settings.desktopNames) and follows its id; it stays until the person
// takes it away (rename, remove), whether the desktop has windows or not: Hyprland keeps a named desktop while it is empty
// (Compositor.keptDesktops), from one session to the next.
Singleton {
    id: root

    // {workspace id: name}, cleaned (DesktopNames.sanitized).
    readonly property var names: Settings.desktopNames

    // A desktop's default label: "Desktop N" by its position on its display (fr « Bureau N »).
    function defaultLabel(desktop: var): string {
        return qsTr("Desktop %1").arg(desktop ? desktop.number : 0);
    }

    // The name of a Split View desktop: its two apps ("%1 and %2"), one app's name alone, else Full Screen.
    function pairLabel(appIds: var): string {
        const names = (appIds || []).map(id => Apps.nameFor(id));
        if (names.length >= 2)
            return qsTr("%1 and %2").arg(names[0]).arg(names[1]);
        return names.length === 1 ? names[0] : qsTr("Full Screen");
    }

    // What a desktop is called: its own name, its default label, or its pair's apps.
    function labelOf(desktop: var): string {
        if (!desktop)
            return "";
        return DesktopNames.label(desktop, root.names, qsTr("Desktop %1"), desktop.split === true ? root.pairLabel(desktop.appIds) : "");
    }

    // Whether the person gave the desktop a name of its own.
    function named(desktop: var): bool {
        return !!desktop && desktop.split !== true && DesktopNames.nameOf(root.names, desktop.id) !== "";
    }

    // Whether a desktop can be renamed (not a Split View desktop).
    function renamable(desktop: var): bool {
        return DesktopNames.renamable(desktop);
    }

    // Renames a desktop to `text` (cleaned; nothing or its default label gives the default back). The file is written only when
    // the names change.
    function rename(desktop: var, text: string): void {
        if (!root.renamable(desktop))
            return;
        const next = DesktopNames.renamed(root.names, desktop.id, text, root.defaultLabel(desktop), Tokens.overviewDesktopNameMax);
        if (JSON.stringify(next) !== JSON.stringify(root.names))
            Settings.setDesktopNames(next);
    }

    // Whether the Overview offers to remove a desktop: a named one with nothing on it, not the one in front (any other empty desktop goes
    // by itself).
    function removable(desktop: var): bool {
        return root.named(desktop) && desktop.active !== true && (desktop.windows || []).length === 0;
    }

    // Removes an empty named desktop: without its name nothing keeps it.
    function remove(desktop: var): void {
        if (!root.removable(desktop))
            return;
        const next = DesktopNames.forgotten(root.names, desktop.id);
        if (next !== root.names)
            Settings.setDesktopNames(next);
    }

    // The label of the desktop the display `screenName` shows ("" when it shows none). Reactive on `revision`
    // (Compositor.topologyRevision) and on the names.
    function shownLabelOn(screenName: string, revision: int): string {
        return root.labelOf(Compositor.shownDesktopOn(screenName, revision));
    }

    Binding {
        target: Compositor
        property: "keptDesktops"
        value: Object.keys(root.names).map(Number)
    }
}
