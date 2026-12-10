pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import Grassfield.Ui

// The one row of Settings (UI audit of 2026-12-09, 5.10: one anatomy instead of about eighteen row types; docs/specs/settings.md
// "One row anatomy"). Inside a SettingsGroup, with the group's separators. From the leading edge:
//   [check box] [symbol or picture] title / line under it ............ [value] [controls] [count] [chevron]
// Variants, by property:
//   - label and control: `title`, the controls declared inside (the default property);
//   - label, line and control: `subtitle` (prose wraps; a status line can lead with a dot, `dotColor`);
//   - navigation row: `navigation` (a chevron; a click, Space or Return emit clicked), with `valueText` or `badge` before it;
//   - activatable row: `activatable` (the row itself is the action, no chevron: join a network, connect a device);
//   - slider row: `wide` (the control takes the trailing half of the row, so the sliders of a group line up);
//   - info and more buttons: InfoButton, MoreButton declared inside, as any control;
//   - check row: `check` (a check box before the title: `checkedState` in, checkToggled(bool) out);
//   - a monochrome `symbol` in the secondary ink (never a coloured tile), an app's picture (`appIcon`) or a picture of the
//     page's own (`leading`) before the title.
// Heights come from one scale (settings.rowHeight, settings.rowHeightTall; both follow density, R-5.4.2) and grow with the
// text (Text Size). The layout is fluid (R-8.5): when the title cannot keep the label column (settings.groupLabelWidth, or its
// own width when shorter) beside the controls, the controls go under it; the title wraps to two lines, then ends in an ellipsis
// with the whole title in a tooltip.
T.AbstractButton {
    id: root

    property string title: ""
    property string subtitle: ""
    // Read-only value shown before the controls (About, Keyboard), or before the chevron of a navigation row.
    property string valueText: ""
    // A monochrome symbol of the shared set before the title, in `symbolColor` (the window's secondary ink; About's and
    // Updates' Grassfield rows use the brand green of the appearance, as the pane heading's mark).
    property string symbol: ""
    property color symbolColor: Appearance.windowSecondary
    // An app's own picture before the title (Notifications' apps, Login Items): the icon name, "" for the apps symbol.
    property bool useAppIcon: false
    property string appIcon: ""
    // A picture of the pane's own before the title (Printers' printer, Wi-Fi's check mark), declared here; `leadingWidth` is the
    // column it takes.
    property alias leading: leadSlot.data
    property real leadingWidth: 0
    // The row opens a sub-pane (a chevron) or is itself an action (no chevron): a click, Space or Return emit clicked.
    property bool navigation: false
    property bool activatable: false
    // A red count before the chevron (Updates' available updates; U19).
    property int badge: 0
    // A status line's dot before the subtitle (Printers, Network: the state's colour; the words say it too, R-8.4).
    property color dotColor: "transparent"
    readonly property bool hasDot: root.dotColor.a > 0 && root.subtitle !== ""
    // The selected row of a list the window acts on (Login Items' −): the selection colours.
    property bool selected: false
    // The controls take the trailing half of the row (a slider), or the whole width once stacked.
    property bool wide: false
    // Check row: a check box before the title.
    property bool check: false
    property bool checkedState: false
    property bool checkEnabled: true
    property string checkAccessibleName: root.title
    signal checkToggled(bool checked)
    // Said by assistive technology after the title (a navigation row's value, a list row's state).
    property string accessibleDetail: ""
    default property alias control: slot.data
    // The labels dim with the row's control, once (UI audit 2026-11-05 U18): when the row itself is disabled or a control in it
    // draws its own disabled look (Appearance.dimsDisabled), never again inside a pane that is dimmed as a whole (Settings'
    // blocked page). A row that places its control outside the slot sets it.
    property bool dimmed: {
        if (Appearance.dimsDisabled(root))
            return true;
        for (let i = 0; i < slot.children.length; i++) {
            const c = slot.children[i];
            if (c.visible && Appearance.dimsDisabled(c))
                return true;
        }
        return false;
    }

    readonly property bool interactive: root.navigation || root.activatable
    // The separator above every row but the first takes its pixel.
    readonly property int separator: root.Positioner.index > 0 ? Tokens.appsBorderWidth : 0
    readonly property bool hasSymbol: root.symbol !== ""
    // A picture (an app's icon, a printer) makes the row the tall step; a leading mark no wider than a symbol (Wi-Fi's check) does not.
    readonly property bool hasPicture: root.useAppIcon || root.leadingWidth > Tokens.settingsRowSymbolSize
    // The leading column: the check box, then the symbol or the picture.
    readonly property real leadWidth: (root.check ? checkBox.width : 0) + (root.check && (root.hasSymbol || root.hasPicture) ? Tokens.spacingSm : 0)
        + (root.hasPicture ? Math.max(root.leadingWidth, root.useAppIcon ? Tokens.settingsRowPictureSize : 0) : root.hasSymbol ? Tokens.settingsRowSymbolSize : 0)
    readonly property real labelX: Tokens.settingsRowInset + (root.leadWidth > 0 ? root.leadWidth + Tokens.spacingMd : 0)
    // The trailing column: the chevron, the count and the value, then the controls before them.
    readonly property real trailEnd: root.width - (root.navigation ? Tokens.settingsNavChevronInset + Tokens.settingsNavChevronSize + Tokens.settingsNavValueGap : Tokens.settingsRowInset)
    readonly property real badgeWidth: countBadge.visible ? countBadge.width + Tokens.settingsNavValueGap : 0
    readonly property bool hasControls: slot.visibleChildren.length > 0
    readonly property real valueNatural: root.valueText !== "" ? Math.ceil(valueMetrics.advanceWidth) : 0
    // Beside the controls, the labels get what the controls leave; a wide control takes the trailing half.
    readonly property real sideControlWidth: !root.hasControls ? 0 : root.wide ? Math.round((root.trailEnd - root.labelX - Tokens.spacingLg) / 2) : slot.implicitWidth
    readonly property real sideLabelWidth: root.trailEnd - root.badgeWidth - root.labelX
        - (root.hasControls ? root.sideControlWidth + Tokens.spacingLg : 0) - (root.valueNatural > 0 ? Math.min(root.valueNatural, root.maxValueWidth) + Tokens.spacingSm : 0)
    // A value never takes more than the room past the label column.
    readonly property real maxValueWidth: Math.max(0, root.trailEnd - root.badgeWidth - root.labelX - Tokens.settingsGroupLabelWidth - Tokens.spacingSm)
    // The title's own width on one line.
    readonly property real titleNatural: Math.ceil(titleMetrics.advanceWidth)
    // Stacked: the controls go under the labels when the title cannot keep its column beside them (R-8.5).
    readonly property bool stacked: root.hasControls && (root.wide ? root.sideControlWidth < Tokens.settingsRowWideControlMinWidth
        : root.sideLabelWidth < Math.min(root.titleNatural, Tokens.settingsGroupLabelWidth))
    readonly property real labelWidth: Math.max(0, root.stacked ? root.trailEnd - root.badgeWidth - root.labelX
        - (root.valueNatural > 0 ? Math.min(root.valueNatural, root.maxValueWidth) + Tokens.spacingSm : 0) : root.sideLabelWidth)
    readonly property real minHeight: root.subtitle !== "" || root.hasPicture ? Tokens.settingsRowHeightTall : Tokens.settingsRowHeight
    readonly property real labelsHeight: Math.max(labels.implicitHeight, root.leadWidth > 0 ? leadHeight : 0)
    readonly property real leadHeight: Math.max(root.check ? checkBox.height : 0, root.leadingWidth > 0 ? leadSlot.childrenRect.height : 0,
        root.useAppIcon ? Tokens.settingsRowPictureSize : root.hasSymbol ? Tokens.settingsRowSymbolSize : 0)
    // The text keeps spacing.sm above and below; a control (a 24 px button, a check box) keeps what a one-line row leaves it, so a
    // row with a push button is a one-line row's height (UI audit 2026-11-05 U19).
    readonly property real controlPad: Math.max(0, Math.min(Tokens.spacingSm, (Tokens.settingsRowHeight - Tokens.controlButtonHeight) / 2))
    readonly property real bodyHeight: root.stacked ? Tokens.spacingSm + root.labelsHeight + Tokens.spacingSm + slot.implicitHeight + root.controlPad
        : Math.max(labels.implicitHeight + 2 * Tokens.spacingSm, Math.max(slot.implicitHeight, root.leadHeight, valueLabel.visible ? valueLabel.implicitHeight : 0) + 2 * root.controlPad)
    // The labels' middle in a side-by-side row; the top of the labels in a stacked one.
    readonly property real middle: root.separator + (root.height - root.separator) / 2

    text: root.title
    width: parent ? parent.width : implicitWidth
    implicitWidth: Tokens.settingsContentMaxWidth
    implicitHeight: root.separator + Math.max(root.minHeight, Math.ceil(root.bodyHeight))
    focusPolicy: root.interactive ? Qt.StrongFocus : Qt.NoFocus
    hoverEnabled: root.interactive
    padding: 0
    Accessible.role: root.interactive ? Accessible.Button : root.valueText !== "" ? Accessible.StaticText : Accessible.Grouping
    Accessible.name: {
        const detail = root.badge > 0 ? countBadge.spoken : root.accessibleDetail !== "" ? root.accessibleDetail : root.valueText;
        if (detail === "")
            return root.title;
        return root.interactive ? root.title + ", " + detail : root.title + ": " + detail;
    }
    Accessible.description: root.subtitle
    Accessible.onPressAction: if (root.interactive && root.visible && root.enabled)
        root.clicked()

    // A click on the row takes the ring away even while it keeps the focus (the ring is the keyboard's alone).
    property bool pointerFocused: false
    onPressed: root.pointerFocused = true
    onActiveFocusChanged: if (!root.activeFocus)
        root.pointerFocused = false
    Keys.onPressed: event => {
        if (!root.interactive || !ActivationKeys.activation(event.key))
            return;
        if (root.visible && root.enabled)
            root.clicked();
        event.accepted = true;
    }

    background: Item {
        Rectangle {
            visible: root.separator > 0 && !root.selected
            x: Tokens.settingsRowInset
            width: parent.width - 2 * Tokens.settingsRowInset
            height: Tokens.appsBorderWidth
            color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
        }

        // Selected (a list the window acts on) or held down (an interactive row): a plate inside the group's edge.
        Rectangle {
            anchors.fill: parent
            anchors.topMargin: root.separator + Tokens.spacingXs / 2
            anchors.leftMargin: Tokens.spacingXs / 2
            anchors.rightMargin: Tokens.spacingXs / 2
            anchors.bottomMargin: Tokens.spacingXs / 2
            radius: Tokens.radiusHighlight
            visible: root.selected || (root.interactive && root.down)
            color: root.selected ? Appearance.colors.selection : Appearance.withAlpha(Appearance.colors.hover, Tokens.controlPressedOpacity)
        }

        // Keyboard focus only (never after a click): the ring inside the group's edge.
        Item {
            anchors.fill: parent
            anchors.margins: Tokens.controlFocusOutline + Tokens.controlFocusGap
            anchors.topMargin: root.separator + Tokens.controlFocusOutline + Tokens.controlFocusGap
            visible: root.interactive && root.visualFocus && !root.pointerFocused

            FocusRing {
                shapeRadius: Tokens.radiusHighlight
            }
        }
    }

    contentItem: Item {
        // The labels' block: centred beside the controls, or at the top of a stacked row.
        readonly property real labelsTop: root.stacked ? root.separator + Tokens.spacingSm + Math.max(0, (root.labelsHeight - labels.implicitHeight) / 2)
            : Math.round(root.middle - labels.implicitHeight / 2)
        readonly property real leadMiddle: root.stacked ? root.separator + Tokens.spacingSm + root.labelsHeight / 2 : root.middle

        // Made for a check row only: a plain row holds no hidden box.
        Loader {
            id: checkBox
            active: root.check
            visible: root.check
            x: Tokens.settingsRowInset
            y: Math.round(parent.leadMiddle - height / 2)
            sourceComponent: CheckBox {
                enabled: root.checkEnabled
                accessibleName: root.checkAccessibleName
                checked: root.checkedState
                onToggled: root.checkToggled(checked)
            }
        }

        Icon {
            id: symbolIcon
            objectName: "rowSymbol"
            visible: root.hasSymbol && !root.hasPicture
            x: root.labelX - Tokens.spacingMd - Tokens.settingsRowSymbolSize + (Tokens.settingsRowSymbolSize - width) / 2
            y: Math.round(parent.leadMiddle - height / 2)
            name: root.symbol
            size: Tokens.settingsRowSymbolSize
            color: root.selected ? Appearance.colors.selectionText : root.symbolColor
            opacity: root.dimmed ? Tokens.materialDisabledOpacity : 1
        }

        AppIcon {
            visible: root.useAppIcon
            x: root.labelX - Tokens.spacingMd - Tokens.settingsRowPictureSize
            y: Math.round(parent.leadMiddle - height / 2)
            width: Tokens.settingsRowPictureSize
            height: width
            icon: root.appIcon
        }

        Item {
            id: leadSlot
            visible: root.leadingWidth > 0
            x: root.labelX - Tokens.spacingMd - root.leadingWidth
            y: Math.round(parent.leadMiddle - height / 2)
            width: root.leadingWidth
            height: childrenRect.height
        }

        Column {
            id: labels
            x: root.labelX
            y: parent.labelsTop
            width: root.labelWidth
            spacing: 0
            opacity: root.dimmed ? Tokens.materialDisabledOpacity : 1

            Text {
                id: titleText
                objectName: "rowTitle"
                textFormat: Text.PlainText
                width: parent.width
                text: root.title
                visible: root.title !== ""
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                color: root.selected ? Appearance.colors.selectionText : Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize

                HoverHandler {
                    id: titleHover
                    enabled: titleText.truncated
                }
            }

            Row {
                visible: root.subtitle !== ""
                width: parent.width
                spacing: Tokens.spacingXs

                Rectangle {
                    visible: root.hasDot
                    // Centred on the line's capitals.
                    y: subtitleText.y + subtitleText.baselineOffset - subtitleMetrics.capitalHeight / 2 - height / 2
                    width: Tokens.settingsRowDotSize
                    height: width
                    radius: width / 2
                    color: root.dotColor
                }

                Text {
                    id: subtitleText
                    objectName: "rowSubtitle"
                    textFormat: Text.PlainText
                    width: parent.width - (root.hasDot ? Tokens.settingsRowDotSize + parent.spacing : 0)
                    text: root.subtitle
                    wrapMode: Text.Wrap
                    color: root.selected ? Appearance.colors.selectionText : Appearance.windowSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                }

                FontMetrics {
                    id: subtitleMetrics
                    font: subtitleText.font
                }
            }
        }

        Text {
            id: valueLabel
            objectName: "rowValue"
            textFormat: Text.PlainText
            visible: root.valueText !== ""
            // The natural width comes from TextMetrics, not from this Text's implicitWidth, which changes as the text elides.
            width: Math.min(root.valueNatural, root.maxValueWidth)
            x: (root.stacked || !root.hasControls ? root.trailEnd - root.badgeWidth : slot.x - Tokens.spacingSm) - width
            y: root.stacked ? parent.labelsTop + (titleText.visible ? titleText.y : 0) : Math.round(root.middle - height / 2)
            text: root.valueText
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignRight
            color: root.selected ? Appearance.colors.selectionText : Appearance.windowSecondary
            opacity: root.dimmed ? Tokens.materialDisabledOpacity : 1
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize

            HoverHandler {
                id: valueHover
                enabled: valueLabel.truncated
            }
        }

        Row {
            id: slot
            objectName: "rowControls"
            // Side by side: before the value's column end, centred on the row; stacked: under the labels, at the title's edge.
            x: root.stacked ? root.labelX : root.trailEnd - root.badgeWidth - width
            y: root.stacked ? Math.round(root.separator + Tokens.spacingSm + root.labelsHeight + Tokens.spacingSm) : Math.round(root.middle - height / 2)
            width: root.wide ? (root.stacked ? root.trailEnd - root.badgeWidth - root.labelX : root.sideControlWidth) : implicitWidth
            spacing: Tokens.spacingSm
        }

        CountBadge {
            id: countBadge
            x: root.trailEnd - width
            y: Math.round(root.middle - height / 2)
            count: root.badge
        }

        Icon {
            id: chevron
            visible: root.navigation
            x: root.width - width - Tokens.settingsNavChevronInset
            y: Math.round(root.middle - height / 2)
            name: "chevron-right"
            size: Tokens.settingsNavChevronSize
            color: Appearance.withAlpha(root.selected ? Appearance.colors.selectionText : Appearance.colors.text, Tokens.settingsNavChevronOpacity)
        }

        TextMetrics {
            id: titleMetrics
            font: titleText.font
            text: root.title
        }

        TextMetrics {
            id: valueMetrics
            font: valueLabel.font
            text: root.valueText
        }

        // The whole title, or the whole value, of one that ends in an ellipsis (R-8.5), over the window's content so no
        // neighbouring row or pane edge covers it.
        Tooltip {
            id: tip
            objectName: "rowTooltip"
            readonly property Item host: titleHover.hovered ? titleText : valueHover.hovered ? valueLabel : null
            readonly property Item overlay: root.Window.window ? root.Window.window.contentItem : null
            readonly property point place: tip.host && tip.overlay ? tip.host.mapToItem(tip.overlay, 0, tip.host.height) : Qt.point(0, 0)
            parent: tip.overlay ?? root
            z: 10
            text: tip.host === valueLabel ? root.valueText : root.title
            shown: tip.host !== null
            maxWidth: tip.overlay ? tip.overlay.width - 2 * Tokens.spacingSm : 0
            x: tip.overlay ? Math.round(Math.max(Tokens.spacingSm, Math.min(tip.overlay.width - width - Tokens.spacingSm, tip.place.x))) : 0
            y: Math.round(tip.place.y + Tokens.spacingXs)
        }
    }
}
