pragma ComponentBehavior: Bound
import qs.platform
import qs.overlay.controlcenter
import qs.services
import QtQuick
import Grassfield.Ui
import "../services/AgentUsageLogic.js" as Logic

// Agent Usage (docs/specs/menubar.md, "Agent Usage"): the status item's popover under the menu bar. It displays the records
// Omarchy's agent-usage collectors write (AgentUsage.qml): a rotating summary of the tokens and prompts, then one row per
// subscription with its limit meters, reset countdowns, balance and spend. The agents themselves are managed by Omarchy: a
// row's play button opens its coding agent (omarchy-agent), as Return does on the row the arrows reach; r checks the numbers
// again and 1 to 9 go to a row. A click outside, Esc, or another bar popup closes it, and opening it refreshes old limit numbers.
FocusScope {
    id: root

    readonly property PanelMotion panelMotion: PanelMotion {
        enter: "none"
        fades: true
    }
    readonly property real pad: Tokens.agentUsagePadding
    readonly property var lines: AgentUsage.lines
    readonly property var phrases: Logic.summaryPhrases(AgentUsage.summary)
    readonly property string phrase: root.phrases.length > 0 ? root.phrases[root.phraseIndex % root.phrases.length] : qsTr("No activity recorded yet")
    property int phraseIndex: 0
    property double nowMs: Date.now()
    // The row the arrows move through (Return opens its agent); drawn only once a key moved it.
    property int current: 0
    property bool keyNav: false

    width: Tokens.agentUsagePopoverWidth
    focus: true
    height: Math.min(Tokens.agentUsagePopoverMaxHeight, column.implicitHeight + 2 * root.pad)
    opacity: root.panelMotion.opacity
    Accessible.role: Accessible.Window
    Accessible.name: qsTr("Agent Usage")

    Keys.onEscapePressed: Popups.close()
    // Left/Right: the previous or next status menu, as Now Playing.
    Keys.onLeftPressed: Popups.stepMenu(-1)
    Keys.onRightPressed: Popups.stepMenu(1)
    Keys.onUpPressed: root.select(root.current - 1)
    Keys.onDownPressed: root.select(root.current + 1)
    Keys.onReturnPressed: root.openCurrent()
    Keys.onEnterPressed: root.openCurrent()
    Keys.onPressed: event => {
        if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
            return;
        if (event.text === "r" || event.text === "R") {
            AgentUsage.refresh(true);
            event.accepted = true;
        } else if (event.text >= "1" && event.text <= "9" && Number(event.text) <= root.lines.length) {
            root.select(Number(event.text) - 1);
            event.accepted = true;
        }
    }

    function select(index: int): void {
        if (root.lines.length === 0)
            return;
        root.keyNav = true;
        root.current = Math.max(0, Math.min(root.lines.length - 1, index));
        const item = lineRepeater.itemAt(root.current);
        if (item)
            flick.contentY = Math.max(0, Math.min(item.y, Math.max(0, item.y + item.height - flick.height), flick.contentHeight - flick.height));
    }

    function openCurrent(): void {
        if (root.current >= 0 && root.current < root.lines.length && AgentUsage.launchLine(root.lines[root.current]))
            Popups.close();
    }

    Component.onCompleted: {
        AgentUsage.opened();
        root.nowMs = Date.now();
    }
    onPhrasesChanged: if (root.phraseIndex >= root.phrases.length)
        root.phraseIndex = 0
    onLinesChanged: if (root.current >= root.lines.length)
        root.current = Math.max(0, root.lines.length - 1)

    Timer {
        interval: Tokens.agentUsagePhraseIntervalMs
        running: root.phrases.length > 1 && !Appearance.reduceMotion
        repeat: true
        onTriggered: root.phraseIndex = (root.phraseIndex + 1) % root.phrases.length
    }

    // Reset countdowns and the last-updated line keep telling the truth while the popover sits open.
    Timer {
        interval: Tokens.agentUsageClockMs
        running: true
        repeat: true
        onTriggered: root.nowMs = Date.now()
    }

    // Swallows clicks on the popover itself (the Overlay closes on a click outside it).
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    Popover {
        anchors.fill: parent
    }

    Flickable {
        id: flick
        x: root.pad
        y: root.pad
        width: root.width - 2 * root.pad
        height: root.height - 2 * root.pad
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar {}

        FocusInView {
            view: flick
        }

        Column {
            id: column
            width: flick.width
            spacing: Tokens.spacingMd

            // Heading: the mark, the title, and the rotating summary of what the agents' tokens add up to.
            Row {
                width: parent.width
                spacing: Tokens.spacingSm

                Icon {
                    size: Tokens.agentUsageIconSize
                    anchors.verticalCenter: parent.verticalCenter
                    name: "gauge"
                }

                Column {
                    width: parent.width - Tokens.agentUsageIconSize - Tokens.spacingSm
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.spacingXs

                    Label {
                        width: parent.width
                        text: qsTr("Agent Usage")
                        font.pixelSize: Tokens.typographyTitleSize
                        font.weight: Tokens.typographyTitleWeight
                    }

                    Caption {
                        width: parent.width
                        text: root.phrase
                    }
                }
            }

            Label {
                visible: root.lines.length === 0
                width: parent.width
                text: qsTr("No subscriptions found")
                wrapMode: Text.Wrap
            }

            Repeater {
                id: lineRepeater
                model: root.lines

                delegate: Item {
                    id: lineItem
                    required property var modelData
                    required property int index

                    readonly property bool launches: Logic.launchArgv(lineItem.modelData, AgentUsage.binDir).length > 0

                    width: parent.width
                    height: lineRow.implicitHeight + 2 * Tokens.spacingXs
                    Accessible.role: Accessible.ListItem
                    Accessible.name: lineItem.modelData.providerName
                    Accessible.selected: lineItem.index === root.current
                    Accessible.focused: root.keyNav && root.activeFocus && lineItem.index === root.current

                    // The row the arrows reached, as a tint behind it (keyboard only; the pointer has the play button).
                    Rectangle {
                        anchors.fill: parent
                        radius: Tokens.radiusControl
                        color: root.keyNav && root.activeFocus && lineItem.index === root.current ? Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity) : "transparent"
                    }

                    Column {
                        id: lineRow
                        readonly property var modelData: lineItem.modelData

                        readonly property var balance: lineRow.modelData.balance
                        readonly property var spend: lineRow.modelData.spend
                        readonly property string meta: [lineRow.modelData.tierLabel, lineRow.modelData.accountName].filter(s => s !== "").join(" · ")
                        readonly property string note: [Logic.providerNote(lineRow.modelData), Logic.staleText(lineRow.modelData, root.nowMs)].filter(s => s !== "").join(" · ")

                        x: Tokens.spacingXs
                        y: Tokens.spacingXs
                        width: parent.width - 2 * Tokens.spacingXs
                        spacing: Tokens.spacingSm

                        Row {
                            width: parent.width
                            spacing: Tokens.spacingSm

                            Rectangle {
                                width: Tokens.agentUsageBadgeSize
                                height: Tokens.agentUsageBadgeSize
                                radius: Tokens.radiusSmall
                                color: Appearance.chipFill
                                anchors.verticalCenter: parent.verticalCenter

                                Text {
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: String(lineRow.modelData.providerName || "?").trim().charAt(0).toUpperCase()
                                    color: Appearance.colors.text
                                    font.family: Appearance.fontFamily
                                    font.pixelSize: Tokens.typographyBodySize
                                    font.weight: Tokens.typographyTitleWeight
                                }
                            }

                            Column {
                                width: parent.width - Tokens.agentUsageBadgeSize - Tokens.spacingSm - (openButton.visible ? openButton.width + Tokens.spacingSm : 0)
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: Tokens.spacingXs

                                Label {
                                    width: parent.width
                                    text: lineRow.modelData.providerName
                                    font.weight: Tokens.typographyTitleWeight
                                }

                                Caption {
                                    width: parent.width
                                    visible: text !== ""
                                    text: lineRow.meta
                                }
                            }

                            // Opens this subscription's coding agent in a terminal (omarchy-agent), switching to the row's
                            // account first when another one is in use.
                            ToolButton {
                                id: openButton
                                visible: lineItem.launches
                                anchors.verticalCenter: parent.verticalCenter
                                compact: true
                                iconName: "media-play"
                                accessibleName: qsTr("Open %1").arg(lineRow.modelData.providerName)
                                onClicked: {
                                    if (AgentUsage.launchLine(lineRow.modelData))
                                        Popups.close();
                                }
                            }
                        }

                        // One meter per window; a model-scoped allowance ("Fable Weekly") rides its window's row in words.
                        Repeater {
                            model: Logic.displayWindows(lineRow.modelData.limits, root.nowMs)

                            delegate: Column {
                                id: limitRow
                                required property var modelData

                                readonly property var info: Logic.limitValue({percent: limitRow.modelData.percent, title: limitRow.modelData.title, resetsAt: limitRow.modelData.resetsAt}, root.nowMs)
                                readonly property string label: limitRow.info && limitRow.info.label !== "" ? limitRow.info.label : qsTr("Limit")
                                readonly property string reset: Logic.resetText({percent: limitRow.modelData.percent, resetsAt: limitRow.modelData.resetsAt}, root.nowMs)

                                width: lineRow.width
                                spacing: Tokens.spacingXs

                                Row {
                                    width: parent.width
                                    spacing: Tokens.spacingSm

                                    Label {
                                        width: parent.width - percent.width - Tokens.spacingSm
                                        text: limitRow.label
                                    }

                                    Caption {
                                        id: percent
                                        text: qsTr("%1%").arg(Math.round((limitRow.info ? limitRow.info.percent : 0) * 100))
                                        font.features: {
                                            "tnum": 1
                                        }
                                    }
                                }

                                ProgressBar {
                                    width: parent.width
                                    from: 0
                                    to: 1
                                    value: limitRow.info ? limitRow.info.percent : 0
                                    accessibleName: qsTr("%1: %2%").arg(limitRow.label).arg(Math.round((limitRow.info ? limitRow.info.percent : 0) * 100))
                                }

                                Caption {
                                    width: parent.width
                                    visible: text !== ""
                                    text: limitRow.reset
                                    font.features: {
                                        "tnum": 1
                                    }
                                }

                                Repeater {
                                    model: limitRow.modelData.scoped

                                    delegate: Caption {
                                        required property var modelData
                                        width: limitRow.width
                                        text: Logic.scopedText(modelData, limitRow.modelData.title)
                                        font.features: {
                                            "tnum": 1
                                        }
                                    }
                                }
                            }
                        }

                        Label {
                            width: parent.width
                            visible: lineRow.balance !== null
                            text: Logic.balanceText(lineRow.balance)
                        }

                        Column {
                            width: parent.width
                            spacing: Tokens.spacingXs
                            visible: lineRow.spend !== null

                            ProgressBar {
                                width: parent.width
                                visible: lineRow.spend !== null && lineRow.spend.cap > 0
                                from: 0
                                to: 1
                                value: lineRow.spend !== null && lineRow.spend.cap > 0 ? Math.min(1, lineRow.spend.amount / lineRow.spend.cap) : 0
                                accessibleName: Logic.spendText(lineRow.spend)
                            }

                            Caption {
                                width: parent.width
                                text: Logic.spendText(lineRow.spend)
                            }
                        }

                        Caption {
                            width: parent.width
                            visible: text !== ""
                            text: lineRow.note
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }

            Caption {
                width: parent.width
                text: AgentUsage.busy ? qsTr("Updating…") : Logic.updatedText(AgentUsage.updatedAtMs, root.nowMs)
                font.features: {
                    "tnum": 1
                }
            }
        }
    }
}
