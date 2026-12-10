import QtQuick

// The one text that may be cut (R-8.5, docs/design-system.md sections 11 and 16.1): it ends in an ellipsis and, when (and
// only when) it is cut, shows its whole text in the shared Tooltip while the pointer is over its host or the host holds the
// keyboard's focus. Its accessible name is always the whole text. Use it wherever a visible label elides; give it a width
// (or anchors) as any Text.
// The host is the control the text labels: `host` when given, else the nearest button-like ancestor (a Control with
// `down`: Button, ItemDelegate, a toolbar or row button), else a hovering MouseArea close by (an ancestor, or one that
// fills an ancestor: it takes the hover the text would get), else the text itself. A row that is not a Control gives its
// own `host` and binds `hostFocused` to its keyboard focus (a KeyFocus's `active`), or binds `hostHovered`.
Text {
    id: root

    // The control the text labels (null: found as above).
    property Item host: null
    // Whether the host holds the keyboard's focus, never after a click: a Control's visualFocus by default.
    property bool hostFocused: root.effectiveHost !== root && root.hostObject.visualFocus === true
    // False keeps the tooltip off (a host that already shows the whole text in a tooltip of its own).
    property bool tipEnabled: true
    // The tooltip's delay: the shared one, none for the keyboard's focus.
    property int tipDelay: root.hostFocused ? 0 : Tokens.controlTooltipDelay

    readonly property Item effectiveHost: root.host !== null ? root.host : (root.foundHost !== null ? root.foundHost : root)
    // The host as any object: a Control's visualFocus, a MouseArea's hover, read without a type of their own.
    readonly property var hostObject: root.effectiveHost
    // The pointer is over the host.
    property bool hostHovered: hover.hovered
    readonly property bool tipShown: tip.visibleNow

    property Item foundHost: null

    // How many levels up a hovering MouseArea is still the text's own (further up it is a surface's, not a row's).
    readonly property int hoverAreaDepth: 3

    // An item read without a type of its own (a Control's or a MouseArea's properties, looked up by name).
    function untyped(item: var): var {
        return item;
    }

    function isHoverArea(item: var): bool {
        return item.containsMouse !== undefined && item.hoverEnabled === true;
    }

    // The nearest button-like Control ancestor (it has both `visualFocus` and `down`), else a hovering MouseArea close by,
    // else null.
    function findHost(): Item {
        let depth = 0;
        for (let item = root.untyped(root.parent); item !== null; item = item.parent) {
            if (item.visualFocus !== undefined && item.down !== undefined)
                return item;
            if (depth < root.hoverAreaDepth) {
                if (root.isHoverArea(item))
                    return item;
                for (const child of item.children) {
                    if (child !== root && root.isHoverArea(child) && child.anchors.fill === item)
                        return child;
                }
            }
            ++depth;
        }
        return null;
    }

    textFormat: Text.PlainText
    elide: Text.ElideRight
    Accessible.role: Accessible.StaticText
    Accessible.name: root.text

    onParentChanged: root.foundHost = root.findHost()
    Component.onCompleted: root.foundHost = root.findHost()

    // Over the host, not only over the glyphs: a button's tooltip answers the whole button. Passive, and only while the text
    // is cut, so a text that is never cut gains no hover handling.
    HoverHandler {
        id: hover
        parent: root.effectiveHost
        enabled: root.truncated && root.tipEnabled
    }

    // Over the window's content, just under the text and kept inside the window; above it when there is no room below.
    Tooltip {
        id: tip
        readonly property Item window: root.Window.contentItem ? root.Window.contentItem : root
        readonly property point below: tip.shown ? root.mapToItem(tip.window, 0, root.height + Tokens.spacingXs) : Qt.point(0, 0)
        readonly property point above: tip.shown ? root.mapToItem(tip.window, 0, -Tokens.spacingXs) : Qt.point(0, 0)
        parent: tip.window
        z: Number.MAX_SAFE_INTEGER
        maxWidth: tip.window.width
        delay: root.tipDelay
        x: Math.max(0, Math.min(tip.window.width - tip.width, tip.below.x))
        y: tip.below.y + tip.height <= tip.window.height ? tip.below.y : Math.max(0, tip.above.y - tip.height)
        text: root.text
        shown: root.tipEnabled && root.truncated && root.text !== "" && root.visible && (root.hostHovered || root.hostFocused)
    }
}
