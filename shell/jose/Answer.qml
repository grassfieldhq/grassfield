pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Jose.js" as Logic

// One answer of José's, wherever it shows (ADR-0127 D-2; docs/design-system.md section 12.30): its heading, its text, one drawing of the system's, the passages it cites. Its buttons are its host's.
Column {
    id: root

    property var exchange: null
    readonly property string text: root.exchange?.text ?? ""
    readonly property var parts: Logic.parts(root.exchange?.lead ?? "", root.text)

    // A button inside the card.
    signal pressed(string id)

    spacing: Tokens.spacingMd

    Words {
        objectName: "joseLead"
        width: root.width
        visible: text !== ""
        text: root.parts.lead
        size: Tokens.joseLeadSize
        lineHeight: Tokens.joseLeadLineHeight
        font.weight: Tokens.typographyTitleWeight
        Accessible.role: Accessible.Heading
    }

    Column {
        width: root.width
        visible: root.parts.blocks.length > 0
        spacing: Tokens.spacingSm

        Repeater {
            model: root.parts.blocks

            Item {
                id: block

                required property var modelData
                readonly property bool item: block.modelData.mark !== ""

                width: root.width
                height: said.implicitHeight

                Words {
                    id: mark
                    visible: block.item
                    text: block.modelData.mark
                    quiet: true
                    wrapMode: Text.NoWrap
                }

                Words {
                    id: said
                    x: block.item ? Math.max(Tokens.spacingLg, mark.implicitWidth + Tokens.spacingSm) : 0
                    width: parent.width - x
                    text: block.modelData.text
                }
            }
        }
    }

    Loader {
        id: cardHost
        objectName: "joseCard"
        width: root.width
        active: root.exchange !== null && (root.exchange.card ?? null) !== null
        visible: active
        sourceComponent: Card {
            width: cardHost.width
            card: root.exchange?.card ?? null
            onPressed: id => root.pressed(id)
        }
    }

    Quotes {
        objectName: "joseCited"
        width: root.width
        visible: quotes.length > 0
        title: root.exchange?.quotesTitle ?? ""
        quotes: root.exchange?.quotes ?? []
    }
}
