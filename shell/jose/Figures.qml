pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Jose.js" as Logic

// The amounts of an answer, or the lines of its table (Jose.js `drawn`; docs/design-system.md section 12.30): a name and its amount, in lines; the horizon line under each as long as its share of the largest, when they are to be compared; a total under its
// rule, which was added up again here.
Rectangle {
    id: root

    property var figures: null
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property string sum: root.figures?.sum ?? ""
    readonly property var head: root.figures?.head ?? []
    readonly property bool named: (root.figures?.rows ?? []).some(r => r.named === true)

    implicitHeight: lines.implicitHeight
    radius: Tokens.radiusGroup
    color: Appearance.chipFill
    border.width: Appearance.increaseContrast ? PixelGrid.stroke(Tokens.controlBorderWidth, root.pixelRatio) : 0
    border.color: Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity)

    Column {
        id: lines
        width: parent.width
        topPadding: Tokens.spacingXs
        bottomPadding: Tokens.spacingXs

        // The heads of a table: what its amounts are.
        Item {
            objectName: "figuresHead"
            width: root.width
            implicitHeight: Math.max(headOfNames.implicitHeight, headOfAmounts.implicitHeight) + Tokens.spacingSm
            visible: root.head.some(h => h !== "")

            Words {
                id: headOfNames
                x: Tokens.spacingMd
                y: Tokens.spacingSm
                width: Math.max(0, headOfAmounts.x - x - Tokens.spacingMd)
                small: true
                quiet: true
                text: root.head[0] ?? ""
            }
            Words {
                id: headOfAmounts
                anchors.right: parent.right
                anchors.rightMargin: Tokens.spacingMd
                y: Tokens.spacingSm
                width: Math.min(implicitWidth, root.width / 2)
                horizontalAlignment: Text.AlignRight
                small: true
                quiet: true
                text: root.head[1] ?? ""
            }
        }

        Repeater {
            model: root.figures?.rows ?? []

            Item {
                id: one

                required property var modelData
                required property int index
                readonly property bool compared: one.modelData.share >= 0
                readonly property bool strong: one.modelData.total || one.modelData.named === true

                width: root.width
                implicitHeight: Math.max(names.implicitHeight, amount.implicitHeight) + 2 * Tokens.spacingSm + (one.compared ? line.height + Tokens.spacingXs : 0)
                Accessible.role: Accessible.ListItem
                Accessible.name: Logic.fill(qsTr("%1: %2", "a thing; its amount"), [[one.modelData.name, one.modelData.text === "" ? "" : one.modelData.note].filter(t => t !== "").join(", "), one.modelData.text === "" ? one.modelData.note : one.modelData.text])

                Rectangle {
                    x: Tokens.spacingMd
                    width: parent.width - 2 * x
                    height: PixelGrid.hairline(root.pixelRatio)
                    visible: one.index > 0 && !one.compared
                    color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
                }

                Column {
                    id: names
                    x: Tokens.spacingMd
                    y: Tokens.spacingSm
                    width: one.modelData.text === "" ? parent.width - 2 * x : amount.x - x - Tokens.spacingMd

                    Words {
                        width: parent.width
                        text: one.modelData.name
                        font.weight: one.strong ? Tokens.typographyTitleWeight : Tokens.typographyMenuWeight
                        Accessible.ignored: true
                    }
                    Words {
                        width: parent.width
                        visible: text !== ""
                        small: true
                        quiet: true
                        text: one.modelData.note
                        Accessible.ignored: true
                    }
                }

                Words {
                    id: amount
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.spacingMd
                    y: Tokens.spacingSm
                    wrapMode: Text.NoWrap
                    text: one.modelData.text
                    font.weight: one.strong ? Tokens.typographyTitleWeight : Tokens.typographyMenuWeight
                    font.features: ({tnum: 1})
                    Accessible.ignored: true
                }

                HorizonProgress {
                    id: line
                    x: Tokens.spacingMd
                    y: parent.height - Tokens.spacingSm - height
                    width: parent.width - 2 * x
                    visible: one.compared
                    value: Math.max(0, one.modelData.share)
                    // The one that the heading speaks of stands out, by its weight too.
                    color: one.modelData.named === true || !root.named ? Appearance.colors.accentLine : Appearance.withAlpha(Appearance.colors.textSecondary, Tokens.joseOtherLineOpacity)
                    Accessible.ignored: true
                }
            }
        }

        Words {
            x: Tokens.spacingMd
            width: root.width - 2 * x
            bottomPadding: Tokens.spacingSm
            visible: root.sum !== ""
            small: true
            quiet: true
            text: root.sum === "right" ? qsTr("The total is right.") : root.sum !== "" ? qsTr("The lines add up to %1.", "an amount").arg(root.written(Number(root.sum))) : ""
        }
    }

    function written(value: real): string {
        const number = value.toLocaleString(Qt.locale(), "f", Number.isInteger(value) ? 0 : 2);
        return root.figures.before ? root.figures.unit + number : number + "\u00a0" + root.figures.unit;
    }
}
