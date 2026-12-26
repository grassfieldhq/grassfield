pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The tooltip of a small sign or control: over the window's content, under what it explains and inside the window, as a cut name's
// (ElidedText). It exists only while wanted.
Item {
    id: root

    required property Item sign
    required property string text
    // The pointer is on the sign.
    required property bool wanted
    property string tipName: "signTip"

    Timer {
        id: linger
        interval: Appearance.duration(Tokens.motionFast)
    }
    onWantedChanged: {
        if (!root.wanted)
            linger.restart();
    }

    Loader {
        id: tip
        readonly property Item over: root.Window.contentItem ? root.Window.contentItem : root
        readonly property point below: tip.active ? root.sign.mapToItem(tip.over, 0, root.sign.height + Tokens.spacingXs) : Qt.point(0, 0)
        readonly property point above: tip.active ? root.sign.mapToItem(tip.over, 0, -Tokens.spacingXs) : Qt.point(0, 0)
        parent: tip.over
        z: Number.MAX_SAFE_INTEGER
        active: root.wanted || linger.running
        x: Math.max(0, Math.min(tip.over.width - tip.width, tip.below.x))
        y: tip.below.y + tip.height <= tip.over.height ? tip.below.y : Math.max(0, tip.above.y - tip.height)

        sourceComponent: Tooltip {
            objectName: root.tipName
            text: root.text
            // From false once it exists: the tooltip's delay starts on the change.
            shown: root.wanted && tip.status === Loader.Ready
        }
    }
}
