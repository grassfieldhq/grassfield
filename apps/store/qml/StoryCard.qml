import QtQuick
import Grassfield.Ui
import "Store.js" as Store

// One card of a cards block (spec SR4): the card role's corner (radius.group) on the group fill; the eyebrow in grey in
// sentence case, a title of up to three lines, a grey sentence on up to three lines (those the card has room for), and the app's icon on a tile of a light wash of its tint
// (the icon tile's corner, radius.tileRatio: app icons keep the rounded square, R-4.9.1; the UI audit of 2026-12-09, 5.12:
// the capitals and the round artwork were another store's).
FocusScope {
    id: root

    required property var item
    readonly property var app: root.item.app
    readonly property color tint: root.item.tint !== "" && root.item.tint !== undefined ? root.item.tint : Appearance.colors.accent

    signal opened(string id)

    Accessible.role: Accessible.Button  // button-ok: a card that opens a story
    Accessible.name: [root.item.title, root.app.name, Store.sourceLabel(root.app.kind, root.app.repo), root.item.text].filter(t => t && t !== "").join(", ")
    Accessible.onPressAction: root.opened(root.app.id)

    Rectangle {
        anchors.fill: parent
        radius: Tokens.storeCardRadius
        color: Appearance.colors.groupFill
    }

    ElidedText {
        id: eyebrow
        objectName: "eyebrow"
        x: Tokens.storeCardTextInset
        y: Tokens.storeCardEyebrowBaseline - baselineOffset
        width: art.x - x - Tokens.storeCardTextGap
        textFormat: Text.PlainText
        text: root.item.eyebrow
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.storeCardEyebrowSize
        font.weight: Tokens.storeEyebrowWeight
        font.letterSpacing: Appearance.tracking(Tokens.storeCardEyebrowSize)
    }

    ElidedText {
        id: title
        x: Tokens.storeCardTextInset
        // Under the eyebrow; with a larger text size (Appearance.textScale) the gap grows with the fonts.
        y: Tokens.storeCardEyebrowBaseline + (Tokens.storeCardTitleBaseline - Tokens.storeCardEyebrowBaseline) * Appearance.textScale - baselineOffset
        width: art.x - x - Tokens.storeCardTextGap
        textFormat: Text.PlainText
        text: root.item.title
        wrapMode: Text.Wrap
        maximumLineCount: 3
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.storeCardTitleLineHeight
        color: Appearance.colors.text
        font.family: Appearance.fontFamilyFor(Tokens.storeCardTitleSize)
        font.pixelSize: Tokens.storeCardTitleSize
        font.weight: Tokens.storeCardTitleWeight
        font.letterSpacing: Appearance.trackingFor(Tokens.storeCardTitleSize)
    }

    ElidedText {
        id: sentence
        objectName: "sentence"
        x: Tokens.storeCardTextInset
        y: title.y + title.baselineOffset + (title.lineCount - 1) * Tokens.storeCardTitleLineHeight + Tokens.storeCardTextGapBelowTitle - baselineOffset
        width: art.x - x - Tokens.storeCardTextGap
        textFormat: Text.PlainText
        text: root.item.text
        wrapMode: Text.Wrap
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyBodyLineHeight
        maximumLineCount: Math.max(1, Math.min(3, Math.floor((root.height - Tokens.spacingLg - sentence.y) / Tokens.typographyBodyLineHeight)))
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.storeCardBodySize
        font.letterSpacing: Appearance.tracking(Tokens.storeCardBodySize)
    }

    Rectangle {
        id: art
        width: Tokens.storeCardArtwork
        height: width
        radius: width * Tokens.radiusTileRatio
        x: root.width - width - Tokens.storeCardArtworkInset
        anchors.verticalCenter: parent.verticalCenter
        color: Appearance.colors.windowBackground

        // The wash of the app's tint over the window colour, drawn rather than computed (UI audit of 2026-12-12, T12).
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Appearance.withAlpha(root.tint, Tokens.storeCardArtworkWash)
        }

        AppIcon {
            anchors.centerIn: parent
            size: Tokens.storeCardIconSize
            source: root.app.icon || ""
        }
    }

    TapHandler {
        onTapped: root.opened(root.app.id)
    }
}
