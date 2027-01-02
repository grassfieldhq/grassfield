import QtQuick

// The symbol at the head of an alert (docs/design-system.md section 12.10), in the middle of its frame's height. Its drawing
// begins where the title under it does (VQ-059): its box starts before, by what the symbols' grid leaves empty at an edge.
Icon {
    id: root

    anchors.verticalCenter: root.parent?.verticalCenter
    x: -Tokens.panelAlertSymbolInset
    size: Tokens.panelAlertIconGlyph
}
