pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "../lib/WindowLayouts.js" as WindowLayouts

// The Layout Editor (cahier des charges R-6.14.2; ADR-0079 section 2.2; docs/specs/tiling.md TL37; docs/design-system.md section
// 12.24): the zones of one of the person's layouts, drawn where the windows will be (this item is the display's work area), as
// plates of Highland Mist, with a handle on each divider, and one panel of actions at the bottom. A zone is split across or down,
// two neighbours that make a rectangle are merged (their divider is taken away), a divider moves and stops on halves, thirds and
// quarters: nothing else is possible, so no invalid layout can be drawn. The keyboard does all of it: Tab goes through zones and
// dividers, C, R and Delete split and merge, the arrows move a divider. Nothing is written: `saved` gives the whole list to the
// host (Save), `cancelled` ends without it; leaving with changes asks first. Pure QtQuick and Grassfield.Ui
// (tests/unit/tst_layouteditor.qml); LayoutEditorWindow.qml hosts it.
FocusScope {
    id: root

    // The editor's working copy (WindowLayouts.openSession); every action replaces it.
    property var session: WindowLayouts.openSession([], "")
    // The layouts New starts from beside one zone: [{id, name, zones in twelfths}].
    property var templates: []
    // The margin round and between tiled windows (0 with "Tiled windows have margins" off) and the display's scale.
    property real margin: Tokens.tilingMargin
    property real displayScale: 1
    // What the session started from: leaving asks only when the layouts are not these any more.
    property string startedFrom: ""

    signal saved(var layouts)
    signal cancelled

    readonly property var layout: WindowLayouts.shown(root.session)
    readonly property var zones: root.layout ? root.layout.zones : []
    readonly property var dividers: WindowLayouts.dividers(root.zones)
    readonly property int gridStep: WindowLayouts.gridStep(root.displayScale)
    readonly property var workArea: ({x: 0, y: 0, w: root.width, h: root.height})
    readonly property bool changed: JSON.stringify(root.session.layouts) !== root.startedFrom
    readonly property bool canSave: WindowLayouts.dirty(root.session)

    // What the actions act on: a zone, or a divider (never both); the last one clicked or reached with Tab.
    property int zoneIndex: 0
    property int dividerIndex: -1
    readonly property var divider: root.dividers[root.dividerIndex] ?? null
    // The divider under the pointer, and the one being dragged.
    property int hoveredDivider: -1
    property bool dragging: false
    // The question before leaving with changes.
    property bool asking: false

    readonly property bool canSplit: root.dividerIndex < 0 && root.zones.length < WindowLayouts.MAX_ZONES
    readonly property bool canSplitColumns: root.canSplit && WindowLayouts.split(root.zones, root.zoneIndex, "columns", Tokens.tilingMinZoneSpan) !== null
    readonly property bool canSplitRows: root.canSplit && WindowLayouts.split(root.zones, root.zoneIndex, "rows", Tokens.tilingMinZoneSpan) !== null
    readonly property bool canMerge: WindowLayouts.canMerge(root.divider)

    // The surfaces the compositor blurs, for the host's region: the shown zones, the panel, the New menu, the question.
    readonly property var plates: zonePlates.instancesShown
    readonly property Item panelSurface: panel
    readonly property Item menuSurface: newMenu.visible ? newMenu.surface : null
    // The question as drawn, from the middle of its fade (owner decision Q-47): it grows as it enters (AlertFrame.drawn).
    readonly property rect questionBox: root.asking && Appearance.blurShown(question.opacity) ? question.drawn : Qt.rect(0, 0, 0, 0)
    readonly property real zoneRadius: Tokens.radiusSheet

    Accessible.role: Accessible.Dialog
    Accessible.name: qsTr("Layout Editor")
    Accessible.description: keysLine.text

    // ---- the session ----

    // Opens on `layouts` ([{id, name, zones in 1/120}]), layout `id` shown. With none yet, a first one is there to work on, with
    // the zones of `starter` ({zones in twelfths}): it is not a change until something is done to it.
    function begin(layouts: var, id: string, starter: var): void {
        let next = WindowLayouts.openSession(layouts, id);
        if (next.layouts.length === 0)
            next = Object.assign(WindowLayouts.added(next, qsTr("My Layout"), starter ? WindowLayouts.fromTwelfths(starter.zones) : [[0, 0, WindowLayouts.GRID, WindowLayouts.GRID]], qsTranslate("LayoutEditor", "%1 %2"), Tokens.tilingLayoutNameMax), {past: []});
        root.resume(next, JSON.stringify(next.layouts));
    }

    // Opens on a working copy left earlier (another surface took the screen).
    function resume(session: var, startedFrom: string): void {
        root.session = session;
        root.startedFrom = startedFrom;
        root.asking = false;
        newMenu.shown = false;
        root.showZone(0);
    }

    function apply(next: var): bool {
        if (next === root.session)
            return false;
        root.session = next;
        root.clampSelection();
        return true;
    }

    function clampSelection(): void {
        if (root.dividerIndex >= root.dividers.length)
            root.dividerIndex = -1;
        if (root.zoneIndex >= root.zones.length)
            root.zoneIndex = Math.max(0, root.zones.length - 1);
    }

    function showZone(index: int): void {
        root.zoneIndex = index;
        root.dividerIndex = -1;
        zonePlates.focusAt(index);
    }

    function showDivider(index: int): void {
        root.dividerIndex = index;
        handles.focusAt(index);
    }

    // The panel steps aside from the item the keyboard reached.
    function uncover(item: Item): void {
        if (!pointer.pressed)
            panel.clear(item.x + item.width / 2, item.y + item.height / 2);
    }

    // The ground under a plate that lies over the zones: Mist never shows through Mist of the same surface (the compositor blurs what
    // is behind the surface only).
    component Backing: Rectangle {
        anchors.fill: parent
        color: Appearance.colors.windowBackground
    }

    // ---- the actions ----

    function splitZone(into: string): void {
        if (into === "columns" ? !root.canSplitColumns : !root.canSplitRows)
            return;
        const index = root.zoneIndex;
        if (root.apply(WindowLayouts.rezoned(root.session, WindowLayouts.split(root.zones, index, into, Tokens.tilingMinZoneSpan), false))) {
            root.showZone(index);
            root.say(into === "columns" ? qsTr("Split into columns") : qsTr("Split into rows"));
        }
    }

    function mergeZones(): void {
        if (!root.canMerge)
            return;
        const kept = Math.min(root.divider.before[0], root.divider.after[0]);
        if (root.apply(WindowLayouts.rezoned(root.session, WindowLayouts.merge(root.zones, root.divider), false))) {
            root.showZone(kept);
            root.say(qsTr("Merged"));
        }
    }

    // Moves divider `index` to `to` (1/120); `joined`: the same move goes on, so one Undo takes it back whole.
    function moveTo(index: int, to: int, joined: bool): void {
        const d = root.dividers[index];
        if (!d)
            return;
        const next = WindowLayouts.moveDivider(root.zones, d, to, Tokens.tilingMinZoneSpan);
        if (next === root.zones || !root.apply(WindowLayouts.rezoned(root.session, next, joined)))
            return;
        // The same divider in the new list: its place in it can change as it passes another.
        const p = d.vertical ? 0 : 1;
        const zone = next[d.before[0]];
        root.showDivider(WindowLayouts.dividerAt(next, d.vertical, zone[p] + zone[p + 2], d.from));
    }

    function newLayout(name: string, zones: var): void {
        if (root.apply(WindowLayouts.added(root.session, name, zones, qsTranslate("LayoutEditor", "%1 %2"), Tokens.tilingLayoutNameMax)))
            root.showZone(0);
    }

    function duplicate(): void {
        if (root.layout)
            root.newLayout(root.layout.name, root.layout.zones);
    }

    function remove(): void {
        if (root.apply(WindowLayouts.removed(root.session)))
            root.showZone(0);
    }

    function reset(): void {
        if (root.apply(WindowLayouts.reset(root.session)))
            root.showZone(0);
    }

    function undo(): void {
        if (root.apply(WindowLayouts.undone(root.session)))
            root.showZone(Math.min(root.zoneIndex, Math.max(0, root.zones.length - 1)));
    }

    function choose(index: int): void {
        if (root.apply(WindowLayouts.select(root.session, index)))
            root.showZone(0);
    }

    function rename(text: string): void {
        root.apply(WindowLayouts.renamed(root.session, text, qsTranslate("LayoutEditor", "%1 %2"), Tokens.tilingLayoutNameMax));
    }

    function save(): void {
        nameField.commit();
        if (root.canSave)
            root.saved(root.session.layouts);
        else
            root.cancelled();
    }

    // Esc and Cancel: at once with nothing changed, after the question otherwise.
    function leave(): void {
        nameField.commit();
        if (!root.changed) {
            root.cancelled();
            return;
        }
        root.asking = true;
        question.forceActiveFocus();
    }

    function stay(): void {
        root.asking = false;
        root.showZone(root.zoneIndex);
    }

    // ---- the words ----

    function percentOf(span: int): string {
        return qsTr("%1%").arg(WindowLayouts.percent(span));
    }

    // The size of a frame in the display's pixels.
    function pixelsOf(frame: var): string {
        return qsTr("%1 × %2 px").arg(Math.round(frame.w * root.displayScale)).arg(Math.round(frame.h * root.displayScale));
    }

    function shareOf(zone: var): string {
        return qsTr("%1 × %2").arg(root.percentOf(zone[2])).arg(root.percentOf(zone[3]));
    }

    // Both sides of a divider: the zone just before it and the one just after.
    function sidesOf(d: var): string {
        const p = d.vertical ? 2 : 3;
        return qsTr("%1 and %2").arg(root.percentOf(root.zones[d.before[0]][p])).arg(root.percentOf(root.zones[d.after[0]][p]));
    }

    // What an action did, for a screen reader (the zones themselves show it).
    function say(text: string): void {
        root.Accessible.announce(text);
    }

    // ---- the keyboard ----

    Keys.onPressed: event => {
        if (root.asking)
            return;
        const command = (event.modifiers & Qt.ControlModifier) !== 0;
        const plain = (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) === 0;
        if (event.key === Qt.Key_Escape)
            root.leave();
        else if (command && event.key === Qt.Key_S)
            root.save();
        else if (command && event.key === Qt.Key_Z)
            root.undo();
        else if (command && event.key === Qt.Key_D)
            root.duplicate();
        else if (plain && event.key === Qt.Key_C)
            root.splitZone("columns");
        else if (plain && event.key === Qt.Key_R)
            root.splitZone("rows");
        else if (plain && (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace))
            root.mergeZones();
        else if (plain && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter))
            root.save();
        else if (plain && root.divider !== null && root.arrow(event.key) !== 0) {
            const step = (event.modifiers & Qt.ShiftModifier) !== 0 ? 1 : Tokens.tilingEditorStep;
            root.moveTo(root.dividerIndex, root.divider.at + root.arrow(event.key) * step, event.isAutoRepeat);
        } else
            return;
        event.accepted = true;
    }

    // The way an arrow moves the selected divider: -1, 1, or 0 for a key that does not move it.
    function arrow(key: int): int {
        const vertical = root.divider !== null && root.divider.vertical;
        if (key === (vertical ? Qt.Key_Left : Qt.Key_Up))
            return -1;
        return key === (vertical ? Qt.Key_Right : Qt.Key_Down) ? 1 : 0;
    }

    // ---- the pointer ----

    // The line of divider `d` in this item: the middle of the gap between the zones each side of it.
    function lineOf(d: var): var {
        const a = WindowLayouts.frameOf(root.zones[d.before[0]], root.workArea, root.margin, root.gridStep);
        const b = WindowLayouts.frameOf(root.zones[d.after[0]], root.workArea, root.margin, root.gridStep);
        const ends = d.before.map(i => WindowLayouts.frameOf(root.zones[i], root.workArea, root.margin, root.gridStep));
        const from = Math.min.apply(null, ends.map(f => d.vertical ? f.y : f.x));
        const to = Math.max.apply(null, ends.map(f => d.vertical ? f.y + f.h : f.x + f.w));
        const at = d.vertical ? (a.x + a.w + b.x) / 2 : (a.y + a.h + b.y) / 2;
        return {at: at, from: from, to: to};
    }

    function dividerNear(x: real, y: real): int {
        return root.dividers.findIndex(d => {
            const line = root.lineOf(d);
            const across = d.vertical ? x : y;
            const along = d.vertical ? y : x;
            return Math.abs(across - line.at) <= Tokens.densityMinHit / 2 && along >= line.from && along <= line.to;
        });
    }

    function zoneNear(x: real, y: real): int {
        return root.zones.findIndex(z => x >= z[0] * root.width / WindowLayouts.GRID && x < (z[0] + z[2]) * root.width / WindowLayouts.GRID
            && y >= z[1] * root.height / WindowLayouts.GRID && y < (z[1] + z[3]) * root.height / WindowLayouts.GRID);
    }

    // One area for every zone and divider: a drag goes on although the list of dividers changes under it.
    MouseArea {
        id: pointer

        property bool moved: false

        anchors.fill: parent
        hoverEnabled: true
        enabled: !root.asking
        cursorShape: {
            const over = root.dividers[root.hoveredDivider]; // none once an undo or a merge took it away
            return over === undefined ? Qt.ArrowCursor : over.vertical ? Qt.SplitHCursor : Qt.SplitVCursor;
        }

        function toward(mouse: var): int {
            return Math.round(root.divider.vertical ? mouse.x * WindowLayouts.GRID / root.width : mouse.y * WindowLayouts.GRID / root.height);
        }

        onPressed: mouse => {
            newMenu.shown = false;
            nameField.commit();
            const index = root.dividerNear(mouse.x, mouse.y);
            pointer.moved = false;
            root.dragging = index >= 0;
            if (index >= 0)
                root.showDivider(index);
            else
                root.showZone(Math.max(0, root.zoneNear(mouse.x, mouse.y)));
        }
        onPositionChanged: mouse => {
            if (!root.dragging) {
                root.hoveredDivider = root.dividerNear(mouse.x, mouse.y);
                return;
            }
            if (!root.divider)
                return;
            const before = root.session;
            root.moveTo(root.dividerIndex, WindowLayouts.stopFor(root.zones, root.divider, pointer.toward(mouse), Tokens.tilingEditorSnap), pointer.moved);
            pointer.moved = pointer.moved || root.session !== before;
            root.hoveredDivider = root.dividerIndex;
        }
        onReleased: root.dragging = false
        onCanceled: root.dragging = false
        onExited: if (!root.dragging)
            root.hoveredDivider = -1
    }

    // ---- the zones ----

    Item {
        id: zonePlates

        property var instancesShown: []

        function focusAt(index: int): void {
            const plate = zoneRepeater.itemAt(index);
            if (plate)
                plate.forceActiveFocus(pointer.pressed ? Qt.MouseFocusReason : Qt.OtherFocusReason);
        }

        function collect(): void {
            const out = [];
            for (let i = 0; i < Math.min(root.zones.length, zoneRepeater.count); i++) {
                if (zoneRepeater.itemAt(i))
                    out.push(zoneRepeater.itemAt(i));
            }
            zonePlates.instancesShown = out;
        }

        anchors.fill: parent

        Connections {
            target: root

            function onZonesChanged(): void {
                zonePlates.collect();
            }
        }

        // A fixed number of plates, shown as far as the layout has zones: an action never rebuilds the one that has the focus.
        Repeater {
            id: zoneRepeater

            model: WindowLayouts.MAX_ZONES
            onItemAdded: zonePlates.collect()

            Item {
                id: plate

                required property int index
                readonly property var zone: root.zones[plate.index] ?? null
                readonly property var frame: plate.zone ? WindowLayouts.frameOf(plate.zone, root.workArea, root.margin, root.gridStep) : {x: 0, y: 0, w: 0, h: 0}
                readonly property bool chosen: root.dividerIndex < 0 && root.zoneIndex === plate.index

                objectName: "zone" + plate.index
                visible: plate.zone !== null
                x: plate.frame.x
                y: plate.frame.y
                width: plate.frame.w
                height: plate.frame.h
                activeFocusOnTab: true
                Accessible.role: Accessible.ListItem
                Accessible.focusable: true
                Accessible.selected: plate.chosen
                Accessible.focused: plate.activeFocus
                Accessible.name: qsTr("Zone %1 of %2").arg(plate.index + 1).arg(root.zones.length)
                Accessible.description: plate.zone ? qsTr("%1, %2").arg(root.shareOf(plate.zone)).arg(root.pixelsOf(plate.frame)) : ""

                onActiveFocusChanged: {
                    if (plate.activeFocus) {
                        root.zoneIndex = plate.index;
                        root.dividerIndex = -1;
                        root.uncover(plate);
                    }
                }

                Material {
                    anchors.fill: parent
                    mistClass: "panel"
                    radius: root.zoneRadius
                }

                // In the middle of what the panel leaves of the plate.
                Column {
                    id: words

                    readonly property bool above: panel.x < plate.x + plate.width && panel.x + panel.width > plate.x && panel.y > plate.y
                    readonly property real room: words.above ? Math.min(plate.height, panel.y - plate.y) : plate.height

                    anchors.horizontalCenter: parent.horizontalCenter
                    y: (words.room >= words.height ? words.room - words.height : plate.height - words.height) / 2
                    width: Math.max(0, parent.width - 2 * Tokens.spacingSm)
                    spacing: Tokens.spacingXs

                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        textFormat: Text.PlainText
                        text: String(plate.index + 1)
                        color: plate.chosen ? Appearance.colors.text : Appearance.colors.textSecondary
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyTitleSize
                        font.variableAxes: Appearance.axes(Tokens.typographyTitleSize)
                        font.weight: Tokens.typographyTitleWeight
                        Accessible.ignored: true
                    }

                    Repeater {
                        model: plate.zone ? [root.shareOf(plate.zone), root.pixelsOf(plate.frame)] : []

                        ElidedText {
                            required property string modelData

                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            textFormat: Text.PlainText
                            text: modelData
                            color: Appearance.colors.textSecondary
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyCalloutSize
                            font.variableAxes: Appearance.axes(Tokens.typographyCalloutSize)
                            font.features: {"tnum": 1}
                            Accessible.ignored: true
                        }
                    }
                }

                // The chosen zone wears the ring inside its edge: the margin round it holds the handles.
                SelectionRing {
                    inside: true
                    shapeRadius: root.zoneRadius
                    visible: plate.chosen && !focusRing.visible
                }

                KeyFocus {
                    id: keyFocus
                    pointer: root.dragging
                }

                FocusRing {
                    id: focusRing
                    shapeRadius: root.zoneRadius
                    visible: keyFocus.active && !root.asking
                }
            }
        }
    }

    // ---- the dividers ----

    Item {
        id: handles

        function focusAt(index: int): void {
            const handle = dividerRepeater.itemAt(index);
            if (handle)
                handle.forceActiveFocus(pointer.pressed ? Qt.MouseFocusReason : Qt.OtherFocusReason);
        }

        anchors.fill: parent

        Repeater {
            id: dividerRepeater

            // The most dividers 8 zones have: a grid of two by four has ten.
            model: 2 * WindowLayouts.MAX_ZONES

            Item {
                id: handle

                required property int index
                readonly property var divider: root.dividers[handle.index] ?? null
                readonly property bool vertical: handle.divider !== null && handle.divider.vertical
                readonly property var line: handle.divider ? root.lineOf(handle.divider) : {at: 0, from: 0, to: 0}
                readonly property bool chosen: root.dividerIndex === handle.index
                readonly property bool lively: root.hoveredDivider === handle.index || handle.chosen
                readonly property real length: Math.min(handle.line.to - handle.line.from, handle.lively ? Tokens.tilingDividerLengthActive : Tokens.tilingDividerLength)

                objectName: "divider" + handle.index
                visible: handle.divider !== null
                width: handle.vertical ? Tokens.tilingDividerThickness : handle.length
                height: handle.vertical ? handle.length : Tokens.tilingDividerThickness
                x: (handle.vertical ? handle.line.at : (handle.line.from + handle.line.to) / 2) - handle.width / 2
                y: (handle.vertical ? (handle.line.from + handle.line.to) / 2 : handle.line.at) - handle.height / 2
                activeFocusOnTab: true
                Accessible.role: Accessible.Splitter
                Accessible.focusable: true
                Accessible.name: handle.vertical ? qsTr("Divider between columns") : qsTr("Divider between rows")
                Accessible.description: handle.divider ? root.sidesOf(handle.divider) : ""

                onActiveFocusChanged: {
                    if (handle.activeFocus) {
                        root.dividerIndex = handle.index;
                        root.uncover(handle);
                    }
                }

                // Ink with an edge of the Mist's own colour: it reads on any wallpaper.
                Rectangle {
                    anchors.fill: parent
                    radius: Math.min(width, height) / 2
                    color: Appearance.colors.text
                    border.width: Tokens.controlBorderWidth
                    border.color: Appearance.colors.materialTint
                }

                KeyFocus {
                    id: handleFocus
                }

                FocusRing {
                    shapeRadius: Tokens.tilingDividerThickness / 2
                    visible: handleFocus.active && !root.asking
                }

                // Both sizes beside the handle while it moves or is chosen.
                Item {
                    id: sides

                    visible: handle.chosen && !root.asking
                    x: handle.vertical ? (handle.width - width) / 2 : handle.width + Tokens.spacingSm
                    y: handle.vertical ? handle.height + Tokens.spacingSm : (handle.height - height) / 2
                    width: sidesText.implicitWidth + 2 * Tokens.spacingSm
                    height: sidesText.implicitHeight + 2 * Tokens.spacingXs

                    // Opaque: a small label over plates of Mist, never Mist on Mist.
                    Rectangle {
                        anchors.fill: parent
                        radius: Tokens.radiusControl
                        color: Appearance.colors.windowBackground
                        border.width: Tokens.controlBorderWidth
                        border.color: Appearance.withAlpha(Appearance.colors.materialBorder, Tokens.materialBorderOpacity)
                    }

                    Text {
                        id: sidesText
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: handle.divider ? root.sidesOf(handle.divider) : ""
                        color: Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCalloutSize
                        font.variableAxes: Appearance.axes(Tokens.typographyCalloutSize)
                        font.features: {"tnum": 1}
                        Accessible.ignored: true
                    }
                }
            }
        }
    }

    // ---- the actions ----

    Item {
        id: panel

        readonly property real pad: Tokens.spacingLg

        objectName: "editorPanel"
        width: Math.min(root.width - 2 * Tokens.spacingLg, Math.max(actions.wantedWidth, layoutsRow.wantedWidth) + 2 * panel.pad)
        height: rows.height + 2 * panel.pad
        // At the bottom, or at the top while what is chosen would lie under it; the pointer moves it anywhere.
        property bool atTop: false
        readonly property real restX: Math.round((root.width - panel.width) / 2)
        readonly property real restY: panel.atTop ? Tokens.spacingLg : root.height - panel.height - Tokens.spacingLg

        // Leaves the point (x, y) of this editor free.
        function clear(x: real, y: real): void {
            if (panel.contains(panel.mapFromItem(root, x, y))) {
                panel.atTop = y > root.height / 2;
                panel.settle();
            }
        }

        function settle(): void {
            panel.x = Qt.binding(() => panel.restX);
            panel.y = Qt.binding(() => panel.restY);
        }

        x: panel.restX
        y: panel.restY
        enabled: !root.asking

        Backing {
            radius: Tokens.radiusPanel
        }

        Material {
            anchors.fill: parent
            mistClass: "panel"
            radius: Tokens.radiusPanel
        }

        // Nothing under the panel takes its clicks; a drag from its empty parts moves it.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            drag.target: panel
            drag.minimumX: 0
            drag.maximumX: root.width - panel.width
            drag.minimumY: 0
            drag.maximumY: root.height - panel.height
        }

        Column {
            id: rows
            x: panel.pad
            y: panel.pad
            width: panel.width - 2 * panel.pad
            spacing: Tokens.spacingMd

            // The person's layouts in miniature, and what makes or removes one.
            Flow {
                id: layoutsRow

                readonly property real wantedWidth: miniatures.implicitWidth + layoutActions.implicitWidth + Tokens.spacingMd

                width: rows.width
                spacing: Tokens.spacingMd

                Row {
                    id: miniatures

                    spacing: Tokens.spacingSm
                    visible: root.session.layouts.length > 0
                    Accessible.role: Accessible.List
                    Accessible.name: qsTr("Your layouts")

                    Repeater {
                        model: root.session.layouts.length

                        Item {
                            id: miniature

                            required property int index
                            readonly property var entry: root.session.layouts[miniature.index] ?? null
                            readonly property bool chosen: root.session.current === miniature.index

                            objectName: "layout" + miniature.index
                            width: Tokens.tilingLayoutGlyphWidth
                            height: Math.max(Tokens.densityMinHit, glyph.height)
                            activeFocusOnTab: true
                            Accessible.role: Accessible.RadioButton
                            Accessible.focusable: true
                            Accessible.checked: miniature.chosen
                            Accessible.name: miniature.entry ? miniature.entry.name : ""
                            Accessible.onPressAction: root.choose(miniature.index)
                            Keys.onSpacePressed: root.choose(miniature.index)

                            TileGlyph {
                                id: glyph
                                anchors.centerIn: parent
                                width: Tokens.tilingLayoutGlyphWidth
                                own: -1
                                zones: miniature.entry ? WindowLayouts.twelfths(miniature.entry.zones) : []
                                color: miniature.chosen ? Appearance.colors.text : Appearance.colors.textSecondary
                            }

                            SelectionRing {
                                shapeRadius: Tokens.radiusControl
                                visible: miniature.chosen && !miniatureFocus.active
                            }

                            KeyFocus {
                                id: miniatureFocus
                            }

                            FocusRing {
                                visible: miniatureFocus.active
                            }

                            HoverHandler {
                                id: miniatureHover
                            }

                            TapHandler {
                                longPressThreshold: 0
                                onTapped: root.choose(miniature.index)
                            }

                            Tooltip {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: -height - Tokens.spacingXs
                                z: 1
                                text: miniature.entry ? miniature.entry.name : ""
                                shown: miniatureHover.hovered
                            }
                        }
                    }
                }

                Row {
                    id: layoutActions
                    spacing: Tokens.spacingSm
                    topPadding: miniatures.visible ? Math.max(0, Math.round((miniatures.height - newButton.height) / 2)) : 0

                    Button {
                        id: newButton
                        objectName: "newButton"
                        text: qsTr("New")
                        enabled: WindowLayouts.canAdd(root.session)
                        Accessible.description: enabled ? "" : qsTr("You can have %1 layouts.").arg(WindowLayouts.MAX_LAYOUTS)
                        onClicked: newMenu.toggle()
                    }

                    Button {
                        objectName: "duplicateButton"
                        text: qsTr("Duplicate")
                        enabled: root.layout !== null && WindowLayouts.canAdd(root.session)
                        onClicked: root.duplicate()
                    }

                    Button {
                        objectName: "removeButton"
                        text: qsTr("Remove")
                        enabled: root.layout !== null
                        onClicked: root.remove()
                    }
                }
            }

            // The shown layout: its name, its zones, and leaving.
            Flow {
                id: actions

                readonly property real wantedWidth: {
                    let width = 0;
                    for (let i = 0; i < actions.children.length; i++) {
                        if (actions.children[i].visible)
                            width += actions.children[i].implicitWidth + (width > 0 ? actions.spacing : 0);
                    }
                    return width;
                }

                width: rows.width
                spacing: Tokens.spacingSm

                TextField {
                    id: nameField

                    readonly property string name: root.layout ? root.layout.name : ""

                    function commit(): void {
                        if (nameField.text !== nameField.name)
                            root.rename(nameField.text);
                        // A name that cannot be taken (nothing but spaces) gives the last one back.
                        nameField.text = Qt.binding(() => nameField.name);
                    }

                    objectName: "nameField"
                    implicitWidth: Tokens.tilingEditorNameWidth
                    accessibleName: qsTr("Layout name")
                    text: nameField.name
                    enabled: root.layout !== null
                    maximumLength: Tokens.tilingLayoutNameMax
                    onEditingFinished: nameField.commit()
                    Keys.onReturnPressed: {
                        nameField.commit();
                        root.showZone(root.zoneIndex);
                    }
                    Keys.onEscapePressed: {
                        nameField.text = Qt.binding(() => nameField.name);
                        root.showZone(root.zoneIndex);
                    }
                }

                Button {
                    objectName: "columnsButton"
                    text: qsTr("Split into Columns")
                    enabled: root.canSplitColumns
                    onClicked: root.splitZone("columns")
                }

                Button {
                    objectName: "rowsButton"
                    text: qsTr("Split into Rows")
                    enabled: root.canSplitRows
                    onClicked: root.splitZone("rows")
                }

                Button {
                    objectName: "mergeButton"
                    text: qsTr("Merge")
                    enabled: root.canMerge
                    onClicked: root.mergeZones()
                }

                Button {
                    objectName: "undoButton"
                    text: qsTr("Undo")
                    enabled: root.session.past.length > 0
                    onClicked: root.undo()
                }

                Button {
                    objectName: "resetButton"
                    text: qsTr("Reset")
                    enabled: root.layout !== null
                    onClicked: root.reset()
                }

                Button {
                    objectName: "cancelButton"
                    text: qsTr("Cancel")
                    onClicked: root.leave()
                }

                Button {
                    objectName: "saveButton"
                    text: qsTr("Save")
                    primary: true
                    enabled: root.canSave
                    onClicked: root.save()
                }
            }

            ElidedText {
                id: keysLine
                width: rows.width
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                maximumLineCount: 3
                text: root.layout === null ? qsTr("You have no layout of your own. Choose New to make one.")
                    : qsTr("Tab goes through zones and dividers. C splits a zone into columns, R into rows. On a divider, the arrows move it, Shift makes them finer, and Delete merges its two zones.")
                color: Appearance.colors.textSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
                font.variableAxes: Appearance.axes(Tokens.typographyCaptionSize)
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyCaptionLineHeight
                Accessible.ignored: true
            }
        }
    }

    // What a new layout starts from: one zone, or a built-in layout.
    Backing {
        anchors.fill: newMenu
        visible: newMenu.visible
        radius: Tokens.radiusMenu
        z: 1
    }

    PopupMenu {
        id: newMenu

        property bool shown: false
        // Built-in layouts whose zones a layout of the person can have.
        readonly property var rowsModel: [{id: "one", text: qsTr("One Zone"), glyph: {zones: [[0, 0, 12, 12]], own: -1}}, {separator: true}].concat(root.templates.map(t => ({
                        id: "template",
                        text: t.name,
                        zones: t.zones,
                        glyph: {zones: t.zones, own: -1}
                    })))

        function toggle(): void {
            newMenu.shown = !newMenu.shown;
            if (!newMenu.shown)
                return;
            const at = newButton.mapToItem(root, 0, 0);
            newMenu.x = Math.max(Tokens.spacingLg, Math.min(at.x, root.width - newMenu.width - Tokens.spacingLg));
            newMenu.y = Math.max(Tokens.spacingLg, at.y - newMenu.height - Tokens.spacingXs);
            newMenu.currentIndex = 0;
            newMenu.forceActiveFocus();
        }

        objectName: "newMenu"
        visible: newMenu.shown && !root.asking
        z: 1
        model: newMenu.rowsModel
        bounds: root
        accessibleName: qsTr("New layout from")
        onActivated: item => {
            newMenu.shown = false;
            root.newLayout(item.id === "one" ? qsTr("My Layout") : item.text, item.id === "one" ? [[0, 0, WindowLayouts.GRID, WindowLayouts.GRID]] : WindowLayouts.fromTwelfths(item.zones));
        }
        onCloseRequested: {
            newMenu.shown = false;
            newButton.forceActiveFocus();
        }
    }

    // ---- leaving with changes ----

    // It comes in with the question, never a whole plate under an alert that is not drawn yet.
    Backing {
        objectName: "questionBacking"
        anchors.fill: question
        visible: root.asking
        radius: question.cornerRadius
        scale: question.scale
        opacity: question.opacity
        z: 2
    }

    AlertFrame {
        id: question

        objectName: "question"
        visible: root.asking
        z: 2
        anchors.centerIn: parent
        Accessible.role: Accessible.AlertMessage
        Accessible.name: questionTitle.text
        Accessible.description: questionText.text
        Keys.onEscapePressed: root.stay()

        Text {
            id: questionTitle
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: qsTr("Do you want to save your layouts?")
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.variableAxes: Appearance.axes(Tokens.typographyBodySize)
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
            font.weight: Tokens.typographyTitleWeight
        }

        Text {
            id: questionText
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: qsTr("If you don’t save, the changes you made are lost.")
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.variableAxes: Appearance.axes(Tokens.typographyBodySize)
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
        }

        footer: AlertButtons {
            width: parent.width

            Button {
                objectName: "discardButton"
                text: qsTr("Don’t Save")
                destructive: true
                onClicked: root.cancelled()
            }

            Button {
                objectName: "stayButton"
                text: qsTr("Continue Editing")
                onClicked: root.stay()
            }

            Button {
                objectName: "saveAnswer"
                text: qsTr("Save")
                primary: true
                focus: true
                onClicked: {
                    root.asking = false;
                    root.save();
                }
            }
        }
    }
}
