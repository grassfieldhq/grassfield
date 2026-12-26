import QtQuick
import Grassfield.Ui
import qs.services

// The pointer's area of an item in a Dock stack's panel (StackPopup.qml): a click opens it (`clicked`), a drag takes the file out to
// any app or folder (cahier des charges R-4.2.7: drag and drop is kept in the Dock; taking the last download is its first use). A
// real drag and drop (wl_data_device) of the file's URI, offered as a copy, a move or a link: the target chooses. The panel covers
// the whole output, so it leaves while the drag runs (Popups.dragOut: nothing drawn, no input, no keyboard) and closes at its end.
MouseArea {
    id: root

    // The item's file: URI.
    property string uri: ""
    // The item's icon, the picture that follows the pointer.
    property Item picture: null

    hoverEnabled: true

    DragHandler {
        id: drag
        target: null
        acceptedButtons: Qt.LeftButton
        dragThreshold: Tokens.desktopIconDragThreshold
        enabled: root.uri !== ""
        onActiveChanged: {
            if (!active) {
                if (!Popups.dragOut)
                    proxy.Drag.active = false;
                return;
            }
            if (!root.picture)
                return;
            root.picture.grabToImage(result => {
                if (!drag.active)
                    return;
                proxy.Drag.imageSource = result.url;
                proxy.Drag.hotSpot = Qt.point(root.picture.width / 2, root.picture.height / 2);
                proxy.Drag.mimeData = {"text/uri-list": root.uri + "\r\n"};
                Popups.dragOut = true;
                proxy.Drag.active = true;
            });
        }
    }

    // The Drag attached object needs an Item; it carries the mime data.
    Item {
        id: proxy
        visible: false
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction | Qt.MoveAction | Qt.LinkAction
        Drag.proposedAction: Qt.CopyAction
        Drag.onDragFinished: Popups.endDragOut()
    }
}
