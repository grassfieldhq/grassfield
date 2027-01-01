pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Jose.js" as Logic

// One answer of José's, wherever it shows (ADR-0127 D-2; docs/design-system.md section 12.30): its heading, its text, one drawing of the system's, the passages it cites. Its buttons are its host's.
Column {
    id: root

    property var exchange: null
    // Its host says nowhere else that it came over the internet.
    property bool tellsAway: false
    readonly property string text: root.exchange?.text ?? ""
    readonly property var parts: Logic.parts(root.exchange?.lead ?? "", root.text)
    // Its amounts and its tables are drawn once it is whole: a list that is still coming is text. So is a text that was written again or translated: it is read as it will be written.
    readonly property bool whole: root.exchange?.state === "done" && root.exchange.known !== true && root.exchange.alone !== true
    readonly property var blocks: root.whole ? Logic.drawn(root.parts.blocks, root.parts.lead) : root.parts.blocks
    // The minutes that it says, for a question about a wait: each starts a timer.
    readonly property bool timed: root.whole && Logic.timed(root.exchange.asked)
    readonly property var minutes: root.timed ? Logic.minutes([{text: root.parts.lead}].concat(root.blocks)) : []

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
        visible: root.blocks.length > 0
        spacing: Tokens.spacingSm

        Repeater {
            // (by their number: a piece that comes changes the block it is in, and the others are not built again)
            model: root.blocks.length

            Item {
                id: block

                required property int index
                readonly property var modelData: root.blocks[block.index] ?? ({mark: "", text: ""})
                readonly property bool item: block.modelData.mark !== ""
                // Its amounts, or the lines of a table with the heads of its columns.
                readonly property var figures: block.modelData.figures ?? (block.modelData.rows === undefined ? null : ({
                        rows: block.modelData.rows.map(r => ({name: r.title, text: "", share: -1, total: true, minutes: 0, note: r.cells.map(c => c[0] === "" ? c[1] : Logic.fill(qsTr("%1: %2", "the head of a column of a table; what it says"), c)).join(", ")})),
                        sum: ""
                    }))

                width: root.width
                height: drawing.active ? ((drawing.item as Item)?.implicitHeight ?? 0) + (block.index < root.blocks.length - 1 ? Tokens.spacingXs : 0) : said.implicitHeight

                Loader {
                    id: drawing
                    width: parent.width
                    active: block.figures !== null
                    sourceComponent: root.timed && block.figures !== null && block.figures.rows.length <= 4 && block.figures.rows.every(r => r.minutes > 0) ? times : figures

                    Component {
                        id: figures
                        Figures {
                            objectName: "joseFigures"
                            width: drawing.width
                            figures: block.figures
                        }
                    }
                    Component {
                        id: times
                        Times {
                            objectName: "joseTimes"
                            width: drawing.width
                            rows: block.figures.rows
                            onPicked: (minutes, name) => Jose.timer(minutes, name)
                        }
                    }
                }

                Words {
                    id: mark
                    visible: block.item
                    text: block.modelData.mark
                    quiet: true
                    wrapMode: Text.NoWrap
                }

                Words {
                    id: said
                    visible: !drawing.active
                    x: block.item ? Math.max(Tokens.spacingLg, mark.implicitWidth + Tokens.spacingSm) : 0
                    width: parent.width - x
                    text: block.modelData.text
                }
            }
        }
    }

    Flow {
        width: root.width
        visible: root.minutes.length > 0
        spacing: Tokens.spacingSm

        Repeater {
            model: root.minutes

            Button {
                required property int modelData
                objectName: "joseMinutes"
                push: true
                text: qsTr("Start a Timer: %1 min").arg(modelData)
                onClicked: Jose.timer(modelData, "")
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

    // It came over the internet, and nobody chose a service for it: said under it (a row that opens a page says it itself).
    Row {
        objectName: "joseAway"
        visible: root.tellsAway && root.exchange?.away === true && root.exchange.state === "done" && root.exchange.card?.type !== "rows"
        spacing: Tokens.spacingXs

        Icon {
            anchors.verticalCenter: parent.verticalCenter
            size: Tokens.controlToolIconCompactSize
            name: "globe"
            color: Appearance.colors.textSecondary
        }
        Words {
            small: true
            quiet: true
            text: qsTr("Over the internet")
        }
    }

    Quotes {
        objectName: "joseCited"
        width: root.width
        visible: quotes.length > 0
        title: root.exchange?.quotesTitle ?? ""
        quotes: root.exchange?.quotes ?? []
        path: root.exchange?.given?.path ?? ""
    }
}
