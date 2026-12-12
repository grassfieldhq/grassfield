pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The summary (spec AM5; ADR-0038 step 2b), Grassfield's own layout since the UI audit of 2026-12-09 (5.13; owner decision
// Q-35): a band under the toolbar, over the table, that reads from the left: the tab's graph first, in its well under its
// title, then the tab's figures in columns, each a label and its value, under the same sample as the table; a hairline parts
// the band from the table. A figure that a graph draws has a square of the graph's colour before its label (the text keeps
// its 4.5:1). The Disk and Network graphs carry a pop-up above them (IO or Data, Packets or Data, remembered). Blocks and
// rows are repeated by count, not by model: a new sample changes their texts and shapes in place, so an open pop-up stays
// open; `order` puts the graphs first whatever the backend's order.
Item {
    id: root
    // A rule or frame: one point (apps.borderWidth, ADR-0039 D5) in whole device pixels, 1 px at 1.25 where 1 pt drew a soft
    // 1.25 px (UI audit 2026-11-05 U37); 1 px at 1x and 2 px at 2x as before.
    readonly property real hairline: Math.max(1, Math.round(Tokens.appsBorderWidth * Screen.devicePixelRatio)) / Math.max(1, Screen.devicePixelRatio)

    required property var backend
    readonly property var summary: root.backend.summary
    readonly property var blocks: root.summary.blocks
    readonly property int graphCount: root.blocks.filter(b => b.kind === "graph").length
    readonly property int figureCount: root.blocks.length - root.graphCount
    readonly property real slotWidth: root.figureCount > 0
        ? Math.min(Tokens.activityFigureWidth, Math.max(0, (root.width - 2 * Tokens.spacingLg - root.graphCount * Tokens.activityGraphWidth - (root.blocks.length - 1) * Tokens.spacingLg) / root.figureCount))
        : 0
    // The blocks' indexes, graphs first, then the figures in the backend's order.
    readonly property var order: {
        const graphs = [];
        const figures = [];
        for (let i = 0; i < root.blocks.length; i++)
            (root.blocks[i].kind === "graph" ? graphs : figures).push(i);
        return graphs.concat(figures);
    }

    implicitHeight: Tokens.activitySummaryHeight

    Binding {
        target: root.summary
        property: "capacity"
        value: Tokens.activityHistorySamples
    }

    // The band's foot: a hairline over the table.
    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: root.hairline
        color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
    }

    Row {
        x: Tokens.spacingLg
        y: Tokens.spacingMd
        height: parent.height - 2 * Tokens.spacingMd
        spacing: Tokens.spacingLg

        Repeater {
            model: root.blocks.length

            delegate: Item {
                id: slot
                required property int index
                readonly property int at: slot.index < root.order.length ? root.order[slot.index] : slot.index
                readonly property var block: slot.at < root.blocks.length ? root.blocks[slot.at] : ({})
                readonly property bool isGraph: slot.block.kind === "graph"

                width: slot.isGraph ? Tokens.activityGraphWidth : root.slotWidth
                height: parent.height

                // Figures: a label on the left, its value on the right, at most figureWidth wide, from the slot's top.
                Column {
                    visible: !slot.isGraph
                    width: slot.width
                    spacing: Tokens.spacingXs

                    Repeater {
                        model: slot.isGraph ? 0 : (slot.block.rows || []).length

                        delegate: Item {
                            id: row
                            required property int index
                            readonly property var figure: (slot.block.rows || [])[row.index] || ({})

                            width: parent.width
                            height: label.implicitHeight
                            Accessible.role: Accessible.StaticText
                            Accessible.name: (row.figure.label || "") + " " + (row.figure.value || "")

                            Rectangle {
                                id: swatch
                                visible: !!row.figure.swatch
                                width: Tokens.activitySwatchSize
                                height: Tokens.activitySwatchSize
                                radius: Tokens.appsBorderWidth
                                anchors.verticalCenter: parent.verticalCenter
                                color: row.figure.swatch && Appearance.colors[row.figure.swatch] !== undefined ? Appearance.colors[row.figure.swatch] : "transparent"
                            }
                            ElidedText {
                                id: label
                                anchors.left: parent.left
                                anchors.leftMargin: Tokens.activitySwatchSize + Tokens.spacingXs
                                anchors.right: value.left
                                anchors.rightMargin: Tokens.spacingSm
                                textFormat: Text.PlainText
                                text: row.figure.label || ""
                                color: Appearance.windowSecondary
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyCaptionSize
                            }
                            Text {
                                id: value
                                anchors.right: parent.right
                                textFormat: Text.PlainText
                                text: row.figure.value || ""
                                color: Appearance.colors.text
                                font.family: Appearance.fontFamily
                                font.pixelSize: Tokens.typographyCaptionSize
                                font.features: {"tnum": 1}
                            }
                        }
                    }
                }

                // A graph under its title, or under its pop-up when it has modes.
                Item {
                    visible: slot.isGraph
                    anchors.fill: parent

                    ElidedText {
                        id: title
                        visible: !slot.block.modes
                        width: parent.width
                        textFormat: Text.PlainText
                        text: slot.block.title || ""
                        horizontalAlignment: Text.AlignLeft
                        color: Appearance.windowSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCaptionSize
                        Accessible.ignored: true
                    }
                    ComboBox {
                        id: modes
                        objectName: "graphMode-" + (slot.block.key || "")
                        visible: !!slot.block.modes
                        inline: true
                        anchors.left: parent.left
                        anchors.verticalCenter: title.verticalCenter
                        model: (slot.block.modes || []).map(m => ({id: m.key, text: m.title}))
                        value: slot.block.mode || ""
                        accessibleName: qsTr("Graph")
                        onPicked: id => root.backend.setGraphMode(slot.block.key, id)
                    }

                    Rectangle {
                        id: well
                        anchors.top: title.bottom
                        anchors.topMargin: Tokens.spacingXs
                        anchors.bottom: parent.bottom
                        width: parent.width
                        radius: Tokens.radiusControl
                        color: Appearance.colors.groupFill
                        border.width: root.hairline
                        border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
                        Accessible.role: Accessible.Graphic
                        Accessible.name: slot.block.title || ""

                        // The well is filled from the first samples (owner report 2026-12-12: one bar at the right edge of
                        // an empty well read as broken): until the history holds activity.historySamples, the samples kept
                        // are spread over the well, at least activity.graphFirstSamples slots, then it scrolls as before.
                        // A graph placed by time (the battery's `xs`) keeps its full capacity. While the well fills, each
                        // sample changes the capacity, so the graph's triangles are rebuilt then (at most historySamples
                        // samples of a few hundred triangles), and written in place again once it is full.
                        Graph {
                            readonly property var first: slot.isGraph && (slot.block.series || []).length > 0 ? slot.block.series[0] : null
                            readonly property bool timed: first !== null && first.xs !== undefined
                            readonly property int kept: first && first.values ? first.values.length : 0
                            anchors.fill: parent
                            anchors.margins: root.hairline
                            graph: slot.isGraph ? slot.block : ({})
                            capacity: timed ? root.summary.capacity : Math.max(Math.min(Tokens.activityGraphFirstSamples, root.summary.capacity), Math.min(root.summary.capacity, kept))
                        }
                    }
                }
            }
        }
    }
}
