import QtQuick
import Grassfield.Ui
import "Store.js" as Store

// One card of the hero carousel (spec SR4): the card role's corner (radius.group), the eyebrow in sentence case at the title
// weight, a title of two lines in Fraunces and a sentence of up to three lines in white (the UI audit of 2026-12-09, 5.12: the eyebrow in
// capitals was another store's). The artwork is Grassfield's own (ADR-0037 e.10): the
// app's icon large on a tint taken from it, darkened until white text on it holds A2 (StoreView::heroTint), lighter
// towards the icon; an app whose icon gives no colour gets the neutral tint.
FocusScope {
    id: root

    required property var item
    readonly property var app: root.item.app
    readonly property color tint: root.item.tint !== "" && root.item.tint !== undefined ? root.item.tint : Tokens.storeHeroFallbackTint

    signal opened(string id)

    Accessible.role: Accessible.Button  // button-ok: a card that opens an app's page
    Accessible.name: [root.item.title, root.app.name, Store.sourceLabel(root.app.kind, root.app.repo), root.item.text].filter(t => t && t !== "").join(", ")
    Accessible.onPressAction: root.opened(root.app.id)

    Rectangle {
        id: art
        anchors.fill: parent
        radius: Tokens.storeHeroRadius
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0
                color: root.tint
            }
            GradientStop {
                position: Tokens.storeHeroGradientStart
                color: root.tint
            }
            GradientStop {
                position: 1
                color: root.tint
            }
        }

        // Lighter towards the icon: a veil of the brand's surface colour over the tint's last stretch (tokens; UI audit of
        // 2026-12-12, T12: it was Qt.lighter).
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop {
                    position: Tokens.storeHeroGradientStart
                    color: Appearance.withAlpha(Tokens.colorBrand.surface, 0)
                }
                GradientStop {
                    position: 1
                    color: Appearance.withAlpha(Tokens.colorBrand.surface, Tokens.storeHeroGradientVeilOpacity)
                }
            }
        }
    }

    AppIcon {
        x: Math.round(root.width * Tokens.storeHeroIconCentre - width / 2)
        anchors.verticalCenter: parent.verticalCenter
        size: Tokens.storeHeroIconSize
        source: root.app.icon || ""
    }

    ElidedText {
        id: eyebrow
        objectName: "eyebrow"
        x: Tokens.storeHeroTextInset
        y: Tokens.storeHeroEyebrowBaseline - baselineOffset
        width: Tokens.storeHeroTextWidth
        textFormat: Text.PlainText
        text: root.item.eyebrow
        color: Appearance.withAlpha(Tokens.storeHeroText, Tokens.storeHeroSecondaryOpacity)
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.storeHeroEyebrowSize
        font.weight: Tokens.storeEyebrowWeight
        font.letterSpacing: Appearance.tracking(Tokens.storeHeroEyebrowSize)
    }

    // The hero's title in Fraunces (R-5.3.2, the Store's heading face), the small role so that two lines stay in the card.
    Heading {
        id: title
        role: "small"
        x: Tokens.storeHeroTextInset
        // Under the eyebrow; with a larger text size (Appearance.textScale) the gap grows with the fonts.
        y: Tokens.storeHeroEyebrowBaseline + (Tokens.storeHeroTitleBaseline - Tokens.storeHeroEyebrowBaseline) * Appearance.textScale - baselineOffset
        width: Tokens.storeHeroTextWidth
        text: root.item.title
        wrapMode: Text.Wrap
        maximumLineCount: 2
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.storeHeroTitleLineHeight
        color: Tokens.storeHeroText
    }

    ElidedText {
        objectName: "sentence"
        x: Tokens.storeHeroTextInset
        // Under the title's last line, whether it has one line or two; whole, on the lines it needs (R-8.5: French is longer).
        y: title.y + title.baselineOffset + (title.lineCount - 1) * Tokens.storeHeroTitleLineHeight + Tokens.storeHeroTextGap - baselineOffset
        width: Tokens.storeHeroTextWidth
        textFormat: Text.PlainText
        text: root.item.text
        wrapMode: Text.Wrap
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyBodyLineHeight
        maximumLineCount: 3
        color: Appearance.withAlpha(Tokens.storeHeroText, Tokens.storeHeroSecondaryOpacity)
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.storeHeroBodySize
        font.letterSpacing: Appearance.tracking(Tokens.storeHeroBodySize)
    }

    TapHandler {
        onTapped: root.opened(root.app.id)
    }
}
