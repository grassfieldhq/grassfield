pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "TagColors.js" as TagColors

// The colour tags of an item as small overlapping dots (at most Tokens.filesTagDotsMax). Each dot has an edge in a
// darker shade of its colour (Tokens.filesTagDotOutlineDarker: yellow, orange and green alone are under 3:1 against the
// light window, the edge is not) and a ring in the background colour around it so stacked dots stay apart.
// `colors`: palette indices (role tagColors). The dots say their tags' names to a pointer over them and to a screen reader (`names`,
// which the item they stand on puts in its description): a colour is never alone to say something (R-8.4).
Row {
    id: root
    // A rule or frame: one point (apps.borderWidth, ADR-0039 D5) in whole device pixels, 1 px at 1.25 where 1 pt drew a soft
    // 1.25 px (UI audit 2026-11-05 U37); 1 px at 1x and 2 px at 2x as before.
    // The window's device pixels per logical pixel, and the app border as whole device pixels (PixelGrid, ADR-0073; the screen's
    // ratio is 2 on a 1.25 output, UI audit of 2026-12-12, C2).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real hairline: PixelGrid.stroke(Tokens.appsBorderWidth, pixelRatio)

    property var colors: []
    property int size: Tokens.filesTagDotSize
    // The colour behind the dots (window or selection), drawn as their ring.
    property color ringColor: Appearance.windowFill

    readonly property var shown: root.firstColors(root.colors, Tokens.filesTagDotsMax)
    // "Tags: Red, Blue", as the tags are named everywhere (TagLogic); "" without any.
    readonly property string names: {
        const known = [qsTranslate("Tags", "Red"), qsTranslate("Tags", "Orange"), qsTranslate("Tags", "Yellow"), qsTranslate("Tags", "Green"),
                       qsTranslate("Tags", "Blue"), qsTranslate("Tags", "Purple"), qsTranslate("Tags", "Gray")];
        const list = root.firstColors(root.colors, known.length).map(c => known[c]).filter(name => name !== undefined);
        return list.length === 0 ? "" : qsTr("Tags: %1").arg(list.join(", "));
    }

    // The first `most` palette indices of a list. A JS array from the model, or a ListModel (a QML model
    // hands a list role back as one) or nothing: never a TypeError (GF-073).
    function firstColors(list: var, most: int): var {
        const out = [];
        if (list === undefined || list === null)
            return out;
        const n = Array.isArray(list) ? list.length : (typeof list.count === "number" ? list.count : (typeof list.length === "number" ? list.length : 0));
        for (let i = 0; i < n && out.length < most; i++) {
            const v = Array.isArray(list) ? list[i] : (typeof list.get === "function" ? list.get(i) : list[i]);
            const idx = typeof v === "object" && v !== null ? v.modelData ?? v.color ?? v.index ?? v : v;
            // Palette indices only (the delegate takes an int): anything else a role could hold is skipped, not a TypeError.
            if (typeof idx === "number" && Number.isInteger(idx))
                out.push(idx);
        }
        return out;
    }

    visible: root.shown.length > 0
    spacing: -Tokens.filesTagDotOverlap
    Accessible.role: Accessible.StaticText
    Accessible.name: root.names
    Accessible.ignored: root.names === ""

    HoverHandler {
        id: hover
        margin: Tokens.spacingXs
        enabled: root.names !== ""
    }

    // Made only while the pointer is there, over the window's content (as ElidedText's).
    Loader {
        id: tip
        readonly property Item over: root.Window.contentItem ? root.Window.contentItem : root
        readonly property point below: tip.active ? root.mapToItem(tip.over, 0, root.height + Tokens.spacingXs) : Qt.point(0, 0)
        parent: tip.over
        z: Number.MAX_SAFE_INTEGER
        active: hover.hovered && root.visible
        x: Math.max(0, Math.min(tip.over.width - tip.width, tip.below.x))
        y: Math.max(0, Math.min(tip.over.height - tip.height, tip.below.y))
        sourceComponent: Tooltip {
            objectName: "tagTip"
            text: root.names
            shown: hover.hovered && tip.status === Loader.Ready
        }
    }

    Repeater {
        model: root.shown

        delegate: Item {
            id: dot
            required property int modelData
            readonly property color fill: TagColors.at(Tokens, dot.modelData)

            width: root.size
            height: root.size

            Rectangle {
                anchors.fill: parent
                anchors.margins: -root.hairline
                radius: width / 2
                color: root.ringColor
            }

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: dot.fill
                border.width: root.hairline
                border.color: TagColors.edgeAt(Tokens, dot.modelData)
            }
        }
    }
}
