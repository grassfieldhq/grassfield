pragma ComponentBehavior: Bound
import QtCore
import QtQuick
import QtQuick.Dialogs
import Grassfield.Ui

// A group that lists folders the person chose, by their name and their icon, with Remove and Add Folder… (Desktop & Dock's folders in
// the Dock). A folder is there once, however its path is written, and the group says so, as it says when the
// list is full (audit 2, A2b-03: raw paths, the same folder twice, a button that did nothing at the twelfth).
SettingsGroup {
    id: root

    // The Settings backend, for the home folder ("~"); null in a test.
    property var backend: null
    // The paths as the setting holds them ("~/Downloads" too), and the most it may hold (SettingsContract's pathList).
    property var folders: []
    property int most: 12
    property string pickerTitle: ""

    // The list after a folder was added or removed.
    signal edited(var list)

    readonly property bool full: root.folders.length >= root.most
    // What the last choice could not do, "" otherwise.
    property string note: ""

    function urlToPath(u: url): string {
        const s = u.toString();
        return s.indexOf("file://") === 0 ? decodeURIComponent(s.substring(7)) : "";
    }

    // One folder, one spelling: "~/Downloads", "/home/ada/Downloads" and "/home/ada/Downloads/" are the same.
    function absolute(path: string): string {
        const home = root.backend !== null ? String(root.backend.homeDir ?? "") : "";
        const whole = String(home !== "" && (path === "~" || path.indexOf("~/") === 0) ? home + path.substring(1) : path);
        return whole.length > 1 ? whole.replace(/\/+$/, "") : whole;
    }

    // The person's standard folders, by the names and the icons Files and the Dock give them (apps/files placesmodel.cpp,
    // shell/dock/Stacks.js).
    readonly property var standardFolders: [
        {where: StandardPaths.HomeLocation, name: qsTr("Home"), icon: "user-home"},
        {where: StandardPaths.DesktopLocation, name: qsTr("Desktop"), icon: "user-desktop"},
        {where: StandardPaths.DocumentsLocation, name: qsTr("Documents"), icon: "folder-documents"},
        {where: StandardPaths.DownloadLocation, name: qsTr("Downloads"), icon: "folder-download"},
        {where: StandardPaths.PicturesLocation, name: qsTr("Pictures"), icon: "folder-pictures"},
        {where: StandardPaths.MusicLocation, name: qsTr("Music"), icon: "folder-music"},
        {where: StandardPaths.MoviesLocation, name: qsTr("Videos"), icon: "folder-videos"}
    ].map(f => Object.assign(f, {path: root.urlToPath(StandardPaths.writableLocation(f.where))}))

    function standardFolder(path: string): var {
        return root.standardFolders.find(f => f.path !== "" && f.path === root.absolute(path)) ?? null;
    }

    function nameOf(path: string): string {
        const full = root.absolute(path);
        return root.standardFolder(path)?.name ?? DisplayName.text(full.substring(full.lastIndexOf("/") + 1) || full);
    }

    // Where a folder lies, when it is not right in the home folder: two folders may have one name.
    function placeOf(path: string): string {
        const full = root.absolute(path);
        const parent = full.substring(0, full.lastIndexOf("/"));
        const home = root.absolute("~");
        return parent === home || full === home ? "" : DisplayName.text(parent.indexOf(home + "/") === 0 ? "~" + parent.substring(home.length) : (parent || "/"));
    }

    function add(path: string): void {
        root.note = "";
        if (path === "" || root.full)
            return;
        if (root.folders.some(f => root.absolute(f) === root.absolute(path)))
            root.note = qsTr("“%1” is already in the list.").arg(root.nameOf(path));
        else
            root.edited(root.folders.concat([path]));
    }

    function remove(path: string): void {
        root.note = "";
        root.edited(root.folders.filter(f => f !== path));
    }

    FolderDialog {
        id: picker
        title: root.pickerTitle
        onAccepted: root.add(root.urlToPath(selectedFolder))
    }

    Repeater {
        model: root.folders

        delegate: SettingsRow {
            id: folderRow
            required property string modelData
            title: root.nameOf(folderRow.modelData)
            subtitle: root.placeOf(folderRow.modelData)
            leadingWidth: Tokens.settingsRowPictureSize
            leading: FolderIcon {
                source: "image://icon/" + (root.standardFolder(folderRow.modelData)?.icon ?? "folder")
                size: Tokens.settingsRowPictureSize
                solidMaterial: true
            }
            Button {
                push: true
                text: qsTr("Remove")
                Accessible.name: qsTr("Remove %1 from the list").arg(folderRow.title)
                onClicked: root.remove(folderRow.modelData)
            }
        }
    }

    SettingsRow {
        title: qsTr("Add a folder")
        subtitle: root.note !== "" ? root.note : root.full ? qsTr("The list holds %1 folders at most. Remove one to add another.").arg(root.most) : ""
        Button {
            enabled: !root.full
            push: true
            text: qsTr("Add Folder…")
            onClicked: picker.open()
        }
    }
}
