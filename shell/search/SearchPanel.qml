pragma ComponentBehavior: Bound
import qs.platform
import qs.lib
import qs.apps // layering-exception: GF-087
import qs.services
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Grassfield.Ui
import "Actions.js" as ActionsJs
import "ClipboardView.js" as ClipView
import "Details.js" as Details
import "KeyedRows.js" as KeyedRows
import "../lib/PointerGate.js" as PointerGate

// Search window, one per screen, mapped only on the controller's screen while open. Full-screen
// transparent layer-shell overlay (a click outside closes), keyboard exclusive while open. Search is Grassfield's (cahier des
// charges section 6.6, ADR-0068; docs/design-system.md section 12.8; UI audit of 2026-12-09, 5.7, owner decision Q-35): ONE panel
// of Highland Mist (the overlay class, the floating corner of the Apps panel) whose first row is the query's field, the shared
// SearchField of Apps and Settings (the field is in the panel, as in Apps, not a separate capsule above it); the chips and the
// results follow under it in the same panel, each group of results under its header at 13/600 (never a heading role: it is a
// list, R-5.3.2), each row in the type scale (body and callout). The Clipboard view (ADR-0034) uses the same field and panel:
// the clipboard symbol and "Clipboard" in the field, the More button at the field row's end, the history's rows (a thumbnail with the source app's badge, the title, the kind and time, the pin
// and copy buttons), the first-use prompt, the row menu and the More menu inside this window, and a preview panel beside it.
// Motion (docs/design-system.md section 8; PanelMotion): the panel and its preview fade in over motion.fast and leave by a fade
// where they stand over motion.normal on the exit curve (a centred panel has no edge to go back to); the window stays mapped
// through it with no input and no keys, and the compositor adds no fade of its own (windows.lua, gf-panels-no-anim). Opened
// again during the fade, it comes back from where it is. Under Reduce Motion both fades are within motion.reducedMax.
Variants {
    id: root

    required property var controller
    // The most characters of a query: every key sends the whole text to each provider (the stability audit of 2026-12-30, ST-V04:
    // a long pasted text held the shell; the calculator reads no more either, Calc.js).
    readonly property int queryMaxLength: 1024

    model: Screens.list

    // Quickshell qmltypes mark PanelWindow uncreatable (metadata quirk); suppress just this warning.
    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: win

        required property ShellScreen modelData

        readonly property bool shown: root.controller.open && root.controller.screenName === (modelData ? modelData.name : "")
        // The room the results may take: the panel at most searchMaxHeightFraction of the output, less the field's row.
        readonly property real maxResults: height * Tokens.searchMaxHeightFraction - (Tokens.searchFieldInset + Tokens.toolbarSearchHeight + Tokens.spacingSm)
        readonly property bool clipView: root.controller.clipboardView
        // The panel's way in and out: a fade in, a fade out where it stands.
        readonly property PanelMotion panelMotion: PanelMotion {
            enter: "fade"
            fades: true
            shown: win.shown
        }
        // Mapped while it holds the keyboard, through the keyboard release, and through the panel's exit.
        readonly property bool mapped: release.mapped || panelMotion.leaving

        // The open menu: "" none, "row" (a clipboard row's menu), "more" (the More button's); the row it is for; where it opens.
        property string menuKind: ""
        property var menuItem: null
        property point menuAt: Qt.point(0, 0)
        // The Actions panel of the selected row (Tab, P3b): where it hangs (the row's right side) and whether it is placed.
        property point actionsAt: Qt.point(0, 0)
        property bool actionsPlaced: false
        readonly property var menuModel: menuKind === "row" ? rowMenuModel(menuItem) : menuKind === "more" ? moreMenuModel() : []
        // What a row shows in the moment its result is gone and the row not yet removed (Search.setResults).
        readonly property var noResult: ({kind: "", key: "", title: "", subtitle: ""})

        screen: modelData
        // Mapped a moment longer than it holds the keyboard (and through the fade-out): a layer destroyed while Exclusive leaves
        // the compositor with no keyboard focus.
        visible: win.mapped
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "grassfield-search"
        // qmllint disable missing-type
        // Everything except the menu bar strip receives input while shown; nothing once it closed: the surface stays mapped
        // a moment for the keyboard release (and the fade), and a click in that moment belongs to the window under it.
        mask: win.shown ? openMask : passThrough
        BackgroundEffect.blurRegion: Appearance.effectiveTransparency > 0 && win.shown ? blur : null
        // qmllint enable missing-type

        Region {
            id: blur
            item: panel
            radius: Tokens.searchPanelRadius

            Region {
                item: preview.visible ? preview : null
                radius: Tokens.searchPanelRadius
            }

            Region {
                item: detail.visible ? detail : null
                radius: Tokens.searchPanelRadius
            }

            // Only while a menu is open: a Loader keeps its last size once it unloads.
            Region {
                item: win.menuKind !== "" ? menuLoader : null
                radius: Tokens.radiusMenu
            }
            // Paste As ›'s submenu, in the coordinates of the menu it hangs from.
            Region {
                item: win.menuKind !== "" ? (menuLoader.item as PopupMenu)?.submenuItem ?? null : null
                radius: Tokens.radiusMenu
            }

            // The Actions list's glass (the filter field above it has none).
            Region {
                item: win.actionsPlaced ? actionsLoader.glass : null
                radius: Tokens.radiusMenu
            }
        }

        Region {
            id: openMask
            width: win.width
            height: win.height

            Region {
                width: win.width
                height: Tokens.menubarHeight
                intersection: Intersection.Subtract
            }
        }

        Region {
            id: passThrough
        }

        // The screen zoom follows the keyboard here.
        ZoomFollow {
            screen: win.modelData
        }

        KeyboardRelease {
            id: release
            shown: win.shown
        }

        // How many answers there are, said once they are all there and the typing paused; the chosen one is said by its row. Say and Ask
        // are offers and no answers; a name being typed, or a question on a text or a file, looks for nothing.
        Timer {
            id: spokenCount
            interval: 700
            onTriggered: {
                const c = root.controller;
                if (!win.shown || win.clipView || c.naming || c.asking || c.query.trim() === "" || c.filesPending)
                    return;
                const none = c.nothingFound || c.groups[0].id === "elsewhere";
                field.Accessible.announce(none ? qsTr("No Results for “%1”").arg(c.query.trim()) : qsTr("%n result(s)", "", c.items.filter(it => !c.isOffer(it)).length));
            }
        }

        Connections {
            target: root.controller

            function onItemsChanged(): void {
                if (win.shown)
                    spokenCount.restart();
            }
        }

        // Whether the dictation tool is typing: its Return runs nothing.
        Dictation {
            id: dictation
            active: win.shown
        }

        // Unmapped after its fade-out: the view it showed resets now, never during the fade (U9).
        onMappedChanged: {
            if (!win.mapped)
                root.controller.released();
        }

        // Closed but still mapped (the hold): a press the compositor delivered before the empty mask landed (late whenever
        // the GUI thread was busy) is swallowed here, never handled by the result under it.
        MouseArea {
            anchors.fill: parent
            z: 1000
            visible: !win.shown
            acceptedButtons: Qt.AllButtons
        }

        // Where the pointer was last seen over a row, in the window; null until it is seen after the panel opens.
        property var pointerAt: null

        // The pointer moved over `item` (PointerGate.js): false for a row that came under a pointer at rest, which keeps the
        // selection where the keyboard put it.
        function pointerMoved(item: Item, x: real, y: real): bool {
            const at = item.mapToItem(win.contentItem, x, y);
            const moved = PointerGate.moved(win.pointerAt, at.x, at.y);
            win.pointerAt = {x: at.x, y: at.y};
            return moved;
        }

        onShownChanged: {
            closeMenu();
            if (!shown)
                win.actionsPlaced = false;
            if (shown) {
                win.pointerAt = null;
                field.text = root.controller.query;
                field.forceActiveFocus();
                firstFrame.done = false;
            }
        }

        // The Actions panel opens beside the selected row and closes with the keyboard back in the field.
        Connections {
            target: root.controller

            function onActionsOpenChanged(): void {
                if (root.controller.actionsOpen && win.shown) {
                    win.placeActions();
                } else if (win.actionsPlaced) {
                    win.actionsPlaced = false;
                    if (win.shown)
                        field.forceActiveFocus();
                }
            }
        }

        // The view changed the query (entering or leaving the Clipboard view): the field shows it again.
        Connections {
            target: root.controller

            function onQueryReset(): void {
                if (!win.shown)
                    return;
                field.text = root.controller.query;
                field.forceActiveFocus();
                // The name to start from goes as soon as the person types their own.
                if (root.controller.naming)
                    field.selectAll();
            }
        }

        // Logs open -> first rendered frame once per opening.
        Connections {
            id: firstFrame

            property bool done: true

            target: win.shown ? panel.Window.window : null

            function onFrameSwapped(): void {
                if (done)
                    return;
                done = true;
                console.info("grassfield-shell: search open->visible", Date.now() - root.controller.openStartMs, "ms");
            }
        }

        FilesFrame {
            controller: root.controller
            window: win.shown ? panel.Window.window : null
        }

        // ---- the Clipboard view's keys and menus ----

        // An action of ClipboardView.keyAction (the keyboard table of docs/specs/clipboard.md). Returns whether it was handled.
        function clipKey(action: string): bool {
            const c = root.controller;
            if (c.zone === "more") {
                // The focus ring is on the More button: Return, Space and Down open its menu; Tab and Esc go back to the field.
                if (action === "paste" || action === "preview" || action === "down") {
                    openMoreMenu();
                    return true;
                }
                c.zone = "field";
                if (action === "more" || action === "escape")
                    return true;
            }
            if (c.clipPrompt && (c.zone === "notNow" || c.zone === "allow")) {
                // The focus ring is on one of the prompt's buttons (R-8.3): Return or Space presses it, Tab goes on to the next
                // stop (Not Now, Allow, then the More button), Esc goes back to the field.
                const button = c.zone;
                if (action === "paste" || action === "preview") {
                    c.zone = "field";
                    if (button === "allow")
                        c.clipAllow();
                    else
                        c.clipNotNow();
                    return true;
                }
                if (action === "more") {
                    c.zone = button === "notNow" ? "allow" : "more";
                    return true;
                }
                c.zone = "field";
                if (action === "escape")
                    return true;
            }
            if (c.clipPrompt) {
                // The first-use prompt: Return allows (its default button), Tab reaches its buttons, Backspace and Esc act as in
                // the view.
                if (action === "paste") {
                    c.clipAllow();
                    return true;
                }
                if (action === "more") {
                    c.zone = "notNow";
                    return true;
                }
                if (action !== "leave" && action !== "escape")
                    return action !== "";
            }
            const item = c.selectedClip();
            switch (action) {
            case "paste":
                c.clipPaste(item, false);
                return true;
            case "pastePlain":
                c.clipPaste(item, true);
                return true;
            case "copy":
                c.clipCopy(item);
                return true;
            case "pin":
                c.clipTogglePin(item);
                return true;
            case "delete":
                c.clipDelete(item);
                return true;
            case "preview":
                c.clipTogglePreview();
                return true;
            case "menu":
                openRowMenuAtSelection();
                return true;
            case "leave":
                c.leaveClipboard();
                return true;
            case "up":
                c.move(-1);
                return true;
            case "down":
                c.move(1);
                return true;
            case "more":
                c.zone = "more";
                return true;
            case "escape":
                if (c.clipPreview)
                    c.closePreview();
                else if (field.text !== "")
                    field.text = "";
                else
                    c.hide();
                return true;
            }
            return false;
        }

        // An action of Details.keyAction, while the detail view is open.
        function detailKey(action: string): void {
            const c = root.controller;
            const actions = c.detail.actions;
            switch (action) {
            case "back":
                c.leaveDetail();
                return;
            case "field":
                c.ringDetail(-1);
                return;
            case "next":
                c.ringDetail(Details.stepAction(c.detailAction, actions.length, 1));
                return;
            case "previous":
                c.ringDetail(Details.stepAction(c.detailAction, actions.length, -1));
                return;
            case "press":
                c.chooseDetailAction(actions[c.detailAction]?.id ?? "");
                return;
            case "primary":
                // Nothing while an answer is awaited: a second Return, or one held down, would stop the question it has just asked.
                if (c.detail.state !== "waiting")
                    c.chooseDetailAction(actions[0]?.id ?? "");
                return;
            case "copy":
                c.chooseDetailAction("copy");
                return;
            }
            detail.scrollBy(action);
        }

        function rowMenuModel(item: var): var {
            if (!item || !item.clip)
                return [];
            const keys = root.controller.keyNames;
            const names = {
                "paste": [qsTr("Paste"), keys.enter],
                "pastePlain": [qsTr("Paste as Plain Text"), keys.shiftEnter],
                "pasteAs": [qsTr("Paste As"), ""],

                "copy": [qsTr("Copy"), "Ctrl+C"],
                "pin": [qsTr("Pin"), "Ctrl+P"],
                "unpin": [qsTr("Unpin"), "Ctrl+P"],
                "delete": [qsTr("Delete Item"), keys.ctrlBackspace]
            };
            return ClipView.menuIds(item.clip).map(id => id === "-" ? {
                    separator: true
                } : {
                    id: id,
                    text: names[id][0],
                    shortcut: names[id][1],
                    destructive: id === "delete",
                    submenu: id === "pasteAs" ? pasteAsMenuModel(item) : undefined
                });
        }

        function pasteAsMenuModel(item: var): var {
            const names = {
                "one-line": qsTr("One Line"),
                "upper": qsTr("Upper Case"),
                "lower": qsTr("Lower Case"),
                "markdown": qsTr("Markdown"),
                "json": qsTr("Indented JSON")
            };
            return ClipView.forms(item.clip).map(form => ({
                        id: "pasteAs:" + form,
                        text: names[form]
                    }));
        }

        function moreMenuModel(): var {
            return [
                {
                    // It asks first (owner decision Q-37), hence the ellipsis.
                    id: "clear",
                    text: qsTr("Clear History…"),
                    enabled: root.controller.items.some(it => it.clip && !it.clip.pinned)
                },
                {
                    separator: true
                },
                {
                    id: "settings",
                    text: qsTr("Settings…")
                }
            ];
        }

        function openRowMenu(item: var, x: real, y: real): void {
            if (!item || !item.clip || root.controller.clipPrompt)
                return;
            root.controller.closePreview();
            win.menuItem = item;
            win.menuAt = Qt.point(x, y);
            win.menuKind = "row";
        }

        // The Menu key and Shift+F10: the selected row's menu, at the row's left under its title.
        function openRowMenuAtSelection(): void {
            const c = root.controller;
            const item = c.selectedClip();
            if (!item)
                return;
            const rowItem = list.itemAtIndex(c.selected);
            const at = rowItem ? rowItem.mapToItem(win.contentItem, Tokens.searchRowTextInset - Tokens.searchRowInset, rowItem.height) : Qt.point(panel.x, panel.y);
            openRowMenu(item, at.x, at.y);
        }

        function openMoreMenu(): void {
            if (!win.clipView)
                return;
            root.controller.zone = "field";
            // Under the field's row, its right edge under the More button's (a pull-down at the row's right end).
            win.menuItem = null;
            const at = capsuleButton.mapToItem(win.contentItem, capsuleButton.width, capsuleButton.height);
            win.menuAt = Qt.point(at.x, at.y + Tokens.spacingSm);
            win.menuKind = "more";
        }

        // The row's right side, level with its top (the Actions list hangs there, spec §3.3).
        function placeActions(): void {
            const rowItem = list.itemAtIndex(root.controller.selected);
            // Anchored to the results panel's edge (the row is inset inside it), level with the row's top (under its group's
            // header when the row opens a group).
            const header = (root.controller.rowHeaders[root.controller.selected] ?? "") !== "" ? Tokens.searchGroupHeaderHeight : 0;
            const top = rowItem ? rowItem.mapToItem(win.contentItem, 0, header).y : panel.y;
            win.actionsAt = Qt.point(panel.mapToItem(win.contentItem, panel.width, 0).x + Tokens.searchActionsGap, top);
            win.actionsPlaced = true;
        }

        function closeMenu(): void {
            if (win.menuKind === "")
                return;
            win.menuKind = "";
            win.menuItem = null;
            if (win.shown)
                field.forceActiveFocus();
        }

        function applyMenu(id: string): void {
            const c = root.controller;
            const item = win.menuItem;
            closeMenu();
            if (id.startsWith("pasteAs:")) {
                c.clipPasteAs(item, id.slice("pasteAs:".length));
                return;
            }
            switch (id) {
            case "paste":
                c.clipPaste(item, false);
                return;
            case "pastePlain":
                c.clipPaste(item, true);
                return;
            case "copy":
                c.clipCopy(item);
                return;
            case "pin":
            case "unpin":
                c.clipTogglePin(item);
                return;
            case "delete":
                c.clipDelete(item);
                return;
            case "clear":
                c.clipClearHistory();
                return;
            case "settings":
                c.clipOpenSettings();
                return;
            }
        }

        // "Text · Copied 11:23", or "Copied" for a moment after a copy (CB-8).
        function clipSubtitle(info: var): string {
            if (!info || !info.clip)
                return "";
            if (root.controller.clipCopiedKey === info.key)
                return qsTranslate("SearchPanel", "Copied");
            const entry = info.clip;
            let kind;
            switch (ClipView.kindKey(entry)) {
            case "formatted":
                kind = qsTr("Formatted Text");
                break;
            case "image":
                // The title says "Image": the line tells two of them apart (audit A4-26), "PNG · 640 × 480 · Copied 08:45".
                return ClipView.imageFacts(entry).concat([clipTime(entry.copiedAt)]).join(" · ");
            case "files":
                kind = qsTr("Files");
                break;
            case "items":
                // Always two or more files (ClipboardView.kindKey): the plural alone.
                kind = qsTr("%1 Items").arg(entry.files);
                break;
            default:
                kind = qsTr("Text");
            }
            return kind + " · " + clipTime(entry.copiedAt);
        }

        // When the item was copied: the time alone today ("Copied 11:23"), the date and time before (the locale's short formats).
        function clipTime(ms: real): string {
            if (!(ms > 0))
                return qsTranslate("SearchPanel", "Copied");
            const at = new Date(ms);
            const now = new Date();
            if (at.getFullYear() === now.getFullYear() && at.getMonth() === now.getMonth() && at.getDate() === now.getDate())
                return qsTr("Copied %1").arg(Appearance.timeText(at));
            return qsTr("Copied on %1").arg(Appearance.dateTimeText(at));
        }

        // The badge of the app that was frontmost at the copy: its window class, looked up as the Dock does.
        function clipAppIcon(appClass: string): string {
            const entry = Apps.lookup(appClass);
            return ThemeIcons.appIcon(entry ? entry.icon : appClass, "application-x-executable");
        }

        // What the view says instead of rows (CB-7 and the helper's state), "" when it shows rows or the prompt.
        function clipStatusText(): string {
            const c = root.controller;
            if (c.clipPrompt || c.rows.length > 0)
                return "";
            // Plain words on the screen; the protocols the compositor lacks go to the journal (Clipboard.qml).
            if (Clipboard.state === "unsupported")
                return qsTr("Clipboard history isn’t available in this session");
            if (Clipboard.state === "dev-off")
                return qsTr("Clipboard history is off in development (set GRASSFIELD_CLIPBOARD_DISPLAY)");
            if (c.query.trim() !== "")
                return qsTr("No Results for “%1”").arg(c.query.trim());
            return qsTr("No Items");
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: root.controller.hide()
        }

        // The shape a clipboard row's picture is cut to (never drawn; one mask stretched to each thumbnail).
        Rectangle {
            id: thumbMask
            visible: false
            layer.enabled: true
            width: Tokens.searchRowIconSize
            height: Tokens.searchRowIconSize
            radius: Tokens.searchClipThumbRadius
        }

        Item {
            id: panel

            readonly property bool hasResults: root.controller.rows.length > 0
            // The field's row: the field searchFieldInset from the panel's top, spacing.sm under it to what follows.
            readonly property real fieldBlock: Tokens.searchFieldInset + field.height + Tokens.spacingSm
            // Chips need something to choose between; a lone category is the list itself.
            readonly property bool chipsShown: root.controller.chipsShown
            readonly property real chipBlock: chipsShown ? Tokens.launcherChipHeight + Tokens.searchChipBottom : 0
            // A query nothing answers (file search settled): a centred notice instead of a bare field, above the Ask row when there
            // is one.
            readonly property bool noResults: !win.clipView && root.controller.nothingFound && root.controller.query.trim() !== "" && !root.controller.filesPending
            // The Clipboard view without rows: a notice (No Items, No Results, the helper's state) or the first-use prompt.
            readonly property string clipStatus: win.clipView ? win.clipStatusText() : ""
            readonly property bool prompt: win.clipView && root.controller.clipPrompt
            readonly property bool notice: noResults || clipStatus !== ""
            // A sentence that is said is drawn, under the rows or, without any, under the field (a command's own keys on an empty Search).
            readonly property bool footer: root.controller.clipNotice !== ""
            readonly property real listTop: fieldBlock + chipBlock
            // Something under the field's row; with nothing (an empty query without chips or recents) the panel is the field's row,
            // the field as far from the panel's foot as from its top.
            readonly property bool used: chipsShown || hasResults || notice || prompt || footer

            // On the device grid (PixelGrid, ADR-0073; UI audit of 2026-12-12, P3: 169.56 px at 1080), as Apps rounds its panel.
            x: PixelGrid.snap((win.width - width) / 2, PixelGrid.ratio(win, Screen.devicePixelRatio))
            // Where Apps opens (cahier des charges section 6.9): Search and Apps are one form.
            y: PixelGrid.snap(win.height * Tokens.searchTopFraction, PixelGrid.ratio(win, Screen.devicePixelRatio))
            width: Math.min(Tokens.searchWidth, win.width - 2 * Tokens.searchEdgeMargin)
            Binding {
                target: root.controller
                property: "panelWidth"
                value: panel.width
                when: win.shown
            }
            // The height the panel glides to (the Behavior below): its Mist is judged over the panel at rest, so a keystroke
            // that changes the row count does not measure the backdrop again on every frame of the glide (audit B-03).
            readonly property real restHeight: fieldBlock + chipBlock + (hasResults ? Math.min(list.contentHeight + Tokens.spacingSm, win.maxResults - chipBlock) : 0) + (notice ? Tokens.searchEmptyHeight : 0) + (prompt ? promptBlock.implicitHeight : 0) + (footer ? footerText.height + (hasResults ? 0 : Tokens.spacingSm) : 0) + (used ? 0 : Tokens.searchFieldInset - Tokens.spacingSm)
            height: restHeight
            opacity: win.panelMotion.opacity
            Accessible.role: Accessible.Pane
            Accessible.name: win.clipView ? qsTr("Clipboard") : qsTranslate("SearchPanel", "Search")


            // Under Reduce Motion the results take their height at once (ADR-0039 step 5).
            Behavior on height {
                enabled: !Appearance.reduceMotion
                NumberAnimation {
                    duration: Appearance.duration(Tokens.motionFast)
                    // A resize: the move curve (ADR-0039 step 20).
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curve
                }
            }

            // Swallows clicks on the panel itself.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
            }

            // Search is a Mist overlay (docs/design-system.md sections 4.3 and 12.8): its panel and its preview, the floating corner.
            Material {
                mistClass: "overlay"
                anchors.fill: parent
                radius: Tokens.searchPanelRadius
                // The window covers the output, so the panel's own coordinates are the output's.
                backdropRect: Qt.rect(panel.x, panel.y, panel.width, panel.restHeight)
            }

            // The query's field, the panel's first row: the shared SearchField (its fill, its capsule, the search glyph, its clear
            // button, the placeholder in the secondary colour), as in Apps (cahier des charges section 6.9, UI audit 5.7). It keeps
            // the text focus while Search is open, so its ring stays off: the caret marks it (the zones below move a ring of their own).
            SearchField {
                id: field
                x: Tokens.searchFieldInset
                y: Tokens.searchFieldInset
                width: panel.width - 2 * Tokens.searchFieldInset - (capsuleButton.visible ? capsuleButton.width + Tokens.spacingSm : 0)
                // The Clipboard view shows the clipboard symbol in the field (M-3).
                glyph: win.clipView ? "clipboard" : root.controller.timing ? "clock" : root.controller.naming ? "pin" : root.controller.askingFile ? "document" : root.controller.askingPicture ? "capture-selection" : root.controller.asking ? "capture-text" : "search"
                // What the field is for, by name.
                readonly property var names: ({clipboard: qsTr("Clipboard"), naming: qsTr("Name of the Command"), timing: qsTr("When It Runs", "a command that runs by itself"), file: qsTr("Ask About This File"), picture: qsTr("Ask About This Picture"), text: qsTr("Ask About This Text"), search: qsTranslate("SearchPanel", "Search")})
                readonly property string what: names[win.clipView ? "clipboard" : root.controller.timing ? "timing" : root.controller.naming ? "naming" : root.controller.askingFile ? "file" : root.controller.askingPicture ? "picture" : root.controller.asking ? "text" : "search"]
                placeholderText: what
                accessibleName: what
                readonly property var hows: ({clipboard: qsTr("Type to search the clipboard history"), naming: qsTr("Return keeps the command under this name, Escape does not"), timing: qsTr("Return keeps this time, Escape does not"),
                    asking: qsTr("Return puts the question to José with what is shown beside it"), search: qsTr("Type to search apps, files, calculations and commands")})
                Accessible.description: hows[win.clipView ? "clipboard" : root.controller.timing ? "timing" : root.controller.naming ? "naming" : root.controller.asking ? "asking" : "search"]
                focus: true
                focusRing: false
                maximumLength: root.queryMaxLength
                // Esc is one of the keys below: it leaves the chips, the detail view or the preview before it clears the text.
                escapeClears: false
                // No blinking caret in the visual fixture: a captured frame must not depend on the blink phase.
                cursorVisible: activeFocus && !VisualFixtures.active

                onTextChanged: {
                    if (!win.shown)
                        return;
                    root.controller.keyStartMs = Date.now();
                    root.controller.setQuery(text);
                    root.controller.keyStartMs = 0;
                }

                Keys.onPressed: event => {
                    const c = root.controller;
                    const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
                    // Dictation types the words here; a Return it sends with them runs nothing (Dictation.js).
                    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && dictation.holdsReturn()) {
                        event.accepted = true;
                        return;
                    }
                    // The Clipboard view has its own keys (ClipboardView.keyAction); a key it does not use types into the field.
                    if (c.clipboardView) {
                        const action = ClipView.keyAction(event.key, event.modifiers, field.text === "", field.selectedText !== "");
                        event.accepted = win.clipKey(action);
                        return;
                    }
                    // ⌘4 (Super+4, forwarded as Ctrl+4): the Clipboard view (M-1).
                    if (ClipView.opensView(event.key, event.modifiers, event.nativeScanCode)) {
                        c.enterClipboard();
                        event.accepted = true;
                        return;
                    }
                    // The detail view has its own keys (Details.keyAction); a key it does not use types into the field.
                    if (c.detail !== null) {
                        // Backspace held down over the question does not go on to close the text it is about.
                        const back = field.text === "" && !(c.asking && c.details.length === 1);
                        const act = Details.keyAction(event.key, event.modifiers, back, field.selectedText !== "", c.zone === "detail");
                        if (act !== "") {
                            // A key held down since the row does not press what came meanwhile.
                            if (!event.isAutoRepeat || act !== "primary" && act !== "press")
                                win.detailKey(act);
                            event.accepted = true;
                            return;
                        }
                    }
                    event.accepted = true;
                    // The chips hold the keyboard reach (the field keeps the text focus): they take their keys first, and
                    // a key they do not know leaves them and acts on the field as usual.
                    if (c.zone === "chips") {
                        const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
                        const actions = {};
                        actions[Qt.Key_Tab] = shift ? "prev" : "next";
                        actions[Qt.Key_Backtab] = "prev";
                        actions[Qt.Key_Left] = "left";
                        actions[Qt.Key_Right] = "right";
                        actions[Qt.Key_Home] = "home";
                        actions[Qt.Key_End] = "end";
                        actions[Qt.Key_Escape] = "escape";
                        actions[Qt.Key_Space] = "activate";
                        actions[Qt.Key_Return] = "activate";
                        actions[Qt.Key_Enter] = "activate";
                        if (c.chipKey(actions[event.key] ?? "other"))
                            return;
                    }
                    // The keys of the results view (Actions.js): Tab opens Actions, Shift+Tab reaches the chips, Page Down and
                    // Page Up (Ctrl+Down, Ctrl+Up) move between the groups.
                    switch (ActionsJs.keyAction(event.key, event.modifiers, event.nativeScanCode)) {
                    case "actions":
                        c.openActions();
                        return;
                    case "chips":
                        c.enterChips();
                        return;
                    case "groupNext":
                        c.moveGroup(1);
                        return;
                    case "groupPrev":
                        c.moveGroup(-1);
                        return;
                    }
                    switch (event.key) {
                    case Qt.Key_Down:
                        c.move(1);
                        break;
                    case Qt.Key_Up:
                        c.move(-1);
                        break;
                    case Qt.Key_Return:
                    case Qt.Key_Enter:
                        c.activateSelected(ctrl);
                        break;
                    case Qt.Key_Escape:
                        if (c.naming)
                            c.cancelNaming();
                        else if (field.text !== "")
                            field.text = "";
                        else
                            c.hide();
                        break;
                    default:
                        // A Super or Alt chord the palette does not handle is not text ("Super+K" must not type a "k");
                        // Ctrl keeps the field's own editing keys (Ctrl+A, Ctrl+C, Ctrl+V, ...).
                        event.accepted = (event.modifiers & (Qt.MetaModifier | Qt.AltModifier)) !== 0;
                    }
                }
            }

            // At the field row's end: the Clipboard button while the field is empty (M-1), the More button in the Clipboard view
            // (M-8, its menu: Clear History, Settings…).
            Item {
                id: capsuleButton

                readonly property bool more: win.clipView
                readonly property bool focused: more && root.controller.zone === "more"

                // At the row's end, the field's inset from the panel's edge, on the field's middle; the hit target reaches
                // density.minHit round the glyph (R-5.4.3).
                x: panel.width - Tokens.searchFieldInset - width
                y: field.y + (field.height - height) / 2
                width: Math.max(Tokens.searchClipMoreSize, Tokens.searchClipMoreHit)
                height: width
                visible: more || field.text === "" && !root.controller.naming && !root.controller.asking
                Accessible.role: Accessible.Button  // button-ok: the field's end button, its focus the controller's zone
                Accessible.name: more ? qsTr("More") : qsTr("Clipboard")
                Accessible.focused: focused
                Accessible.onPressAction: if (capsuleButton.visible)
                    capsuleButton.press()

                function press(): void {
                    if (more)
                        win.openMoreMenu();
                    else
                        root.controller.enterClipboard();
                }

                Icon {
                    followsText: false
                    anchors.centerIn: parent
                    size: Tokens.searchClipMoreSize
                    name: capsuleButton.more ? "ellipsis-circle" : "clipboard"
                    color: buttonMouse.containsMouse ? Appearance.colors.text : Appearance.colors.textSecondary

                    // The hover shows at once and fades out (docs/design-system.md section 8).
                    Behavior on color {
                        id: hoverFade
                        // Not while the appearance changes: the control changes with its window, in one frame (UI audit of 2026-12-12, M1).
                        enabled: !Appearance.switching
                        ColorAnimation {
                            duration: Qt.colorEqual(hoverFade.targetValue, Appearance.colors.text) ? 0 : Appearance.duration(Tokens.motionFast)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.curve
                        }
                    }
                }

                // The shared ring 3 px outside the button (R-8.3): the "more" zone is reached by Tab only, so it is keyboard focus.
                FocusRing {
                    shapeRadius: capsuleButton.width / 2
                    visible: capsuleButton.focused
                }

                MouseArea {
                    id: buttonMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    onClicked: capsuleButton.press()
                }
            }

            // What stands under the field's row, cut to the panel: while its height glides to new results nothing is drawn below its edge,
            // on the bare wallpaper (audit L-11).
            Item {
                id: under
                objectName: "searchUnder"
                anchors.fill: parent
                clip: true

                // Filter chips. The field keeps the text focus; Tab past the last result group (Shift+Tab before the first) moves
                // the focus ring to the chips, Left/Right move along them, Space or Return selects, Esc or Tab leaves.
                Flickable {  // focus-ok: a row of chips, which goes to the one chosen
                    id: chipFlick
                    // Room round the chips for the focus ring outside them (the row clips).
                    readonly property real ringRoom: PixelGrid.ringRoom(Tokens.controlFocusOutline, Tokens.controlFocusGap, PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
                    visible: panel.chipsShown
                    x: Tokens.searchFieldInset - chipFlick.ringRoom
                    y: panel.fieldBlock - chipFlick.ringRoom
                    width: panel.width - 2 * Tokens.searchFieldInset + 2 * chipFlick.ringRoom
                    height: Tokens.launcherChipHeight + 2 * chipFlick.ringRoom
                    contentWidth: chipRow.width + 2 * chipFlick.ringRoom
                    contentHeight: height
                    clip: true
                    flickableDirection: Flickable.HorizontalFlick
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentWidth > width
                    Accessible.role: Accessible.Pane
                    Accessible.name: qsTr("Filters")

                    Row {
                        id: chipRow
                        x: chipFlick.ringRoom
                        y: chipFlick.ringRoom
                        spacing: Tokens.launcherChipGap

                        Repeater {
                            model: root.controller.chips

                            AppsChip {
                                required property string modelData
                                required property int index

                                label: root.controller.chipLabels[modelData]
                                focused: root.controller.zone === "chips" && root.controller.chipIndex === index
                                active: root.controller.filter === modelData
                                onClicked: {
                                    root.controller.leaveChips();
                                    root.controller.toggleFilter(modelData);
                                }
                                onFocusedChanged: {
                                    if (focused)
                                        chipFlick.contentX = Math.max(0, Math.min(chipFlick.contentWidth - chipFlick.width, x + width / 2 - chipFlick.width / 2));
                                }
                            }
                        }
                    }
                }

                ElidedText {
                    id: emptyNotice
                    visible: panel.notice
                    x: Tokens.searchFieldInset
                    y: panel.fieldBlock + panel.chipBlock
                    width: panel.width - 2 * Tokens.searchFieldInset
                    height: Tokens.searchEmptyHeight
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: win.clipView ? Text.ElideRight : Text.ElideMiddle
                    // The Clipboard view's notices may take two lines; Search's own notice keeps one.
                    maximumLineCount: win.clipView ? 2 : 1
                    wrapMode: win.clipView ? Text.WordWrap : Text.NoWrap
                    lineHeightMode: Text.FixedHeight
                    lineHeight: Tokens.typographyTitleLineHeight
                    textFormat: Text.PlainText
                    text: win.clipView ? panel.clipStatus : qsTr("No Results for “%1”").arg(root.controller.query.trim())
                    color: Appearance.colors.textSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyTitleSize
                    font.weight: Tokens.typographySmallWeight
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text
                }

                // The first visit while the history is off (CB-6, docs/specs/clipboard.md): "Not Now" leaves it off, "Allow" turns it on.
                Column {
                    id: promptBlock
                    visible: panel.prompt
                    x: Tokens.searchClipPromptPadding
                    y: panel.fieldBlock + panel.chipBlock
                    width: panel.width - 2 * Tokens.searchClipPromptPadding
                    spacing: Tokens.spacingMd
                    topPadding: Tokens.searchClipPromptPadding
                    bottomPadding: Tokens.searchClipPromptPadding
                    Accessible.role: Accessible.AlertMessage
                    Accessible.name: promptTitle.text

                    Text {
                        id: promptTitle
                        width: parent.width
                        text: qsTr("Allow results from the clipboard in Search?")
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.typographyTitleLineHeight
                        color: Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyTitleSize
                        font.weight: Tokens.typographyMenuWeight
                    }

                    Text {
                        width: parent.width
                        text: qsTr("Personal and sensitive information may appear in the results. You can change this at any time in Search settings.")
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.typographyBodyLineHeight
                        color: Appearance.colors.textSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyBodySize
                    }

                    // The field keeps the text focus; Tab brings the keyboard ring to Not Now, then Allow (the "notNow" and "allow"
                    // zones, clipKey), Return or Space presses the one ringed (R-8.3).
                    Row {
                        anchors.right: parent.right
                        spacing: Tokens.spacingSm

                        Button {
                            id: notNowButton
                            objectName: "clipNotNow"
                            readonly property bool ringed: root.controller.zone === "notNow"
                            text: qsTr("Not Now")
                            focusPolicy: Qt.NoFocus
                            Accessible.focused: ringed
                            onClicked: root.controller.clipNotNow()

                            FocusRing {
                                shapeRadius: notNowButton.shapeRadius
                                visible: notNowButton.ringed
                            }
                        }

                        Button {
                            id: allowButton
                            objectName: "clipAllow"
                            readonly property bool ringed: root.controller.zone === "allow"
                            text: qsTr("Allow")
                            primary: true
                            focusPolicy: Qt.NoFocus
                            Accessible.focused: ringed
                            onClicked: root.controller.clipAllow()

                            FocusRing {
                                shapeRadius: allowButton.shapeRadius
                                visible: allowButton.ringed
                            }
                        }
                    }
                }

                ListView {  // focus-ok: the keyboard stays in the field
                    id: list
                    x: Tokens.searchRowInset
                    y: panel.listTop + (panel.notice ? Tokens.searchEmptyHeight : 0)
                    width: panel.width - 2 * Tokens.searchRowInset
                    height: Math.max(0, panel.height - y - Tokens.spacingSm - (panel.footer ? footerText.height : 0))
                    visible: panel.hasResults
                    clip: true
                    interactive: contentHeight > height
                    boundsBehavior: Flickable.StopAtBounds
                    // Keyed rows updated in place (Search.rowModel, audit B-05): a result that stays keeps its delegate while the
                    // query changes. One row per result (no group headers): the row index is the result index.
                    model: root.controller.rowModel
                    currentIndex: root.controller.selected
                    onCurrentIndexChanged: {
                        if (currentIndex < 0)
                            return;
                        const jump = root.controller.groupJump;
                        root.controller.groupJump = false;
                        const bottom = KeyedRows.rowBottom(root.controller.rowHeaders, currentIndex, Tokens.searchRowHeight, Tokens.searchGroupHeaderHeight);
                        if (bottom >= 0 && bottom <= height)
                            // The row is in the first screenful (the Best Result and the first group included): show the top, so a
                            // move between groups never scrolls the Best Result row out of view.
                            positionViewAtBeginning();
                        else if (jump)
                            // Page Down / Page Up: the group's first row, its header with it, goes to the top: the group is seen
                            // from its start.
                            positionViewAtIndex(currentIndex, ListView.Beginning);
                        else
                            positionViewAtIndex(currentIndex, ListView.Contain);
                    }

                    // One row per result; the first row of a group draws the group's header above itself (13/600 in the secondary
                    // colour, docs/design-system.md sections 5 and 12.8), its title in the body role and its line under it in the
                    // callout role (the type scale, UI audit 5.7). The selected row is a neutral fill under the ordinary text colours
                    // (inside the A2 material fill overlay, tests/visual/test_contrast_tokens.py) with the selection ring, concentric
                    // with the panel.
                    delegate: Item {
                        id: row

                        required property string key
                        required property int itemIndex
                        required property int index
                        required property string header

                        readonly property real headerSpace: header !== "" ? Tokens.searchGroupHeaderHeight : 0
                        readonly property bool selected: itemIndex === root.controller.selected
                        // The result this row shows; a placeholder in the moment the results and the rows are not yet in step.
                        readonly property var info: root.controller.items[itemIndex] ?? win.noResult
                        readonly property var entry: info.kind === "clip" ? info.clip : null
                        // The pin and copy buttons show on the selected or hovered row; a pinned row always shows its filled pin.
                        readonly property bool buttons: entry !== null && (selected || rowMouse.containsMouse)
                        readonly property string subtitle: entry !== null ? win.clipSubtitle(info) : info.subtitle
                        // The group the row belongs to, said with the row (a screen reader reads the header once, the group on each row).
                        readonly property string groupTitle: entry !== null ? "" : (root.controller.groups.find(g => g.id === info.groupId)?.title ?? "")

                        width: list.width
                        height: headerSpace + Tokens.searchRowHeight
                        Accessible.role: Accessible.ListItem
                        // The field keeps the keyboard, so the chosen row says it is the focused one: a screen reader then reads it at each
                        // Down and Up (audit A8-02). Its name, then its line and its group.
                        Accessible.name: info.title + (entry !== null && entry.pinned ? ", " + qsTr("Pinned") : "")
                        Accessible.description: [row.subtitle, row.groupTitle].filter(t => t !== "").join(", ")
                        Accessible.selected: selected
                        Accessible.focused: selected && win.shown && root.controller.zone === "field"
                        Accessible.onPressAction: root.controller.activate(info, false)

                        // The group's header (cahier des charges section 6.6): never a heading role (R-5.3.2), level with the icons.
                        ElidedText {
                            visible: row.header !== ""
                            x: Tokens.searchRowIconInset - Tokens.searchRowInset
                            width: row.width - x - Tokens.spacingMd
                            height: row.headerSpace
                            bottomPadding: Tokens.spacingXs
                            verticalAlignment: Text.AlignBottom
                            text: row.header
                            textFormat: Text.PlainText
                            maximumLineCount: 1
                            color: Appearance.colors.text
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyHeadlineSize
                            font.weight: Tokens.typographyTitleWeight
                            font.variableAxes: Appearance.axes(Tokens.typographyHeadlineSize)
                            Accessible.role: Accessible.Heading
                            Accessible.name: text
                        }

                        // The row itself, under its header.
                        Item {
                            id: body
                            y: row.headerSpace
                            width: row.width
                            height: Tokens.searchRowHeight

                            // The selected row: the neutral fill and the one selection ring (UI audit 5.7: the fill alone was about
                            // 1.14:1), inside the row so it never covers its neighbours, in the horizon line's colour where it holds
                            // 3.5:1 on the panel's Mist, else the text colour (SelectionRing, the Overview's and the switcher's).
                            Rectangle {
                                objectName: "searchSelection"
                                visible: row.selected
                                anchors.fill: parent
                                radius: Tokens.searchRowRadius
                                color: Appearance.withAlpha(Appearance.colors.fill, Tokens.searchSelectionFillOpacity)

                                // While the detail view is open, Return and the arrows are its own: the row keeps its fill, the
                                // place it opened from, and the ring goes (one target for Return at a time).
                                SelectionRing {
                                    visible: root.controller.detail === null
                                    inside: true
                                    shapeRadius: Tokens.searchRowRadius
                                }
                            }

                            Item {
                                id: iconBox
                                x: Tokens.searchRowIconInset - Tokens.searchRowInset
                                anchors.verticalCenter: parent.verticalCenter
                                width: Tokens.searchRowIconSize
                                height: Tokens.searchRowIconSize

                                TintedIcon {
                                    anchors.fill: parent
                                    size: Tokens.searchRowIconSize
                                    oversample: Tokens.searchIconOversample
                                    visible: row.info.iconSource !== undefined && !filePicture.visible
                                    source: row.info.iconSource === undefined ? "" : (row.info.appIcon !== undefined ? ThemeIcons.appIcon(row.info.appIcon, "application-x-executable") : row.info.iconSource)
                                    fallback: row.info.appIcon !== undefined ? "app" : ""
                                    fallbackLabel: row.info.appName ?? row.info.title ?? ""
                                    asynchronous: true
                                }

                                Icon {
                                    followsText: false
                                    anchors.centerIn: parent
                                    visible: row.info.glyph !== undefined
                                    size: Tokens.searchRowIconSize * Tokens.searchGlyphScale
                                    name: row.info.glyph !== undefined ? row.info.glyph : ""
                                    color: Appearance.colors.text
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    visible: row.info.badge !== undefined
                                    radius: Tokens.radiusControl
                                    color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)

                                    Text {
                                        anchors.centerIn: parent
                                        text: row.info.badge !== undefined ? row.info.badge : ""
                                        textFormat: Text.PlainText
                                        color: Appearance.colors.text
                                        font.family: Appearance.fontFamily
                                        font.pixelSize: Tokens.typographyTitleSize
                                    }
                                }

                                // A picture found by its name shows itself, whole, as on the desktop (its icon until it is read, and when it
                                // cannot be).
                                Image {
                                    id: filePicture
                                    objectName: "filePicture"
                                    anchors.fill: parent
                                    visible: status === Image.Ready
                                    readonly property string content: (row.info.picture ?? "") !== "" ? ThemeIcons.pictureContent(row.info.picture, row.info.stamp) : ""
                                    source: (row.info.picture ?? "") !== "" ? ThemeIcons.fileSource(row.info.picture) : ""
                                    sourceSize.width: Tokens.searchRowIconSize * Tokens.searchIconOversample
                                    sourceSize.height: Tokens.searchRowIconSize * Tokens.searchIconOversample
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                    cache: false
                                    smooth: true
                                }

                                // What only a clipboard row shows here. Every other row is made without it: rows are made again at each
                                // search, and these parts were half of their cost (gate P4).
                                Loader {
                                    anchors.fill: parent
                                    active: row.entry !== null

                                    sourceComponent: Item {
                                        // A clipboard item's thumbnail (M-4): a page with the text, the picture (made by the helper's worker), or
                                        // the files' glyph. The page and the picture take the picture role's corner at this size (radius.control
                                        // under 64 px, docs/design-system.md section 6.1).
                                        Rectangle {
                                            id: page
                                            anchors.centerIn: parent
                                            width: Tokens.searchClipPageWidth
                                            height: Tokens.searchRowIconSize
                                            visible: row.entry !== null && row.entry.kind === "text"
                                            radius: Tokens.searchClipThumbRadius
                                            color: Appearance.colors.windowBackground
                                            border.width: Tokens.searchClipPageBorder
                                            border.color: Appearance.withAlpha(Appearance.colors.text, Tokens.materialFillOpacity)
                                            clip: true

                                            Text {
                                                anchors.fill: parent
                                                anchors.margins: Tokens.searchClipPageInset
                                                text: row.entry !== null ? row.entry.excerpt : ""
                                                textFormat: Text.PlainText
                                                wrapMode: Text.WrapAnywhere // line-height-ok: a texture of tiny text standing for the page (search.clipPageTextSize), not lines to read
                                                elide: Text.ElideRight
                                                color: Appearance.colors.textSecondary
                                                font.family: Appearance.fontFamily
                                                font.pixelSize: Tokens.searchClipPageTextSize
                                            }
                                        }

                                        // The picture fills the tile, cropped and cut to the corner (one shared mask, thumbMask).
                                        Item {
                                            id: picture
                                            objectName: "clipThumbnail"
                                            anchors.fill: parent
                                            visible: row.entry !== null && row.entry.kind === "image" && row.entry.thumbnail !== ""
                                            layer.enabled: visible
                                            layer.effect: MultiEffect {
                                                maskEnabled: true
                                                maskSource: thumbMask
                                            }

                                            Image {
                                                anchors.fill: parent
                                                source: picture.visible ? "file://" + row.entry.thumbnail : ""
                                                sourceSize.width: Tokens.searchRowIconSize * Tokens.searchIconOversample
                                                sourceSize.height: Tokens.searchRowIconSize * Tokens.searchIconOversample
                                                fillMode: Image.PreserveAspectCrop
                                                asynchronous: true
                                                cache: false
                                            }
                                        }

                                        Icon {
                                            followsText: false
                                            anchors.centerIn: parent
                                            visible: row.entry !== null && (row.entry.kind === "files" || (row.entry.kind === "image" && row.entry.thumbnail === ""))
                                            size: Tokens.searchRowIconSize * Tokens.searchGlyphScale
                                            name: row.entry !== null && row.entry.kind === "files" ? "folder" : "document"
                                            color: Appearance.colors.text
                                        }

                                        // The source app's icon as a badge at the thumbnail's bottom right (M-4; Wayland names no copier: the app
                                        // that was frontmost, ADR-0034 §3).
                                        TintedIcon {
                                            x: parent.width - width + Tokens.searchClipBadgeOverhang
                                            y: parent.height - height + Tokens.searchClipBadgeOverhang
                                            width: Tokens.searchClipBadgeSize
                                            height: Tokens.searchClipBadgeSize
                                            size: Tokens.searchClipBadgeSize
                                            oversample: Tokens.searchIconOversample
                                            visible: row.entry !== null && row.entry.app !== ""
                                            source: visible ? win.clipAppIcon(row.entry.app) : ""
                                            asynchronous: true
                                        }
                                    }
                                }
                            }

                            Column {
                                anchors {
                                    left: parent.left
                                    leftMargin: Tokens.searchRowTextInset - Tokens.searchRowInset
                                    right: parent.right
                                    rightMargin: row.entry !== null ? clipButtons.width + Tokens.searchClipButtonInset + Tokens.spacingSm : Tokens.spacingMd
                                    verticalCenter: parent.verticalCenter
                                }

                                ElidedText {
                                    width: parent.width
                                    text: row.info.title
                                    Accessible.ignored: true // the row says it
                                    textFormat: Text.PlainText
                                    maximumLineCount: 1
                                    color: Appearance.colors.text
                                    font.family: Appearance.fontFamily
                                    font.pixelSize: Tokens.searchTitleSize
                                    font.variableAxes: Appearance.axes(Tokens.searchTitleSize)
                                    font.weight: Tokens.typographyMenuWeight
                                }

                                ElidedText {
                                    width: parent.width
                                    text: row.subtitle
                                    Accessible.ignored: true
                                    textFormat: Text.PlainText
                                    elide: Text.ElideMiddle
                                    color: Appearance.colors.textSecondary
                                    font.family: Appearance.fontFamily
                                    font.pixelSize: Tokens.searchSubtitleSize
                                    font.variableAxes: Appearance.axes(Tokens.searchSubtitleSize)
                                }
                            }

                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                // A secondary click opens a clipboard row's menu; Search's other rows take the primary button only.
                                acceptedButtons: row.entry !== null ? Qt.LeftButton | Qt.RightButton : Qt.LeftButton
                                // The selection follows the pointer when it moves, not a row that comes under it at rest.
                                onPositionChanged: mouse => {
                                    if (win.pointerMoved(rowMouse, mouse.x, mouse.y))
                                        root.controller.selected = row.itemIndex;
                                }
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) {
                                        root.controller.selected = row.itemIndex;
                                        const at = rowMouse.mapToItem(win.contentItem, mouse.x, mouse.y);
                                        win.openRowMenu(row.info, at.x, at.y);
                                        return;
                                    }
                                    root.controller.activate(row.info, false);
                                }
                            }

                            // The pin button (Grassfield: Windows' pin) and the round copy button at the row's right (M-4, M-5).
                            Loader {
                                id: clipButtons
                                active: row.entry !== null
                                anchors.right: parent.right
                                anchors.rightMargin: Tokens.searchClipButtonInset
                                anchors.verticalCenter: parent.verticalCenter

                                sourceComponent: Row {
                                    spacing: Tokens.searchClipButtonGap

                                    Repeater {
                                        model: ["pin", "copy"]

                                        // Pin and Copy: the shared compact icon button, round (UI audit of 2026-12-12, K3 and K14: 26 px discs
                                        // of their own). The keyboard reaches them through the row (the controller), never by Tab.
                                        ToolButton {
                                            id: clipButton

                                            required property string modelData

                                            readonly property bool pin: modelData === "pin"
                                            readonly property bool pinned: row.entry !== null && row.entry.pinned === true

                                            // A pinned row shows its pin even when neither selected nor hovered.
                                            readonly property bool shown: row.buttons || (pin && pinned)

                                            compact: true
                                            capsule: true
                                            dimsWithWindow: false
                                            focusPolicy: Qt.NoFocus
                                            enabled: clipButton.shown
                                            // The button and its glyph fade in and out with the hover and the selection (docs/design-system.md
                                            // section 8); a press acts at once.
                                            opacity: shown ? 1 : 0
                                            iconName: pin ? (pinned ? "pin-fill" : "pin") : "copy"
                                            accessibleName: pin ? (pinned ? qsTr("Unpin") : qsTr("Pin")) : qsTr("Copy")
                                            onClicked: clipButton.press()

                                            Behavior on opacity {
                                                NumberAnimation {
                                                    duration: Appearance.duration(Tokens.motionFast)
                                                    easing.type: Easing.BezierSpline
                                                    easing.bezierCurve: Appearance.curve
                                                }
                                            }

                                            function press(): void {
                                                if (pin)
                                                    root.controller.clipTogglePin(row.info);
                                                else
                                                    root.controller.clipCopy(row.info);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // A short notice under the rows ("Pinned items are full", CB-15).
                Text {
                    id: footerText
                    visible: panel.footer
                    x: Tokens.searchFieldInset
                    y: panel.height - height - Tokens.spacingSm
                    width: panel.width - 2 * Tokens.searchFieldInset
                    // Two lines at most (the French refusal is longer than one); the footer grows with the text, whole pixels.
                    height: Math.max(Tokens.searchClipButtonSize, Math.ceil(contentHeight))
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    textFormat: Text.PlainText
                    text: root.controller.clipNotice
                    wrapMode: Text.Wrap
                    lineHeightMode: Text.FixedHeight
                    lineHeight: Tokens.typographyCalloutLineHeight
                    maximumLineCount: 2
                    // Said in the dev status so that the nested test proves the whole notice shows. Only the screen Search is shown on
                    // writes it (a hidden panel of another screen lays the text out at a stale width).
                    readonly property bool cut: win.shown && visible && truncated
                    onCutChanged: if (win.shown || !root.controller.open)
                        root.controller.noticeTruncated = cut
                    // The painted text's rectangle in the window (logical px): the footer centres its lines in its own box.
                    readonly property rect paintRect: {
                        // mapToItem does not track movement: the geometry it depends on is read here so the binding re-runs.
                        const deps = [x, y, width, height, panel.x, panel.y, panel.width, panel.height, win.width, win.height];
                        const p = footerText.mapToItem(win.contentItem, (width - contentWidth) / 2, (height - contentHeight) / 2 + (deps.length > 0 ? 0 : 1));
                        return Qt.rect(p.x, p.y, contentWidth, contentHeight);
                    }
                    // Shown on this screen: the panel is shown and opaque, the footer is visible with opacity and text, and its text
                    // rectangle starts inside the panel and lies inside the window (the footer is laid out below the list, so those are
                    // the bounds that can fail). It is state only: the nested test proves the drawing from the pixels of noticeRect.
                    readonly property bool drawn: {
                        if (!win.shown || !panel.visible || panel.opacity <= 0 || !visible || opacity <= 0 || text === "" || contentWidth <= 0)
                            return false;
                        // (mapToItem does not track movement: the panel's own x and y are read so the binding re-runs with them)
                        const pr = panel.mapToItem(win.contentItem, 0, 0 * (panel.x + panel.y));
                        const r = paintRect;
                        const inWindow = r.x >= 0 && r.y >= 0 && r.x + r.width <= win.width && r.y + r.height <= win.height;
                        return inWindow && r.x >= pr.x && r.y >= pr.y;
                    }
                    onPaintRectChanged: if (drawn && win.shown)
                        root.controller.noticeRect = ({x: paintRect.x, y: paintRect.y, w: paintRect.width, h: paintRect.height})
                    onDrawnChanged: if (win.shown || !root.controller.open) {
                        root.controller.noticeShown = drawn;
                        root.controller.noticeRect = drawn ? ({x: paintRect.x, y: paintRect.y, w: paintRect.width, h: paintRect.height}) : null;
                    }
                    color: Appearance.colors.textSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.searchSubtitleSize
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text
                }
            }
        }

        // The item preview (CB-11) beside the results: the plain text (never rendered), a picture of at most 1,024 px made on
        // demand by the helper's worker, or the files' paths. It follows the selection; Space, Ctrl+Y and Esc close it. It never
        // covers the results panel: beside it, narrowed to the room there, or under it on a narrow display (ClipView.previewPlace).
        // While the helper prepares it, the shared Spinner; when nothing could be made, "No Preview".
        Item {
            id: preview

            readonly property var item: root.controller.clipPreview
            readonly property var place: ClipView.previewPlace(win.width, win.height, {x: panel.x, y: panel.y, w: panel.width, h: panel.height}, Tokens.searchClipPreviewGap, Tokens.searchEdgeMargin, Tokens.searchClipPreviewWidth, Tokens.searchClipPreviewMinWidth, Tokens.searchEmptyHeight)
            readonly property bool picture: item !== null && item.kind === "image"
            readonly property bool ready: item !== null && root.controller.clipPreviewReady
            // The helper has not answered yet, or its picture is still being decoded.
            readonly property bool waiting: item !== null && (!ready || (picture && previewImage.status === Image.Loading))
            // It answered with nothing to show: no picture (or one that cannot be read), or no text.
            readonly property bool failed: ready && (picture ? root.controller.clipPreviewPath === "" || previewImage.status === Image.Error : root.controller.clipPreviewText === "")

            // It fades out with the panel; the controller drops it once the panel is released (U9).
            visible: item !== null && panel.visible
            opacity: win.panelMotion.opacity
            x: place.x
            y: place.y
            width: place.w
            height: place.h
            Accessible.role: Accessible.Pane
            Accessible.name: qsTr("Preview")


            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
            }

            Material {
                mistClass: "overlay"
                anchors.fill: parent
                radius: Tokens.searchPanelRadius
            }

            Image {
                id: previewImage
                anchors.fill: parent
                anchors.margins: Tokens.searchFieldInset
                visible: preview.picture && root.controller.clipPreviewPath !== ""
                source: visible ? "file://" + root.controller.clipPreviewPath : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
            }

            Spinner {
                objectName: "clipPreviewSpinner"
                anchors.centerIn: parent
                visible: preview.waiting
            }

            Text {
                objectName: "clipPreviewFailed"
                anchors.fill: parent
                anchors.margins: Tokens.searchFieldInset
                visible: preview.failed
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                textFormat: Text.PlainText
                text: qsTr("No Preview")
                color: Appearance.colors.textSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                font.variableAxes: Appearance.axes(Tokens.typographyBodySize)
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }

            Flickable {  // focus-ok: one text, no control
                id: previewFlick
                anchors.fill: parent
                anchors.margins: Tokens.searchFieldInset
                visible: preview.item !== null && !preview.picture && !preview.failed
                contentWidth: width
                contentHeight: previewText.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Text {
                    id: previewText
                    width: previewFlick.width
                    text: root.controller.clipPreviewText
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    lineHeightMode: Text.FixedHeight
                    lineHeight: Tokens.typographyBodyLineHeight
                    color: Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.searchClipPreviewTextSize
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text
                }
            }
        }

        // The detail view (P11): the text a row opened, where the clipboard's preview stands and never at the same time (the
        // Clipboard view opens none). It is as tall as its text: beside the panel, from the panel's own height to the tallest the
        // results may be; under it, on a narrow display, at most the room there. Past that the text scrolls.
        DetailPane {
            id: detail

            readonly property var place: ClipView.previewPlace(win.width, win.height, {x: panel.x, y: panel.y, w: panel.width, h: panel.restHeight}, Tokens.searchClipPreviewGap, Tokens.searchEdgeMargin, Tokens.searchClipPreviewWidth, Tokens.searchClipPreviewMinWidth, Tokens.searchEmptyHeight)

            visible: level !== null && panel.visible
            opacity: win.panelMotion.opacity
            x: place.x
            y: place.y
            width: place.w
            height: implicitHeight
            minHeight: place.beside ? place.h : 0
            maxHeight: place.beside ? Math.max(place.h, win.height * Tokens.searchMaxHeightFraction) : place.h
            level: root.controller.detail
            answer: detail.level?.id === root.controller.josesLevel ? root.controller.josesPlace?.answer ?? null : null
            scarf: Settings.joseScarf
            ringed: root.controller.detailAction
            copied: root.controller.detailCopied
            onActionTriggered: id => root.controller.chooseDetailAction(id)
        }

        // The row menu (secondary click, the Menu key, Shift+F10) and the More menu, inside this window: it already covers the
        // screen and holds the keyboard. A press outside the menu closes it and is swallowed.
        MouseArea {
            anchors.fill: parent
            z: 900
            visible: win.menuKind !== "" || win.actionsPlaced
            acceptedButtons: Qt.AllButtons
            onPressed: mouse => {
                if (win.actionsPlaced) {
                    if (!actionsLoader.contains(actionsLoader.mapFromItem(win.contentItem, mouse.x, mouse.y)))
                        root.controller.closeActions();
                    return;
                }
                const menu = menuLoader.item as PopupMenu;
                if (!menu || !menu.containsPoint(mouse.x, mouse.y))
                    win.closeMenu();
            }
        }

        Loader {
            id: menuLoader

            readonly property real menuWidth: (item as Item)?.width ?? 0
            // The More menu hangs from its right edge (menuAt), a row menu from its top left (the pointer).
            readonly property point placed: MenuPlace.place({x: win.menuKind === "more" ? win.menuAt.x - menuWidth : win.menuAt.x, y: win.menuAt.y}, {w: menuWidth, h: (item as Item)?.height ?? 0}, {w: win.width, h: win.height}, Tokens.panelPopupMargin)

            z: 901
            x: placed.x
            y: placed.y
            active: win.menuKind !== ""
            sourceComponent: PopupMenu {
                // Over the rows of this window, which no blur softens: the opaque Mist.
                opaque: true
                bounds: win.contentItem
                model: win.menuModel
                accessibleName: win.menuKind === "more" ? qsTr("More") : qsTr("Clipboard item")
                onActivated: item => win.applyMenu(item.id)
                onCloseRequested: win.closeMenu()
            }
            onLoaded: (item as Item).forceActiveFocus()
        }

        // The Actions list of the selected row (Tab): the `menu` class, with a filter field above it when the row has more than
        // seven actions. The field or the list holds the keyboard; Esc closes, Return runs, Tab closes again.
        Loader {
            id: actionsLoader

            // The list's glass for the blur region (the box sets it on load).
            property Item glass: null
            readonly property point placed: MenuPlace.place(win.actionsAt, {w: width, h: height}, {w: win.width, h: win.height}, Tokens.panelPopupMargin)

            z: 901
            // Whole device pixels (the panel is on the 1.25 grid like its width: an 11 px gap is 13.75 device px)
            readonly property real dpr: PixelGrid.ratio(win, Screen.devicePixelRatio)
            x: PixelGrid.snap(placed.x, dpr)
            y: PixelGrid.snap(placed.y, dpr)
            width: (item as Item)?.width ?? 0
            height: (item as Item)?.height ?? 0
            active: win.actionsPlaced
            onLoaded: (item as Item).forceActiveFocus()

            sourceComponent: FocusScope {
                id: box

                readonly property var all: root.controller.actionList
                readonly property bool filtered: ActionsJs.needsFilter(all)
                readonly property var visibleActions: ActionsJs.filter(all, filterField.text)

                width: menu.width
                height: (filtered ? filterField.height + Tokens.spacingSm : 0) + menu.height

                // Tab leaves as it came: the keys the list and the field do not use end here.
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                        root.controller.closeActions();
                        event.accepted = true;
                    }
                }

                function chooseFirst(): void {
                    menu.currentIndex = ActionsJs.firstSelectable(box.visibleActions);
                }

                onVisibleActionsChanged: Qt.callLater(chooseFirst)
                Component.onCompleted: {
                    actionsLoader.glass = menu;
                    chooseFirst();
                }
                Component.onDestruction: actionsLoader.glass = null

                SearchField {
                    id: filterField
                    width: menu.width
                    visible: box.filtered
                    toolbar: true
                    focus: box.filtered
                    placeholderText: qsTr("Search Actions")
                    Accessible.name: qsTr("Search Actions")
                    Keys.onPressed: event => {
                        switch (event.key) {
                        case Qt.Key_Down:
                            menu.currentIndex = ActionsJs.step(box.visibleActions, menu.currentIndex, 1);
                            event.accepted = true;
                            break;
                        case Qt.Key_Up:
                            menu.currentIndex = ActionsJs.step(box.visibleActions, menu.currentIndex, -1);
                            event.accepted = true;
                            break;
                        case Qt.Key_Return:
                        case Qt.Key_Enter:
                            if (dictation.holdsReturn()) {
                                event.accepted = true;
                                break;
                            }
                            if (menu.currentIndex >= 0 && menu.currentIndex < box.visibleActions.length)
                                menu.activated(box.visibleActions[menu.currentIndex], false);
                            event.accepted = true;
                            break;
                        }
                    }
                    // Esc clears the typed words first, a second one closes: SearchField's own handler runs before this one and
                    // accepts the key when it cleared, so only an Esc it left alone closes (tst_searchactionsfield).
                    Keys.onEscapePressed: event => {
                        if (!event.accepted && text === "") {
                            root.controller.closeActions();
                            event.accepted = true;
                        }
                    }
                }

                PopupMenu {
                    id: menu
                    y: box.filtered ? filterField.height + Tokens.spacingSm : 0
                    bounds: win.contentItem
                    focus: !box.filtered
                    model: box.visibleActions
                    accessibleName: qsTr("Actions")
                    minimumWidth: Tokens.searchActionsMinWidth
                    onActivated: item => root.controller.runAction(item.id)
                    onCloseRequested: root.controller.closeActions()
                }
            }
        }
    }
}
