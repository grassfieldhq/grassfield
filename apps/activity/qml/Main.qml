pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Activity (ADR-0038 steps 2a and 2b; spec AM1 to AM19, AM5): one window, three views chosen in the toolbar's view group
// (UI audit 2026-12-09, section 3 T7 and 5.13; owner decision Q-35): Processes, the tab's summary as a band under the toolbar
// (its graph first, then its figures) over the table of the tab's processes; Performance (AM66, with what the CPU Usage,
// CPU History and GPU History windows showed, AM71, AM72); App History (AM67). No window of its own covers the summary any
// more; Inspect keeps its windows. App windows are opaque (master-prompt 5.5). Step 2c: the Stop button and the action menu,
// Quit, Force Quit and Send Signal (AM50 to AM56). Step 2d: the Info button and Inspect's windows (AM57 to AM59).
Window {
    id: root

    // Set by the launcher (src/main.cpp).
    required property var backend
    // The registrar is there (kept up to date by src/main.cpp): the window exports its menus to the global menu bar.
    required property bool globalMenu
    // ADR-0015: this window draws its own chrome (the lights in the toolbar).
    property string gfChromeRole: "activity"
    // The tests read them.
    readonly property alias searchField: search
    readonly property alias processList: processList
    readonly property alias tabs: tabsControl
    readonly property alias summary: summary
    readonly property alias networkNote: networkNote
    readonly property alias stopButton: stopButton
    readonly property alias infoButton: infoButton
    readonly property alias moreButton: moreButton
    readonly property alias actionMenu: actionMenuItem
    readonly property alias sheets: sheetsItem
    readonly property alias tabsPopup: tabsPopup
    readonly property alias viewGroup: viewGroupItem
    // Made while shown, gone while another view is (nothing of theirs is built, read or announced meanwhile).
    readonly property PerformanceView performanceView: performanceLoader.item as PerformanceView
    readonly property AppHistoryView historyView: historyLoader.item as AppHistoryView
    // The view shown: "processes", "performance" or "history" (the toolbar's view group, the View menu, Ctrl+1 to Ctrl+6).
    property string view: "processes"
    readonly property bool processesShown: root.view === "processes"
    // The five tabs fold into one pop-up and the search field narrows where the whole toolbar would leave the title less
    // than its room (UI audit 2026-11-05 U5); measured with the unfolded widths, so folding cannot unfold it again (as Files'
    // compactViews).
    readonly property bool compactToolbar: {
        const trailing = viewGroupItem.width + actionGroup.width + tabsControl.implicitWidth + Tokens.activitySearchWidth + 3 * Tokens.windowItemsGap;
        const room = toolbar.width - toolbar.contentStart - Tokens.spacingSm - trailing - toolbar.contentEnd;
        return room < Math.min(titleText.implicitWidth, Tokens.activityToolbarTitleMinWidth);
    }

    title: qsTr("Activity")
    width: root.backend.savedWidth > 0 ? root.backend.savedWidth : Tokens.activityWindowWidth
    height: root.backend.savedHeight > 0 ? root.backend.savedHeight : Tokens.activityWindowHeight
    minimumWidth: Tokens.activityWindowMinWidth
    minimumHeight: Tokens.activityWindowMinHeight
    visible: true
    color: Appearance.colors.windowBackground

    // The view's main control takes the keyboard when the view changes (the other two take it as they are made).
    onViewChanged: if (root.view === "processes")
        root.processList.forceActiveFocus()

    // AM2: the window opens at its last size. AD17: closing it quits the app, its Inspect windows with it.
    onClosing: {
        root.backend.saveSize(root.width, root.height);
        for (const w of root.ownWindows.slice())
            w.close();
    }

    // AM57: the Inspect windows this window opened and that are still open, its transient children (as Files' Get Info).
    property var ownWindows: []
    // One of them is the key window (backend.focusWindow; never `active`: Qt reports a window and its transient children
    // active together): this window's keys and its global menu's wait meanwhile, so Ctrl+W typed there closes that window
    // alone (Files' BrowserWindow.childIsKey).
    readonly property bool childIsKey: root.backend.focusWindow !== null && root.backend.focusWindow !== undefined
        && root.ownWindows.indexOf(root.backend.focusWindow) >= 0

    // AM57: an inspection's window, made or brought forward (a second request raises it).
    function showInspection(inspection: var): void {
        for (const w of root.ownWindows) {
            if (w.inspection === inspection) {
                w.show();
                w.raise();
                w.requestActivate();
                return;
            }
        }
        const w = inspectComponent.createObject(root, {transientParent: root, app: root.backend, inspection: inspection, mainWindow: root});
        if (w) {
            root.ownWindows = root.ownWindows.concat([w]);
            w.closing.connect(() => {
                root.ownWindows = root.ownWindows.filter(o => o !== w);
                Qt.callLater(w.destroy);
            });
        }
    }

    Component {
        id: inspectComponent
        InspectWindow {}
    }

    // The views (UI audit 2026-12-09, T7: they were five windows of their own), from any of the app's windows: the window
    // comes forward on the view.
    function present(view: string): void {
        root.view = view;
        root.show();
        root.raise();
        root.requestActivate();
    }

    // Ctrl+1: Processes.
    function showMain(): void {
        root.present("processes");
    }

    // AM66 (step 4): View > Performance, Ctrl+5.
    function showPerformance(): void {
        root.present("performance");
        root.performanceView.show("", "");
    }

    // AM71, AM72 (step 5): View > CPU Usage (Ctrl+2): Performance on CPU, its overall graph with each processor's bar; CPU
    // History (Ctrl+3): CPU's logical processors, a graph each; GPU History (Ctrl+4): the first GPU in use.
    function showCpuUsage(): void {
        root.present("performance");
        root.performanceView.show("cpu", "overall");
    }
    function showCpuHistory(): void {
        root.present("performance");
        root.performanceView.show("cpu", "logical");
    }
    function showGpuHistory(): void {
        root.present("performance");
        root.performanceView.show("gpu", "");
    }
    // AM72: View > Clear CPU History (Ctrl+K).
    function clearCpuHistory(): void {
        root.backend.performance.clearCpuHistory();
    }

    // AM67 (step 4): View > App History, Ctrl+6.
    function showAppHistory(): void {
        root.present("history");
    }

    Connections {
        target: root.backend
        function onInspectRequested(inspection: var): void {
            root.showInspection(inspection);
        }
    }

    function focusSearch(): void {
        root.view = "processes";
        search.forceActiveFocus();
        search.selectAll();
    }

    function copy(): void {
        root.backend.copySelection();
    }

    function selectAll(): void {
        root.backend.table.selectAll();
    }

    // AM3, AM50, AM55: the action menu's items, as the row's context menu shows them.
    function actionItems(): var {
        const actions = root.backend.actions;
        const efficiency = root.backend.efficiency;
        const items = [
            {id: "quit", text: qsTr("Quit Process"), shortcut: "Ctrl+Alt+Q", enabled: actions.canQuit},
            {id: "inspect", text: qsTr("Inspect Process"), shortcut: "Ctrl+I", enabled: root.backend.canInspect},
            {id: "signal", text: qsTr("Send Signal to Process…"), enabled: actions.canSignal}
        ];
        // AM68: a checked item for the selected process; absent without the user manager (AM76).
        if (efficiency.supported)
            items.push({id: "efficiency", text: qsTr("Efficiency Mode"), checked: efficiency.on, enabled: efficiency.available && !efficiency.busy});
        items.push({separator: true});
        items.push({id: "copy", text: qsTr("Copy"), enabled: root.backend.table.selectedCount > 0});
        return items;
    }

    // AM68: on, the first time after its sheet (until "Don't ask again"); off at once.
    function toggleEfficiency(): void {
        const efficiency = root.backend.efficiency;
        if (!efficiency.available || efficiency.busy)
            return;
        if (efficiency.on)
            efficiency.set(false);
        else if (root.backend.askEfficiency)
            sheetsItem.openEfficiency();
        else
            efficiency.set(true);
    }

    function runAction(id: string): void {
        if (id === "quit")
            sheetsItem.openQuit();
        else if (id === "inspect")
            root.backend.inspectSelection();
        else if (id === "signal")
            sheetsItem.openSignal();
        else if (id === "efficiency")
            root.toggleEfficiency();
        else if (id === "copy")
            root.copy();
    }

    // The action menu under its button, or the context menu at the pointer (`x`, `y` in the window).
    function openActionMenu(x: real, y: real): void {
        actionMenuItem.items = root.actionItems();
        actionMenuItem.openAt(x, y);
    }

    UnifiedToolbar {
        id: toolbar
        width: parent.width
        window: root
        showTitle: false
        canMinimize: root.backend.canMinimize
        doubleClickAction: root.backend.titlebarDoubleClick

        trailing: [
            // The three views: one toolbar group of choices, the selected view its pill (docs/design-system.md section 12.9).
            ToolbarGroup {
                id: viewGroupItem
                objectName: "viewGroup"
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                Accessible.role: Accessible.Grouping
                Accessible.name: qsTr("View")

                Repeater {
                    model: [
                        {id: "processes", icon: "list", name: qsTr("Processes")},
                        {id: "performance", icon: "chart-line", name: qsTr("Performance")},
                        {id: "history", icon: "clock", name: qsTr("App History")}
                    ]

                    ToolButton {
                        id: viewButton
                        required property var modelData
                        objectName: "view-" + viewButton.modelData.id
                        capsule: true
                        checkable: true
                        radio: true
                        checked: root.view === viewButton.modelData.id
                        iconName: viewButton.modelData.icon
                        accessibleName: viewButton.modelData.name
                        onClicked: root.view = viewButton.modelData.id
                    }
                }
            },
            // AM3: Stop (Quit Process), Info (Inspect) and the action menu, one toolbar group with its dividers
            // (docs/design-system.md section 12.9). The table's: shown with the Processes view.
            ToolbarGroup {
                id: actionGroup
                visible: root.processesShown
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                Accessible.role: Accessible.Grouping
                Accessible.name: qsTr("Process actions")

                ToolButton {
                    id: stopButton
                    // The window's own tooltip names it (toolbarTip, AM3), with more than its name.
                    tooltip: ""
                    objectName: "stopButton"
                    capsule: true
                    // The one close symbol (R-4.9.2): ends the selected process; the tooltip says so.
                    iconName: "close-glyph"
                    enabled: root.backend.actions.canQuit
                    accessibleName: qsTr("Quit Process")
                    onClicked: sheetsItem.openQuit()

                    HoverHandler {
                        id: stopHover
                    }
                }

                ToolButton {
                    id: infoButton
                    // The window's own tooltip names it (toolbarTip, AM3), with more than its name.
                    tooltip: ""
                    objectName: "infoButton"
                    capsule: true
                    iconName: "info"
                    enabled: root.backend.canInspect
                    accessibleName: qsTr("Inspect Process")
                    onClicked: root.backend.inspectSelection()

                    HoverHandler {
                        id: infoHover
                    }
                }

                ToolButton {
                    id: moreButton
                    // The window's own tooltip names it (toolbarTip, AM3), with more than its name.
                    tooltip: ""
                    objectName: "moreButton"
                    capsule: true
                    iconName: "ellipsis-circle"
                    // The glyph's circle fills its 24-unit box, the neighbours' (info, stop) 20 of 24: the same drawn size.
                    glyphSize: Tokens.controlToolIconSize * 5 / 6
                    accessibleName: qsTr("Actions")
                    onClicked: {
                        const p = moreButton.mapToItem(root.contentItem, 0, moreButton.height + Tokens.spacingXs);
                        root.openActionMenu(p.x, p.y);
                    }

                    HoverHandler {
                        id: moreHover
                    }
                }
            },
            SegmentedControl {
                id: tabsControl
                objectName: "tabs"
                visible: root.processesShown && !root.compactToolbar
                // A toolbar control as tall as the groups and the search field beside it (docs/design-system.md section 12.9).
                height: Tokens.toolbarSearchHeight
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                model: root.backend.tabs.map(t => ({id: t.key, text: t.title}))
                value: root.backend.tab
                accessibleName: qsTr("Resource")
                onPicked: id => root.backend.tab = id

                HoverHandler {
                    id: tabsHover
                }
            },
            // The tabs folded (U5): the current resource on a pop-up button, its list the five tabs.
            ComboBox {
                id: tabsPopup
                objectName: "tabsPopup"
                visible: root.processesShown && root.compactToolbar
                minimumWidth: 0
                height: Tokens.toolbarSearchHeight
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                // A toolbar control never takes the focus from the table (as ToolButton).
                focusPolicy: Qt.NoFocus
                model: tabsControl.model
                value: root.backend.tab
                accessibleName: qsTr("Resource")
                onPicked: id => root.backend.tab = id

                HoverHandler {
                    id: tabsPopupHover
                }
            },
            SearchField {
                id: search
                objectName: "search"
                visible: root.processesShown
                toolbar: true
                width: root.compactToolbar ? Tokens.activitySearchCompactWidth : Tokens.activitySearchWidth
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                Accessible.name: qsTr("Search processes")
                // AM14: a live filter, no Return needed.
                onTextChanged: root.backend.search = search.text
                Keys.onDownPressed: processList.forceActiveFocus()

                HoverHandler {
                    id: searchHover
                }
            }
        ]

        // AM3: the app's name with the current view as its subtitle, in the toolbar's title place and the one title style of
        // every app (design-system §12.9).
        Column {
            x: toolbar.contentStart + Tokens.spacingSm
            width: Math.max(0, toolbar.titleEnd - x)
            anchors.verticalCenter: parent.verticalCenter
            visible: width > 0

            Text {
                id: titleText
                width: parent.width
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.title
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.windowTitleSize
                font.weight: Tokens.typographyTitleWeight
                Accessible.role: Accessible.Heading
                Accessible.name: text
            }
            Text {
                width: parent.width
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.view === "performance" ? qsTr("Performance") : root.view === "history" ? qsTr("App History") : root.backend.viewTitle
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCalloutSize
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }
        }
    }

    // Processes: the summary band under the toolbar, the table under it, the Network tab's note at the foot.
    Item {
        id: processesView
        objectName: "processesView"
        anchors.top: toolbar.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        visible: root.processesShown

        Summary {
            id: summary
            objectName: "summary"
            backend: root.backend
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: implicitHeight
        }

        ProcessList {
            id: processList
            backend: root.backend
            anchors.top: summary.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: networkNote.visible ? networkNote.top : parent.bottom
            focus: true
            // AM57: a double-click inspects the row.
            onRowActivated: row => root.backend.inspectRow(row)
            onContextMenuRequested: (x, y) => {
                const p = processList.mapToItem(root.contentItem, x, y);
                root.openActionMenu(p.x, p.y);
            }
        }

        // AM43: the Network tab's columns count TCP only; UDP shows in the totals of the summary.
        Text {
            id: networkNote
            objectName: "networkNote"
            visible: root.backend.tab === "network"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            leftPadding: Tokens.spacingLg
            rightPadding: Tokens.spacingLg
            topPadding: Tokens.spacingXs
            bottomPadding: Tokens.spacingXs
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            text: qsTr("UDP traffic, such as some video, is counted only in the totals above.")
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
        }
    }

    // Performance: the resources and their graphs (AM66, AM71, AM72).
    Loader {
        id: performanceLoader
        anchors.top: toolbar.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        active: root.view === "performance"
        sourceComponent: Component {
            PerformanceView {
                objectName: "performanceView"
                app: root.backend
            }
        }
    }

    // App History (AM67).
    Loader {
        id: historyLoader
        anchors.top: toolbar.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        active: root.view === "history"
        sourceComponent: Component {
            AppHistoryView {
                objectName: "historyView"
                app: root.backend
            }
        }
    }

    // AM3: every toolbar control has a tooltip, under it after the shared delay; declared after the list so it shows over it.
    Tooltip {
        id: toolbarTip
        objectName: "toolbarTip"
        readonly property Item over: tabsHover.hovered ? tabsControl : tabsPopupHover.hovered && !tabsPopup.open ? tabsPopup : searchHover.hovered ? search : stopHover.hovered ? stopButton
            : infoHover.hovered ? infoButton : moreHover.hovered ? moreButton : null
        readonly property point place: over ? over.mapToItem(root.contentItem, 0, over.height) : Qt.point(0, 0)
        // AM50: with another owner's process or the Kernel row selected, the Stop button says why it is off.
        text: over === tabsControl || over === tabsPopup ? qsTr("Choose the resource the table shows") : over === search ? qsTr("Search processes by name, user, command or PID")
            : over === stopButton ? (root.backend.actions.refusal !== "" ? root.backend.actions.refusal : qsTr("Quit the selected processes"))
            : over === infoButton ? qsTr("Inspect the selected process")
            : over === moreButton ? qsTr("Act on the selected processes") : ""
        shown: over !== null
        x: Math.round(Math.max(Tokens.spacingXs, Math.min(root.width - width - Tokens.spacingXs, place.x + ((over ? over.width : 0) - width) / 2)))
        y: Math.round(place.y + Tokens.spacingXs)
        z: 10
    }

    // The action menu (the "…" button) and the rows' context menu.
    MenuPopup {
        id: actionMenuItem
        objectName: "actionMenu"
        accessibleName: qsTr("Actions")
        focusBack: processList
        onChosen: id => root.runAction(id)
    }

    // AM50 to AM56: the sheets, over everything else.
    ActionSheets {
        id: sheetsItem
        objectName: "actionSheets"
        actions: root.backend.actions
        backend: root.backend
        focusBack: processList
        z: 20
    }

    // AM54: the app's own row was quit: its window closes.
    Connections {
        target: root.backend.actions
        function onCloseWindowRequested(): void {
            root.close();
        }
    }

    // ---- Appearance (grassfield.json, read by the backend) and the window's own surface.
    Binding {
        target: Appearance
        property: "windowSurface"
        value: true
    }

    Binding {
        target: Appearance
        property: "transparency"
        value: 0
    }

    Binding {
        target: Appearance
        property: "dark"
        value: root.backend.dark
    }

    Binding {
        target: Appearance
        property: "reduceMotion"
        value: root.backend.reduceMotion
    }

    Binding {
        target: Appearance
        property: "increaseContrast"
        value: root.backend.increaseContrast
    }

    Binding {
        target: Appearance
        property: "textScale"
        value: root.backend.textScale
    }

    // Density (cahier des charges R-5.4): spacing, rows, bars and icons; text keeps its size.
    Binding {
        target: Appearance
        property: "density"
        value: root.backend.density || "comfort"
    }
    // The side of the capsule (windows.controlsSide; cahier des charges R-4.1.5).
    Binding {
        target: Appearance
        property: "controlsSide"
        value: root.backend.controlsSide || "left"
    }

    Binding {
        target: Appearance
        property: "accentSetting"
        value: root.backend.accentColor
    }

    Binding {
        target: Appearance
        property: "highlightSetting"
        value: root.backend.accentHighlight
    }

    Binding {
        target: Appearance
        property: "shortcutStyle"
        value: root.backend.shortcutStyle
    }

    // ---- Menus and keyboard (spec AM6, "Keyboard"). The global menu's items carry the same shortcuts; each acts once. The
    // window keeps its own Shortcuts beside the menu's (as the Store), so every key works whatever the menu path.
    Loader {
        active: root.globalMenu
        sourceComponent: GlobalMenu {
            win: root
        }
        onItemChanged: console.info("grassfield: global menu " + (item ? "created" : "destroyed"))
    }

    // None acts while one of this window's Inspect windows is the key window (childIsKey) but Ctrl+Q, which quits the app
    // from any of them.
    component Key: Shortcut {
        property var run: null
        enabled: !root.childIsKey
        onActivated: run()
        onActivatedAmbiguously: run()
    }

    Key {
        sequence: "Ctrl+F"
        run: root.focusSearch
    }
    Key {
        sequences: [StandardKey.Copy]
        run: root.copy
    }
    Key {
        sequences: [StandardKey.SelectAll]
        run: root.selectAll
    }
    Key {
        sequence: "Ctrl+Alt+Q"
        run: () => sheetsItem.openQuit()
    }
    Key {
        sequence: "Ctrl+I"
        run: () => root.backend.inspectSelection()
    }
    Key {
        sequence: "Ctrl+W"
        run: () => root.close()
    }
    Key {
        sequence: "Ctrl+Q"
        enabled: true
        run: () => root.close()
    }
    // Spec "Keyboard": the views, from any of the app's windows (an application shortcut: an Inspect window has none of its
    // own for these keys).
    component WindowKey: Key {
        enabled: true
        context: Qt.ApplicationShortcut
    }
    WindowKey {
        sequence: "Ctrl+1"
        run: root.showMain
    }
    WindowKey {
        sequence: "Ctrl+2"
        run: root.showCpuUsage
    }
    WindowKey {
        sequence: "Ctrl+3"
        run: root.showCpuHistory
    }
    WindowKey {
        sequence: "Ctrl+4"
        run: root.showGpuHistory
    }
    WindowKey {
        sequence: "Ctrl+K"
        run: root.clearCpuHistory
    }
    WindowKey {
        sequence: "Ctrl+5"
        run: root.showPerformance
    }
    WindowKey {
        sequence: "Ctrl+6"
        run: root.showAppHistory
    }
}
