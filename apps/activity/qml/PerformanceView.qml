pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Performance (spec AM66, AM71, AM72; ADR-0038 g): a sidebar with one row per resource (CPU, Memory, each physical disk, each
// network interface but lo, each GPU with clients), each with a small live graph and its value; the selected one's title,
// model, large graph and figures. CPU's pop-up shows one graph overall, with each logical processor's share now as a row of
// bars under it (what the CPU Usage window showed), or one small graph per logical processor (CPU History); a GPU's row is
// what GPU History showed. Memory adds its composition bar. One of the main window's three views since the UI audit of
// 2026-12-09 (section 3, T7: five windows of their own covered the summary): Main.qml shows it from the toolbar's view
// group, the View menu and Ctrl+2 to Ctrl+5. The backend builds its data only while the view is on screen (setAuxShown).
Item {
    id: root
    // A rule or frame: one point (apps.borderWidth, ADR-0039 D5) in whole device pixels, 1 px at 1.25 where 1 pt drew a soft
    // 1.25 px (UI audit 2026-11-05 U37); 1 px at 1x and 2 px at 2x as before.
    // The window's device pixels per logical pixel, and the app border as whole device pixels (PixelGrid, ADR-0073; the screen's
    // ratio is 2 on a 1.25 output, UI audit of 2026-12-12, C2).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property real hairline: PixelGrid.stroke(Tokens.appsBorderWidth, pixelRatio)

    required property var app
    readonly property var performance: root.app.performance
    readonly property var detail: root.performance.detail
    // The tests read them.
    readonly property alias sidebar: sidebarItem
    readonly property alias cpuModePicker: cpuModePicker
    readonly property alias figures: figures
    readonly property alias usageBars: usageBars
    readonly property alias logicalTiles: tiles

    // GPU History asked for while no GPU has a client (or before the first sample that names one): the detail says so until
    // another resource is chosen, and the first GPU that comes is chosen.
    property bool gpuAsked: false
    readonly property string firstGpu: root.performance.resources.find(r => r.kind === "gpu")?.key ?? ""
    readonly property bool noGpu: root.gpuAsked && root.firstGpu === ""
    // The backend notifies every property with one signal: the selection is followed by its value.
    readonly property string selectedKey: root.performance.selected
    onSelectedKeyChanged: root.gpuAsked = false
    onFirstGpuChanged: if (root.gpuAsked && root.firstGpu !== "")
        root.performance.selected = root.firstGpu

    // On screen: the view shown in a window that is shown (not minimized, not hidden). The backend builds the sidebar, the
    // details and the GPU clients only then ("performance"), and each processor's share now only while the CPU detail draws
    // its bars ("cpuUsage"); the per-processor graphs follow the CPU pop-up's Logical Processors.
    readonly property var hostWindow: root.Window.window
    readonly property bool onScreen: root.visible && root.hostWindow !== null && root.hostWindow.visibility !== Window.Minimized
        && root.hostWindow.visibility !== Window.Hidden
    readonly property bool barsShown: root.onScreen && root.performance.selected === "cpu" && root.performance.cpuMode === "overall"
    onOnScreenChanged: root.app.setAuxShown("performance", root.onScreen)
    onBarsShownChanged: root.app.setAuxShown("cpuUsage", root.barsShown)
    Component.onCompleted: {
        root.performance.capacity = Tokens.activityHistorySamples;
        if (root.onScreen)
            root.app.setAuxShown("performance", true);
        if (root.barsShown)
            root.app.setAuxShown("cpuUsage", true);
        sidebarItem.forceActiveFocus();
    }
    Component.onDestruction: {
        root.app.setAuxShown("performance", false);
        root.app.setAuxShown("cpuUsage", false);
    }

    // Ctrl+2 to Ctrl+4 and Ctrl+5 (Main.qml): the resource and the CPU pop-up they open on. `gpu`: the first GPU with clients.
    function show(key: string, cpuMode: string): void {
        if (key === "gpu") {
            if (root.firstGpu !== "")
                root.performance.selected = root.firstGpu;
            root.gpuAsked = root.firstGpu === "";
        } else if (key !== "") {
            root.performance.selected = key;
        }
        if (cpuMode !== "")
            root.performance.cpuMode = cpuMode;
        sidebarItem.forceActiveFocus();
    }

    // The sidebar: the resources, the selected one highlighted; Up and Down move.
    ListView {
        id: sidebarItem
        objectName: "performanceSidebar"
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: Tokens.spacingSm
        // Whole device pixels (230 is 287.5 at 1.25; PixelGrid, P9).
        width: PixelGrid.snap(Tokens.activityPerformanceSidebarWidth, root.pixelRatio)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        focus: true
        activeFocusOnTab: true
        // Rows by count, not by model: the list is new at each sample and its rows (and their graphs) stay.
        model: root.performance.resources.length
        // The chosen row holds the list's focus: a screen reader says it, and each one the arrows reach (R-8.2).
        currentIndex: root.performance.resources.findIndex(r => r.key === root.performance.selected)
        highlightFollowsCurrentItem: false
        Accessible.role: Accessible.List
        Accessible.name: qsTr("Resources")

        Keys.onUpPressed: root.step(-1)
        Keys.onDownPressed: root.step(1)

        delegate: Item {
            id: resource
            required property int index
            readonly property var modelData: root.performance.resources[resource.index] ?? ({key: "", title: "", subtitle: "", value: "", graph: ({})})
            readonly property var lines: [resource.modelData.title, resource.modelData.subtitle, resource.modelData.value]
            readonly property bool chosen: root.performance.selected === resource.modelData.key
            width: sidebarItem.width
            height: Tokens.activityPerformanceSidebarRowHeight
            Accessible.role: Accessible.ListItem
            Accessible.name: resource.modelData.title + ", " + resource.modelData.value
            Accessible.selected: resource.chosen

            // The one sidebar row (SidebarRow, docs/design-system.md section 12.9; UI audit of 2026-12-12, K1: the accent only
            // with the focus, radius 6): the accent while the window is key, the inactive selection while it is not, the row
            // role's corner; this row holds a graph and three lines, so it is taller than a text row.
            SidebarRow {
                id: plate
                objectName: "performanceRow"
                anchors.fill: parent
                selected: resource.chosen
                hovered: mouse.containsMouse
            }

            Rectangle {
                id: thumb
                x: Tokens.spacingSm
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.activityPerformanceSidebarGraphWidth
                height: parent.height - 2 * Tokens.spacingSm
                radius: Tokens.radiusSmall
                color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)
                border.width: root.hairline
                border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)

                Graph {
                    anchors.fill: parent
                    anchors.margins: root.hairline
                    graph: resource.modelData.graph
                    capacity: root.performance.capacity
                }
            }

            Column {
                anchors.left: thumb.right
                anchors.leftMargin: Tokens.spacingSm
                anchors.right: parent.right
                anchors.rightMargin: Tokens.spacingSm
                anchors.verticalCenter: parent.verticalCenter

                Repeater {
                    model: 3

                    ElidedText {
                        required property int index
                        readonly property string modelData: resource.lines[index] ?? ""
                        visible: modelData !== ""
                        width: parent.width
                        textFormat: Text.PlainText
                        text: modelData
                        color: index === 0 ? plate.textColor : plate.secondaryColor
                        font.family: Appearance.fontFamily
                        font.pixelSize: index === 0 ? Tokens.typographyBodySize : Tokens.typographyCaptionSize
                        font.weight: index === 0 ? Tokens.typographyTitleWeight : Tokens.typographyMenuWeight
                    }
                }
            }

            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: {
                    sidebarItem.forceActiveFocus();
                    root.performance.selected = resource.modelData.key;
                }
            }
        }
    }

    function step(delta: int): void {
        const list = root.performance.resources;
        const at = list.findIndex(r => r.key === root.performance.selected);
        const next = Math.max(0, Math.min(list.length - 1, at + delta));
        if (next >= 0 && next < list.length)
            root.performance.selected = list[next].key;
        sidebarItem.positionViewAtIndex(next, ListView.Contain);
    }

    Rectangle {
        id: divider
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: sidebarItem.right
        anchors.leftMargin: Tokens.spacingSm
        width: root.hairline
        color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
    }

    // GPU History with no GPU in use: said in the shared state form, in the detail's place.
    StateMessage {
        objectName: "noGpu"
        anchors.left: divider.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        visible: root.noGpu
        text: qsTr("No app is using a GPU.")
    }

    Flickable {
        id: pane
        visible: !root.noGpu
        anchors.top: parent.top
        anchors.left: divider.right
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        // Room round the page for the focus ring of what stands at its edges (the view clips); the page stands where it did.
        readonly property real ringRoom: PixelGrid.ringRoom(Tokens.controlFocusOutline, Tokens.controlFocusGap, PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
        anchors.margins: Tokens.spacingMd - pane.ringRoom
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: width
        contentHeight: content.implicitHeight + 2 * pane.ringRoom

        FocusInView {
            view: pane
        }

        Column {
            id: content
            x: pane.ringRoom
            y: pane.ringRoom
            width: pane.width - 2 * pane.ringRoom
            spacing: Tokens.spacingMd

            // The title and the model's name; CPU's pop-up at the right.
            Item {
                width: parent.width
                height: Math.max(titleText.implicitHeight, cpuModePicker.visible ? cpuModePicker.implicitHeight : 0)

                Text {
                    id: titleText
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: root.detail.title || ""
                    color: Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyTitleSize
                    font.weight: Tokens.typographyTitleWeight
                }

                ElidedText {
                    anchors.left: titleText.right
                    anchors.leftMargin: Tokens.spacingMd
                    anchors.right: cpuModePicker.visible ? cpuModePicker.left : parent.right
                    anchors.rightMargin: cpuModePicker.visible ? Tokens.spacingMd : 0
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignRight
                    textFormat: Text.PlainText
                    text: root.detail.subtitle || ""
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                }

                ComboBox {
                    id: cpuModePicker
                    objectName: "cpuModePicker"
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.detail.key === "cpu"
                    accessibleName: qsTr("CPU graph")
                    model: [{id: "overall", text: qsTr("Overall Utilization")}, {id: "logical", text: qsTr("Logical Processors")}]
                    value: root.performance.cpuMode
                    onPicked: id => root.performance.cpuMode = id
                }
            }

            // The large graphs (one, or Disk's two, or a GPU's engines); CPU's logical processors as small graphs.
            Repeater {
                model: root.detail.logical ? 0 : (root.detail.graphs || []).length

                Column {
                    id: big
                    required property int index
                    readonly property var modelData: (root.detail.graphs || [])[big.index] ?? ({title: "", graph: ({})})
                    width: content.width
                    spacing: Tokens.spacingXs

                    Text {
                        textFormat: Text.PlainText
                        text: big.modelData.title
                        color: Appearance.windowSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCaptionSize
                    }

                    GraphFrame {
                        // Spec "Accessibility": the graph's name with the selected resource's value now.
                        Accessible.role: Accessible.Graphic
                        Accessible.name: big.modelData.title + ", " + ((root.performance.resources.find(r => r.key === root.performance.selected) || {}).value || "")
                        width: big.width
                        height: (root.detail.graphs || []).length > 1 ? Tokens.activityPerformanceGraphHeight / 2 : Tokens.activityPerformanceGraphHeight
                        graph: big.modelData.graph
                    }
                }
            }

            // CPU, Overall Utilization: each logical processor's share now, one bar each, System from the bottom then User
            // (what the CPU Usage window showed, AM71), under its caption.
            Column {
                id: usageBars
                objectName: "cpuBars"
                visible: root.detail.key === "cpu" && root.detail.logical !== true && root.performance.processors.length > 0
                width: content.width
                spacing: Tokens.spacingXs
                // As wide as the token, narrower when many processors share the row.
                readonly property int count: Math.max(1, root.performance.processors.length)
                readonly property real barWidth: Math.max(Tokens.appsBorderWidth, Math.min(Tokens.activityCpuUsageBarWidth, (width - (count - 1) * Tokens.activityCpuUsageGap) / count))

                Text {
                    textFormat: Text.PlainText
                    text: qsTr("CPU Usage")
                    color: Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                }

                Row {
                    id: bars
                    spacing: Tokens.activityCpuUsageGap
                    Accessible.role: Accessible.Graphic
                    Accessible.name: qsTr("CPU Usage")

                    // Repeated by count, not by model: the list is new at each sample and its bars stay.
                    Repeater {
                        model: usageBars.visible ? root.performance.processors.length : 0

                        Item {
                            id: cpuBar
                            required property int index
                            readonly property var modelData: root.performance.processors[cpuBar.index] ?? ({busy: -1, user: -1, system: -1})
                            readonly property real systemShare: Math.max(0, cpuBar.modelData.system ?? -1)
                            readonly property real busyShare: Math.max(cpuBar.systemShare, Math.min(1, Math.max(0, cpuBar.modelData.busy ?? -1)))
                            width: usageBars.barWidth
                            height: Tokens.activityPerformanceTileHeight
                            Accessible.role: Accessible.StaticText
                            Accessible.name: qsTr("Processor %1: %2%").arg(cpuBar.index + 1).arg(Math.round(cpuBar.busyShare * 100))

                            // The track, then User's share and System's under it, all with full corners (the full role).
                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)
                            }
                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: parent.height * cpuBar.busyShare
                                radius: width / 2
                                color: Appearance.colors.activityGraphUser
                            }
                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: parent.height * cpuBar.systemShare
                                radius: width / 2
                                color: Appearance.colors.activityGraphSystem
                            }
                        }
                    }
                }
            }

            Grid {
                id: tiles
                visible: root.detail.logical === true
                width: content.width
                columns: Math.max(1, Math.floor((content.width + Tokens.spacingXs) / (Tokens.activityPerformanceTileMinWidth + Tokens.spacingXs)))
                spacing: Tokens.spacingXs

                Repeater {
                    model: tiles.visible ? root.performance.processors.length : 0

                    GraphFrame {
                        id: tile
                        required property int index
                        readonly property var processor: root.performance.processors[tile.index] ?? ({busy: -1})
                        Accessible.role: Accessible.Graphic
                        Accessible.name: qsTr("Processor %1: %2%").arg(tile.index + 1).arg(Math.round(Math.max(0, tile.processor.busy) * 100))
                        width: (tiles.width - (tiles.columns - 1) * tiles.spacing) / tiles.columns
                        height: Tokens.activityPerformanceTileHeight
                        graph: tile.processor.graph ?? ({})
                    }
                }
            }

            // Memory: In Use, Compressed, Cached and Free, side by side.
            Row {
                id: bar
                visible: (root.detail.bar || []).length > 0
                width: content.width
                height: Tokens.activityPerformanceBarHeight

                Repeater {
                    model: (root.detail.bar || []).length

                    Rectangle {
                        required property int index
                        readonly property var modelData: (root.detail.bar || [])[index] ?? ({label: "", fraction: 0, color: ""})
                        width: bar.width * Math.max(0, modelData.fraction)
                        height: bar.height
                        color: modelData.color !== "" && Appearance.colors[modelData.color] !== undefined ? Appearance.colors[modelData.color]
                             : Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)
                        Accessible.role: Accessible.StaticText
                        Accessible.name: modelData.label
                    }
                }
            }

            Flow {
                id: figures
                objectName: "performanceFigures"
                // As many columns as fit, each at least the token's width.
                readonly property int columns: Math.max(1, Math.floor((width + spacing) / (Tokens.activityPerformanceFigureWidth + spacing)))
                width: content.width
                spacing: Tokens.spacingSm

                Repeater {
                    model: (root.detail.figures || []).length

                    Row {
                        id: pair
                        required property int index
                        readonly property var modelData: (root.detail.figures || [])[pair.index] ?? ({label: "", value: ""})
                        width: (figures.width - (figures.columns - 1) * figures.spacing) / figures.columns
                        spacing: Tokens.spacingSm
                        Accessible.role: Accessible.StaticText
                        Accessible.name: pair.modelData.label + " " + pair.modelData.value

                        Text {
                            width: pair.width * 0.45
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            lineHeightMode: Text.FixedHeight
                            lineHeight: Tokens.typographyBodyLineHeight
                            text: pair.modelData.label
                            color: Appearance.windowSecondary
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyBodySize
                        }
                        Text {
                            width: pair.width * 0.55 - pair.spacing
                            textFormat: Text.PlainText
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            lineHeightMode: Text.FixedHeight
                            lineHeight: Tokens.typographyBodyLineHeight
                            text: pair.modelData.value
                            color: Appearance.colors.text
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyBodySize
                            font.features: {"tnum": 1}
                        }
                    }
                }
            }
        }
    }

    // A graph on its plate, as the summary's.
    component GraphFrame: Rectangle {
        id: frame
        property var graph: ({})
        radius: Tokens.radiusControl
        color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)
        border.width: root.hairline
        border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)

        Graph {
            anchors.fill: parent
            anchors.margins: root.hairline
            graph: frame.graph
            capacity: root.performance.capacity
        }
    }
}
