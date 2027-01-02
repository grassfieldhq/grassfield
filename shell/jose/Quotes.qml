pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import Grassfield.Ui

// Passages of a text that the person gave, word for word: those that go with what is typed, and those an answer cites (docs/specs/jose.md section 4).
Column {
    id: root

    property string title: ""
    property var quotes: []
    // The file they are of: each opens it where it stands. "" for what is no file.
    property string path: ""

    spacing: Tokens.spacingMd

    Words {
        width: root.width
        visible: text !== ""
        small: true
        quiet: true
        text: root.title
    }

    Repeater {
        model: root.quotes

        T.AbstractButton {
            id: quote

            required property var modelData
            readonly property bool opens: root.path !== "" && (quote.modelData.page > 0 || quote.modelData.line > 0)

            objectName: "joseQuote"
            width: root.width
            implicitHeight: words.implicitHeight
            enabled: quote.opens
            hoverEnabled: true
            focusPolicy: quote.opens ? Qt.TabFocus : Qt.NoFocus
            Accessible.role: quote.opens ? Accessible.Button : Accessible.StaticText // button-ok: a passage, as long as it is, that opens its document
            Accessible.name: [quote.modelData.head, quote.modelData.text].filter(t => t !== "").join(". ")
            Accessible.description: quote.opens ? qsTr("Shows it in the document") : ""
            Accessible.onPressAction: if (quote.opens && quote.visible)
                quote.clicked()
            onClicked: Jose.openPassage(root.path, quote.modelData)
            Keys.onPressed: event => {
                if (!quote.opens || !ActivationKeys.activation(event.key))
                    return;
                event.accepted = true;
                if (quote.visible && !event.isAutoRepeat)
                    quote.clicked();
            }

            background: Rectangle {
                x: -Tokens.spacingSm
                y: -Tokens.spacingXs
                width: quote.width + 2 * Tokens.spacingSm
                height: quote.height + 2 * Tokens.spacingXs
                radius: Tokens.radiusControl
                color: "transparent"

                HoverInk {
                    radius: parent.radius
                    hovered: quote.hovered
                    pressed: quote.down
                }

                FocusRing {
                    visible: quote.visualFocus
                    shapeRadius: Tokens.radiusControl
                }
            }

            contentItem: Item {
                Column {
                    id: words
                    width: parent.width
                    spacing: Tokens.spacingXs

                    Words {
                        width: parent.width - (onward.visible ? onward.width + Tokens.spacingSm : 0)
                        text: quote.modelData.head
                        small: true
                        quiet: true
                        font.weight: Tokens.typographyTitleWeight
                        Accessible.ignored: true
                    }

                    Words {
                        width: parent.width
                        text: quote.modelData.text
                        Accessible.ignored: true
                    }
                }

                Icon {
                    id: onward
                    anchors.right: parent.right
                    y: Math.round((Tokens.typographyCalloutLineHeight - height) / 2)
                    visible: quote.opens
                    size: Tokens.controlToolIconCompactSize
                    name: "chevron-right"
                    color: Appearance.colors.textSecondary
                }
            }
        }
    }
}
