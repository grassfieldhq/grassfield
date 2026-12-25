import QtQuick
import Grassfield.Ui

// Convert or Resize… (docs/specs/files.md "Quick actions"): copies of pictures in another format or smaller, beside the originals. What
// was chosen stays for the next time in this window.
Sheet {
    id: root
    required property var app
    property var urls: []
    property var folder: null

    // `folder`: the listing that selects the copies. The keyboard is on the sheet itself: Return creates them, Tab goes to the choices.
    function ask(urls: var, folder: var, back: Item): void {
        if (urls.length === 0)
            return;
        root.urls = urls;
        root.folder = folder;
        root.focusBack = back;
        root.open();
    }

    function nameOf(url: url): string {
        return DisplayName.text(decodeURIComponent(String(url).substring(String(url).lastIndexOf("/") + 1)));
    }

    title: root.urls.length === 1 ? qsTr("Convert or Resize “%1”").arg(root.nameOf(root.urls[0])) : qsTr("Convert or Resize %n Pictures", "", root.urls.length)
    message: qsTr("The originals stay as they are. The copies don’t say where or when a photo was taken.")
    confirmText: root.urls.length === 1 ? qsTr("Create Copy") : qsTr("Create Copies")
    confirmHandler: () => {
        root.app.copyPictures(root.urls, format.value, parseInt(size.value), root.folder);
        return "";
    }

    Column {
        spacing: Tokens.spacingSm

        Row {
            spacing: Tokens.spacingSm
            ComboBox {
                id: format
                objectName: "copyFormat"
                accessibleName: qsTr("Format")
                model: [{id: "jpeg", text: qsTr("JPEG")}, {id: "png", text: qsTr("PNG")}, {id: "webp", text: qsTr("WebP")}]
                value: "jpeg"
                onPicked: id => format.value = id
            }
            ComboBox {
                id: size
                objectName: "copySize"
                accessibleName: qsTr("Size")
                model: [
                    {id: "0", text: qsTr("Same Size")},
                    {id: "2560", text: qsTr("Large (%1 px)").arg(2560)},
                    {id: "1600", text: qsTr("Medium (%1 px)").arg(1600)},
                    {id: "800", text: qsTr("Small (%1 px)").arg(800)}
                ]
                value: "0"
                onPicked: id => size.value = id
            }
        }

        ElidedText {
            objectName: "copyExample"
            textFormat: Text.PlainText
            width: Tokens.filesGoPanelWidth - 2 * Tokens.spacingLg
            elide: Text.ElideMiddle
            text: root.shown && root.urls.length > 0 ? qsTr("Example: %1").arg(DisplayName.text(root.app.pictureCopyName(root.urls[0], format.value))) : ""
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
        }
    }
}
