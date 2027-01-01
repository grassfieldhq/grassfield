pragma ComponentBehavior: Bound
import qs.platform
import qs.overlay.controlcenter
import qs.services
import QtQuick
import Grassfield.Ui
import "../services/StatsLogic.js" as Logic

// System Stats (docs/specs/menubar.md item 6, "System Stats"): the status item's popover under the menu bar (popup kind
// "systemstats"). One section per reading, each a title with its figure, a history graph of the last stats.historySamples
// samples and a line of detail: the processor, the graphics card (an NVIDIA card through nvidia-smi, read only here; absent without one),
// memory, network and disks; then the busiest processes, measured only while it is open, and a button that opens Activity.
// Every value is said in text; the graphs only show its course (R-8.4). The columns' headers sort the processes, by a click or
// from the keyboard. A click outside, Esc, or another bar popup closes it.
FocusScope {
    id: root

    readonly property PanelMotion panelMotion: PanelMotion {
        enter: "none"
        fades: true
    }
    readonly property real pad: Tokens.quicksettingsPadding
    readonly property var sampler: StatsSampler

    // A share (0..1) as a whole percent, in the locale's figures.
    function percent(share: real): string {
        return qsTr("%1%").arg(Math.round(Math.max(0, Math.min(1, share)) * 100).toLocaleString(Qt.locale(), "f", 0));
    }
    // Bytes in decimal units (StatsLogic.scaled), one decimal under 100.
    function bytes(n: real): string {
        const s = Logic.scaled(n);
        const v = s.value.toLocaleString(Qt.locale(), "f", s.decimals);
        switch (s.unit) {
        case "kB":
            return qsTr("%1 kB").arg(v);
        case "MB":
            return qsTr("%1 MB").arg(v);
        case "GB":
            return qsTr("%1 GB").arg(v);
        case "TB":
            return qsTr("%1 TB").arg(v);
        default:
            return qsTr("%1 B").arg(v);
        }
    }
    function perSecond(n: real): string {
        return qsTr("%1/s").arg(root.bytes(n));
    }
    function uptime(seconds: real): string {
        const minutes = Math.floor(seconds / 60);
        const days = Math.floor(minutes / 1440);
        const hours = Math.floor((minutes % 1440) / 60);
        if (days > 0)
            return qsTr("Up %n day(s), %1 h", "", days).arg(hours);
        return qsTr("Up %1 h %2 min").arg(hours).arg(minutes % 60);
    }

    width: Tokens.statsPopoverWidth
    height: column.implicitHeight + 2 * root.pad
    opacity: root.panelMotion.opacity
    Accessible.role: Accessible.Window
    Accessible.name: qsTr("System Stats")

    Keys.onEscapePressed: Popups.close()
    // Left/Right: the previous or next status menu, as Now Playing.
    Keys.onLeftPressed: Popups.stepMenu(-1)
    Keys.onRightPressed: Popups.stepMenu(1)

    // The process list's share columns (processor, and the graphics card's only while a card is read), then the memory column.
    readonly property bool showGpuShare: root.sampler.gpu !== null
    readonly property int processColumns: root.showGpuShare ? 2 : 1
    // A share column is as wide as its widest figure ("100.0%"), so the figures line up and never push the name.
    readonly property real shareWidth: Math.ceil(shareMetrics.advanceWidth)
    // The memory column (each process's resident memory and its share, "842 MB · 2.6%") is as wide as "99,999 MB · 100.0%".
    readonly property real sizeWidth: Math.ceil(sizeMetrics.advanceWidth)
    // What the share and memory columns take from the name, with their gaps.
    readonly property real columnsWidth: root.processColumns * (root.shareWidth + Tokens.spacingSm) + root.sizeWidth + Tokens.spacingSm

    // A process's memory column: its resident memory and its share of the memory.
    function memoryText(kib: var, percent: var): string {
        return qsTr("%1 · %2").arg(root.megabytes(kib)).arg(root.share(percent, 1));
    }

    // A share in percent at `decimals` places, "–" when unknown.
    function share(value: var, decimals: int): string {
        const n = Number(value);
        if (value === null || value === undefined || !isFinite(n))
            return qsTr("–");
        return qsTr("%1%").arg(n.toLocaleString(Qt.locale(), "f", decimals));
    }

    // A resident size in KiB as whole megabytes ("842 MB"), "–" when unknown.
    function megabytes(kib: var): string {
        const n = Number(kib);
        if (kib === null || kib === undefined || !isFinite(n))
            return qsTr("–");
        return qsTr("%1 MB").arg(Math.round(n / 1024).toLocaleString(Qt.locale(), "f", 0));
    }

    TextMetrics {
        id: sizeMetrics
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
        font.weight: Tokens.typographyMenuWeight
        text: root.memoryText(99999 * 1024, 100)
    }

    TextMetrics {
        id: shareMetrics
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
        font.weight: Tokens.typographyMenuWeight
        text: root.share(100, 1)
    }

    // The busiest processes are measured only while a popover shows them.
    Component.onCompleted: StatsSampler.detailUsers++
    Component.onDestruction: StatsSampler.detailUsers--

    // Swallows clicks on the popover itself (the Overlay closes on a click outside it).
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    Popover {
        anchors.fill: parent
    }

    component Section: Column {
        id: section

        property string title
        property string figure
        property string detail
        property var values: []
        property real maximum: 1

        width: parent ? parent.width : 0
        spacing: Tokens.spacingXs
        Accessible.role: Accessible.StaticText
        Accessible.name: section.detail !== "" ? qsTr("%1, %2, %3").arg(section.title).arg(section.figure).arg(section.detail) : qsTr("%1, %2").arg(section.title).arg(section.figure)

        Row {
            width: parent.width
            spacing: Tokens.spacingSm

            Label {
                width: parent.width - figureText.width - Tokens.spacingSm
                text: section.title
                font.weight: Tokens.typographyTitleWeight
            }

            Label {
                id: figureText
                text: section.figure
                font.features: {
                    "tnum": 1
                }
            }
        }

        HistoryGraph {
            width: parent.width
            height: Tokens.statsGraphHeight
            values: section.values
            maximum: section.maximum
        }

        Caption {
            width: parent.width
            visible: text !== ""
            text: section.detail
            wrapMode: Text.Wrap
            font.features: {
                "tnum": 1
            }
        }
    }

    Column {
        id: column
        x: root.pad
        y: root.pad
        width: root.width - 2 * root.pad
        spacing: Tokens.spacingMd

        Label {
            width: parent.width
            text: qsTr("System Stats")
            font.pixelSize: Tokens.typographyTitleSize
            font.weight: Tokens.typographyTitleWeight
        }

        Section {
            title: qsTr("Processor")
            figure: root.sampler.haveSample ? root.percent(root.sampler.cpu) : qsTr("…")
            values: root.sampler.cpuUserHistory.map((u, i) => u + (root.sampler.cpuSystemHistory[i] || 0))
            detail: {
                const parts = [qsTr("User %1").arg(root.percent(root.sampler.cpuUser)), qsTr("System %1").arg(root.percent(root.sampler.cpuSystem))];
                const load = root.sampler.loadAverage;
                if (load.length === 3)
                    parts.push(qsTr("Load %1").arg(load.map(v => v.toLocaleString(Qt.locale(), "f", 2)).join(" ")));
                if (root.sampler.uptimeSeconds > 0)
                    parts.push(root.uptime(root.sampler.uptimeSeconds));
                return parts.join(" · ");
            }
        }

        Section {
            visible: root.sampler.gpu !== null
            title: root.sampler.gpu !== null && root.sampler.gpu.name !== "" ? root.sampler.gpu.name : qsTr("Graphics")
            figure: root.sampler.gpu !== null ? root.percent(root.sampler.gpu.load) : ""
            values: root.sampler.gpuHistory
            detail: {
                const g = root.sampler.gpu;
                if (g === null)
                    return "";
                const parts = [];
                if (isFinite(g.memUsed) && isFinite(g.memTotal) && g.memTotal > 0)
                    parts.push(qsTr("Memory %1 of %2").arg(root.bytes(g.memUsed * 1048576)).arg(root.bytes(g.memTotal * 1048576)));
                if (isFinite(g.temperature))
                    parts.push(qsTr("%1 °C").arg(Math.round(g.temperature).toLocaleString(Qt.locale(), "f", 0)));
                if (isFinite(g.power))
                    parts.push(qsTr("%1 W").arg(Math.round(g.power).toLocaleString(Qt.locale(), "f", 0)));
                return parts.join(" · ");
            }
        }

        Section {
            title: qsTr("Memory")
            figure: root.sampler.memory !== null ? root.percent(root.sampler.memoryShare) : qsTr("…")
            values: root.sampler.memoryHistory
            detail: {
                const m = root.sampler.memory;
                if (m === null)
                    return "";
                const parts = [qsTr("%1 of %2 used").arg(root.bytes(m.used * 1024)).arg(root.bytes(m.total * 1024)), qsTr("Cached %1").arg(root.bytes(m.cached * 1024))];
                if (m.swapTotal > 0)
                    parts.push(qsTr("Swap %1").arg(root.bytes(m.swapUsed * 1024)));
                return parts.join(" · ");
            }
        }

        Section {
            title: qsTr("Network")
            figure: root.perSecond(root.sampler.netIn + root.sampler.netOut)
            values: root.sampler.netInHistory.map((v, i) => v + (root.sampler.netOutHistory[i] || 0))
            maximum: Logic.peak(root.sampler.netInHistory.map((v, i) => v + (root.sampler.netOutHistory[i] || 0)), Tokens.statsRateFloor)
            detail: qsTr("In %1 · Out %2").arg(root.perSecond(root.sampler.netIn)).arg(root.perSecond(root.sampler.netOut))
        }

        Section {
            title: qsTr("Disks")
            figure: root.perSecond(root.sampler.diskRead + root.sampler.diskWrite)
            values: root.sampler.diskReadHistory.map((v, i) => v + (root.sampler.diskWriteHistory[i] || 0))
            maximum: Logic.peak(root.sampler.diskReadHistory.map((v, i) => v + (root.sampler.diskWriteHistory[i] || 0)), Tokens.statsRateFloor)
            // Then each disk's space on its own line: "745 GB used, 188 GB free on /".
            detail: [qsTr("Read %1 · Write %2").arg(root.perSecond(root.sampler.diskRead)).arg(root.perSecond(root.sampler.diskWrite))]
                .concat(root.sampler.diskSpace.map(d => qsTr("%1 used, %2 free on %3").arg(root.bytes(d.used)).arg(root.bytes(d.free)).arg(d.mount))).join("\n")
        }

        Column {
            width: parent.width
            spacing: Tokens.spacingXs

            // The heading names the columns: each process's processor and graphics card (with a card) shares, then its memory
            // in megabytes with its share.
            Row {
                width: parent.width
                spacing: Tokens.spacingSm

                Label {
                    width: parent.width - root.columnsWidth
                    text: qsTr("Processes")
                    font.weight: Tokens.typographyTitleWeight
                }

                // A click on a column's header sorts the list by it, highest first, and again reverses it (as Activity's
                // headers): the column it is sorted by has the heavier weight, the text colour and the chevron of its
                // direction.
                Repeater {
                    model: (root.showGpuShare ? [{title: qsTranslate("SystemStatsPopover", "CPU"), key: "cpu"}, {title: qsTr("GPU"), key: "gpu"}] : [{title: qsTranslate("SystemStatsPopover", "CPU"), key: "cpu"}])
                        .concat([{title: qsTr("RAM"), key: "memory"}])

                    delegate: Item {
                        id: header
                        required property var modelData
                        required property int index
                        readonly property bool active: root.sampler.sortBy === header.modelData.key

                        width: header.index === root.processColumns ? root.sizeWidth : root.shareWidth
                        height: headerText.implicitHeight
                        anchors.bottom: parent.bottom
                        Accessible.role: Accessible.ColumnHeader
                        Accessible.name: header.modelData.title
                        Accessible.description: header.active ? (root.sampler.sortDescending ? qsTr("Sorted descending") : qsTr("Sorted ascending")) : ""
                        Accessible.onPressAction: root.sampler.sortOn(header.modelData.key)

                        activeFocusOnTab: true
                        // The ring for the keyboard only: a click does not take the focus here.
                        Keys.onSpacePressed: root.sampler.sortOn(header.modelData.key)
                        Keys.onReturnPressed: root.sampler.sortOn(header.modelData.key)
                        Keys.onEnterPressed: root.sampler.sortOn(header.modelData.key)

                        FocusRing {
                            visible: header.activeFocus
                        }

                        Caption {
                            id: headerText
                            anchors.fill: parent
                            horizontalAlignment: Text.AlignRight
                            text: header.modelData.title
                            color: header.active ? Appearance.colors.text : Appearance.colors.textSecondary
                            font.weight: header.active ? Tokens.typographyTitleWeight : Tokens.typographyMenuWeight
                        }

                        // Left of the title, which keeps the figures' right edge.
                        Icon {
                            visible: header.active
                            anchors.right: headerText.right
                            anchors.rightMargin: headerText.contentWidth + Tokens.spacingXs
                            anchors.verticalCenter: headerText.verticalCenter
                            name: "chevron-down"
                            size: Tokens.controlChevronSize
                            color: Appearance.colors.textSecondary
                            rotation: root.sampler.sortDescending ? 0 : 180
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.sampler.sortOn(header.modelData.key)
                        }
                    }
                }
            }

            Caption {
                width: parent.width
                visible: root.sampler.processes.length === 0
                text: qsTr("Measuring…")
            }

            Repeater {
                model: root.sampler.processes

                delegate: Row {
                    id: processRow
                    required property var modelData

                    readonly property string cpu: root.share(processRow.modelData.cpu, 0)
                    readonly property string gpu: root.share(processRow.modelData.gpu, 0)
                    readonly property string ram: root.memoryText(processRow.modelData.resident, processRow.modelData.memory)

                    width: parent.width
                    spacing: Tokens.spacingSm
                    Accessible.role: Accessible.StaticText
                    Accessible.name: root.showGpuShare
                        ? qsTr("%1, processor %2, graphics %3, memory %4").arg(processRow.modelData.name).arg(processRow.cpu).arg(processRow.gpu).arg(processRow.ram)
                        : qsTr("%1, processor %2, memory %3").arg(processRow.modelData.name).arg(processRow.cpu).arg(processRow.ram)

                    Label {
                        width: parent.width - root.columnsWidth
                        text: processRow.modelData.name
                        elide: Text.ElideRight
                    }

                    Repeater {
                        model: root.showGpuShare ? [processRow.cpu, processRow.gpu, processRow.ram] : [processRow.cpu, processRow.ram]

                        delegate: Caption {
                            required property string modelData
                            required property int index
                            width: index === root.processColumns ? root.sizeWidth : root.shareWidth
                            horizontalAlignment: Text.AlignRight
                            text: modelData
                            font.features: {
                                "tnum": 1
                            }
                        }
                    }
                }
            }
        }

        Button {
            text: qsTr("Open Activity")
            onClicked: {
                const entry = Apps.lookup("org.grassfield.Activity");
                Popups.close();
                if (entry)
                    Apps.launch(entry);
            }
        }
    }
}
