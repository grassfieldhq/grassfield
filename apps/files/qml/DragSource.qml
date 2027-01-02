pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "IconSource.js" as IconSource

// The drag of a view's selection, one form for the four views (icons, list, columns, gallery): the picture of the item held,
// at the icon view's size, and the number of items it carries when there are several (R-6.13.8), in the Dock's counter form
// (docs/design-system.md section 12.19). The system drag starts when Drag.active turns true and runs a nested event loop.
Item {
    id: root

    required property var tab
    // The drag runs: from start() until the platform is done with it.
    property bool running: false
    // The item held and the number of items it takes along (prepare()).
    property var held: null
    property int count: 0
    // The picture drawn for them, "" until it is.
    property url picture

    // The drag has ended and the tab knows.
    signal ended

    visible: false
    width: Tokens.filesIconSize + 2 * Tokens.filesDragCountOverhang
    height: width

    Drag.dragType: Drag.Automatic
    // A copy alone is offered: what becomes of the files is the target's to do, and Files' own folders move, copy or alias them by the keys held
    // and the disk (FilesApp.drop), whatever was proposed. With a move offered too, Hyprland proposes the move to every target and does not hear
    // the one that asks for a copy (wl_data_offer.set_actions, 0.57.2): an app that only takes copies (a mail, a chat) refused the file.
    Drag.supportedActions: Qt.CopyAction
    Drag.proposedAction: Qt.CopyAction
    // Held at the middle of the item's picture.
    Drag.hotSpot.x: root.width / 2
    Drag.hotSpot.y: root.height / 2
    Drag.onDragFinished: dropAction => {
        root.Drag.active = false;
        root.running = false;
        root.tab.dragFinished(dropAction);
        root.ended();
    }

    // At the press, once the selection has followed it: the picture is drawn while the pointer covers the drag's threshold
    // (grabToImage answers at the next frame). `item` is the pressed cell (iconName, isDir, folderColor, folderGlyph,
    // thumbnail, emblem).
    function prepare(model: var, item: var): void {
        root.picture = "";
        // Made afresh: the scene graph leaves the changes of an item that is never shown aside, so a counter that appears in a
        // picture already drawn once would be missing from the next one.
        board.active = false;
        root.count = model.selectedCount;
        root.held = {
            iconName: item.iconName,
            isDir: item.isDir === true,
            folderColor: item.folderColor || "",
            folderGlyph: item.folderGlyph || "",
            thumbnail: item.thumbnail || "",
            emblem: item.emblem || ""
        };
        board.active = true;
        const held = root.held;
        Qt.callLater(() => {
            if (root.held === held)
                board.grabToImage(result => {
                    if (root.held === held)
                        root.picture = result.url;
                });
        });
    }

    // The drag of `model`'s selection. A drag that starts before its picture is ready goes with the item's own icon.
    function start(model: var): void {
        root.Drag.mimeData = root.tab.app.dragData(model.selectedUrls());
        // The picture is drawn at its size. The last one goes first: Qt asks for the next at the size of the one it holds, which a
        // grabbed image refuses (with a warning).
        root.Drag.imageSource = "";
        root.Drag.imageSource = String(root.picture) !== "" ? root.picture : root.held ? IconSource.url(root.held.iconName) : "";
        root.running = true;
        root.tab.dragStarted();
        root.Drag.active = true;
    }

    // What the picture is drawn from.
    Loader {
        id: board
        anchors.fill: parent
        active: false
        sourceComponent: Item {
            FileIcon {
                id: icon
                anchors.centerIn: parent
                size: Tokens.filesIconSize
                iconName: root.held.iconName
                isDir: root.held.isDir
                folderColor: root.held.folderColor
                folderGlyph: root.held.folderGlyph
                thumbnail: root.held.thumbnail
                emblem: root.held.emblem
            }

            Rectangle {
                objectName: "dragCount"
                visible: root.count > 1
                anchors.right: parent.right
                anchors.top: parent.top
                height: Tokens.filesDragCountSize
                width: Math.max(height, number.implicitWidth + Tokens.spacingSm)
                radius: height / 2
                color: Appearance.colors.accent

                Text {
                    id: number
                    objectName: "dragCountText"
                    textFormat: Text.PlainText
                    anchors.centerIn: parent
                    text: root.count.toLocaleString(Qt.locale(), "f", 0)
                    font.features: ({"tnum": 1})
                    color: Appearance.colors.accentText
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                    font.weight: Tokens.typographyTitleWeight
                }
            }
        }
    }
}
