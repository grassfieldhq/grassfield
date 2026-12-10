import QtQuick

// The one text that may be cut (R-8.5, docs/design-system.md sections 11 and 16.1): it ends in an ellipsis and, when (and
// only when) it is cut, shows its whole text in the shared Tooltip while the pointer is over its host or the host holds the
// keyboard's focus. Its accessible name is always the whole text. Use it wherever a visible label elides; give it a width
// (or anchors) as any Text, and `host` when the row or control it labels is not its parent.
Text {
    id: root

    // The item whose hover and keyboard focus show the tooltip: the row or control the text labels.
    property Item host: parent
    // Whether the host holds the keyboard's focus, never after a click: a Control's visualFocus; another item binds it
    // (a KeyFocus's `active`, a list's current row under keyboard mode).
    property bool hostFocused: root.host !== null && root.host.visualFocus === true
    // False keeps the tooltip off (a host that already shows the whole text in a tooltip of its own).
    property bool tipEnabled: true
    // The tooltip's delay: the shared one, none for the keyboard's focus.
    property int tipDelay: root.hostFocused ? 0 : Tokens.controlTooltipDelay

    readonly property bool hostHovered: hover.hovered
    readonly property bool tipShown: tip.visibleNow

    textFormat: Text.PlainText
    elide: Text.ElideRight
    Accessible.role: Accessible.StaticText
    Accessible.name: root.text

    // Over the host, not only over the glyphs: a row's tooltip answers its whole row. Passive, and only while the text is
    // cut, so a host that is never cut gains no hover handling.
    HoverHandler {
        id: hover
        parent: root.host !== null ? root.host : root
        enabled: root.truncated && root.tipEnabled
    }

    // Over the window's content, under the host and kept inside the window; above the host when there is no room below.
    Tooltip {
        id: tip
        readonly property Item window: root.Window.contentItem ? root.Window.contentItem : root
        readonly property Item anchor: root.host !== null ? root.host : root
        readonly property point below: tip.shown ? tip.anchor.mapToItem(tip.window, 0, tip.anchor.height + Tokens.spacingXs) : Qt.point(0, 0)
        readonly property point above: tip.shown ? tip.anchor.mapToItem(tip.window, 0, -Tokens.spacingXs) : Qt.point(0, 0)
        readonly property point textAt: tip.shown ? root.mapToItem(tip.window, 0, 0) : Qt.point(0, 0)
        parent: tip.window
        z: Number.MAX_SAFE_INTEGER
        maxWidth: tip.window.width
        delay: root.tipDelay
        x: Math.max(0, Math.min(tip.window.width - tip.width, tip.textAt.x))
        y: tip.below.y + tip.height <= tip.window.height ? tip.below.y : Math.max(0, tip.above.y - tip.height)
        text: root.text
        shown: root.tipEnabled && root.truncated && root.text !== "" && root.visible && (root.hostHovered || root.hostFocused)
    }
}
