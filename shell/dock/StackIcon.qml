pragma ComponentBehavior: Bound
import qs.services
import QtQuick
import Quickshell
import Grassfield.Ui
import "DockModel.js" as DockModel
import "Stacks.js" as Stacks

// Icon of one item of a folder stack (docs/specs/dock.md requirement 25): a real preview for pictures (drawn from the
// file, so a picture is known at a glance), otherwise the icon theme's icon of its type in the user's icon mode.
Item {
    id: root

    property string path: ""
    property bool isDir: false
    // What tells one content of the file from another (its time of change): a picture replaced under its name is drawn again.
    property string stamp: ""
    property int size: Tokens.dockStackIconSize

    readonly property string mime: {
        if (root.isDir)
            return "inode/directory";
        const data = Apps.mimeData;
        if (!data || !data.ready)
            return "";
        const types = DockModel.mimeTypesOf(root.path, data);
        return types.length > 0 ? types[0] : "";
    }
    // A picture that cannot be read has the icon of its type.
    readonly property bool preview: !root.isDir && Stacks.hasPreview(root.mime) && ThemeIcons.fileState(root.path) !== "no"
    // The system theme's icon of the type (Qt searches only root-owned directories), else ThemeIcons' private copy of a
    // user icon of the first name, else the generic file icon.
    readonly property string themed: {
        const names = Stacks.iconCandidates(root.mime, root.isDir);
        for (const name of names) {
            if (Quickshell.hasThemeIcon(name))
                return Quickshell.iconPath(name);
        }
        return ThemeIcons.appIcon(names.length > 0 ? names[0] : "", "text-x-generic");
    }

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    Image {
        anchors.fill: parent
        visible: root.preview
        readonly property string content: root.preview ? ThemeIcons.pictureContent(root.path, root.stamp) : ""
        source: root.preview ? ThemeIcons.fileSource(root.path) : ""
        asynchronous: true
        cache: false
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        smooth: true
    }

    TintedIcon {
        anchors.fill: parent
        visible: !root.preview
        size: root.size
        source: root.preview ? "" : root.themed
        asynchronous: true
    }
}
