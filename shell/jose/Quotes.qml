pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Passages of a text that the person gave, word for word: those that go with what is typed, and those an answer cites (docs/specs/jose.md section 4).
Column {
    id: root

    property string title: ""
    property var quotes: []

    spacing: Tokens.spacingSm

    Words {
        width: root.width
        visible: text !== ""
        small: true
        quiet: true
        text: root.title
    }

    Repeater {
        model: root.quotes

        Column {
            id: quote

            required property var modelData

            width: root.width
            spacing: Tokens.spacingXs

            Words {
                width: parent.width
                text: quote.modelData.head
                small: true
                quiet: true
                font.weight: Tokens.typographyTitleWeight
            }

            Words {
                width: parent.width
                text: quote.modelData.text
            }
        }
    }
}
