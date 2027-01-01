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
//   - choice row: `radio` (a radio button before the title: `checkedState` in, radioPicked() out), one of several rows of which one holds;
//   - the row of one switch, or of one check box: a click anywhere on it is a click on that control (R-5.4.3: a switch is 16 px
//     tall in a row of 38). A row with several controls keeps each to itself;
//   - a monochrome `symbol` in the secondary ink (never a coloured tile), an app's picture (`appIcon`) or a picture of the
//     page's own (`leading`) before the title.
// Heights come from one scale (settings.rowHeight, settings.rowHeightTall; both follow density, R-5.4.2) and grow with the
// text (Text Size). The layout is fluid (R-8.5): when the title cannot keep the label column (settings.groupLabelWidth, or its
// own width when shorter) beside the controls, or would need more than its three lines there, the controls go under it; past three
// lines it ends in an ellipsis with the whole title in a tooltip.
T.AbstractButton {
    id: root


    // The window's device pixels per logical pixel (PixelGrid, ADR-0073).
    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    property string title: ""
    property string subtitle: ""
    // The row's name for the searches that lead straight to it (SearchIndex.places, "<page>#<place>"), "" for none; and the moment it
    // is marked once it was found (SettingsPage.showPlace).
    property string place: ""
    property bool marked: false
    // Read-only value shown before the controls (About, Keyboard), or before the chevron of a navigation row.
    property string valueText: ""
    // A monochrome symbol of the shared set before the title, in `symbolColor` (the window's secondary ink).
    property string symbol: ""
    property color symbolColor: Appearance.windowSecondary
    // A symbol of the pane's own in the symbol's column, instead of `symbol`, declared as a Component: Updates' Grassfield rows
    // draw the Grassfield mark (a GrassfieldMark) in the brand green. Dimmed with the row as a symbol is.
    property Component symbolComponent: null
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
    // Choice row: a radio button before the title; a click anywhere on the row picks it.
    property bool radio: false
    signal radioPicked
    readonly property bool marks: root.check || root.radio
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
    // The one control of the row, a switch (null: none, another kind, or several).
    readonly property Toggle soleSwitch: slot.visibleChildren.length === 1 ? slot.visibleChildren[0] as Toggle : null
    // The separator above every row but the first takes its pixel.
    readonly property real separator: root.Positioner.index > 0 ? PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio) : 0
    readonly property bool hasSymbol: root.symbol !== "" || root.symbolComponent !== null
    // A picture (an app's icon, a printer) makes the row the tall step; a leading mark no wider than a symbol (Wi-Fi's check) does not.
    readonly property bool hasPicture: root.useAppIcon || root.leadingWidth > Tokens.settingsRowSymbolSize
    readonly property bool hasMark: root.leadingWidth > 0 && !root.hasPicture
    // The leading column: the check box, then the symbol or the picture.
    readonly property real leadWidth: (root.marks ? checkBox.width : 0) + (root.marks && (root.hasSymbol || root.hasPicture || root.hasMark) ? Tokens.spacingSm : 0)
        + (root.hasPicture ? Math.max(root.leadingWidth, root.useAppIcon ? Tokens.settingsRowPictureSize : 0) : Math.max(root.leadingWidth, root.hasSymbol ? Appearance.symbolSize(Tokens.settingsRowSymbolSize) : 0))
    // What the row holds stands on whole device pixels when the row does (PixelGrid, ADR-0073): the inset is 12.5 of them at 1.25, where
    // an edge is soft and a letter loses a column (GF-RQ-301).
    readonly property real inset: root.grid(Tokens.settingsRowInset)
    readonly property real labelX: root.grid(root.inset + (root.leadWidth > 0 ? root.leadWidth + Tokens.spacingMd : 0))
    // The trailing column: the chevron, the count and the value, then the controls before them.
    readonly property real trailEnd: root.width - root.grid(root.navigation ? Tokens.settingsNavChevronInset + Appearance.symbolSize(Tokens.settingsNavChevronSize) + Tokens.settingsNavValueGap : Tokens.settingsRowInset)
    readonly property real badgeWidth: countBadge.visible ? countBadge.width + Tokens.settingsNavValueGap : 0
    readonly property bool hasControls: slot.visibleChildren.length > 0
    readonly property bool popupAlone: slot.visibleChildren.length === 1 && (slot.visibleChildren[0] as ComboBox)?.inline === true
    readonly property real valueNatural: root.valueText !== "" ? Math.ceil(valueMetrics.advanceWidth) : 0
    // Beside the controls, the labels get what the controls leave; a wide control takes the trailing half.
    readonly property real sideControlWidth: !root.hasControls ? 0 : root.wide ? root.grid((root.trailEnd - root.labelX - Tokens.spacingLg) / 2) : slot.implicitWidth
    readonly property real sideLabelWidth: root.trailEnd - root.badgeWidth - root.labelX
        - (root.hasControls ? root.sideControlWidth + Tokens.spacingLg : 0) - (root.valueNatural > 0 ? Math.min(root.valueNatural, root.maxValueWidth) + Tokens.spacingSm : 0)
    // A value never takes more than the room past the label column.
    readonly property real maxValueWidth: Math.max(0, root.trailEnd - root.badgeWidth - root.labelX - Tokens.settingsGroupLabelWidth - Tokens.spacingSm)
    // The title's own width on one line.
    readonly property real titleNatural: Math.ceil(titleMetrics.advanceWidth)
    // Stacked: the controls go under the labels when the title cannot keep its column beside them (R-8.5).
    readonly property bool stacked: root.hasControls && (root.wide ? root.sideControlWidth < Tokens.settingsRowWideControlMinWidth
        : root.sideLabelWidth < Math.min(root.titleNatural, Tokens.settingsGroupLabelWidth) || root.titleNatural * root.wrapSlack > root.titleLines * root.sideLabelWidth)
    // The title takes three lines at most (R-8.5: at the largest Text Size two cut the longer French ones), and a wrapped line leaves up
    // to a fifth of its width empty at its end.
    readonly property int titleLines: 3
    readonly property real wrapSlack: 1.2
    readonly property real labelWidth: Math.max(0, root.stacked ? root.trailEnd - root.badgeWidth - root.labelX
        - (root.valueNatural > 0 ? Math.min(root.valueNatural, root.maxValueWidth) + Tokens.spacingSm : 0) : root.sideLabelWidth)
    readonly property real minHeight: root.subtitle !== "" || root.hasPicture ? Tokens.settingsRowHeightTall : Tokens.settingsRowHeight
    readonly property real labelsHeight: Math.max(labels.implicitHeight, root.leadWidth > 0 ? leadHeight : 0)
    readonly property real leadHeight: Math.max(root.marks ? checkBox.height : 0, root.leadingWidth > 0 ? leadSlot.childrenRect.height : 0,
        root.useAppIcon ? Tokens.settingsRowPictureSize : root.hasSymbol ? Appearance.symbolSize(Tokens.settingsRowSymbolSize) : 0)
    // The text keeps spacing.sm above and below; a control (a 24 px button, a check box) keeps what a one-line row leaves it, so a
    // row with a push button is a one-line row's height (UI audit 2026-11-05 U19).
    readonly property real controlPad: Math.max(0, Math.min(Tokens.spacingSm, (Tokens.settingsRowHeight - Tokens.controlButtonHeight) / 2))
    // A control taller than a button (pictures to choose from with their names, a slider with its words) keeps the text's spacing.sm: a
    // Dense row leaves a button 2.5 px, and there a picture's ring crossed the group's edge and its name stood on the separator
    // (visual audit of January 2027, VQ-031).
    readonly property real sidePad: slot.implicitHeight > Tokens.controlButtonHeight ? Math.max(root.controlPad, Tokens.spacingSm) : root.controlPad
    readonly property real bodyHeight: root.stacked ? Tokens.spacingSm + root.labelsHeight + Tokens.spacingSm + slot.implicitHeight + root.sidePad
        : Math.max(labels.implicitHeight + 2 * Tokens.spacingSm, slot.implicitHeight + 2 * root.sidePad, Math.max(root.leadHeight, root.valueText !== "" ? Math.ceil(valueLine.height) : 0) + 2 * root.controlPad)
    // The labels' middle in a side-by-side row; the top of the labels in a stacked one.
    readonly property real middle: root.separator + (root.height - root.separator) / 2

    function grid(v: real): real {
        return PixelGrid.snap(v, root.pixelRatio);
    }

    text: root.title
    width: parent ? parent.width : implicitWidth
    implicitWidth: Tokens.settingsContentMaxWidth
    // Whole device pixels (settings.rowHeight 38 is 47.5 at 1.25), so a group's rows stack on the grid (PixelGrid, P9).
    implicitHeight: root.separator + PixelGrid.snapUp(Math.max(root.minHeight, Math.ceil(root.bodyHeight)), root.pixelRatio)
    focusPolicy: root.interactive ? Qt.StrongFocus : Qt.NoFocus
    hoverEnabled: root.interactive
    padding: 0
    Accessible.role: root.interactive ? Accessible.Button : root.valueText !== "" ? Accessible.StaticText : Accessible.Grouping  // button-ok: a row that opens a pane (the one row anatomy)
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
    // Not an action of its own: the click is the switch's, or the check box's. A row that is one says so with onClicked.
    onClicked: {
        if (root.interactive)
            return;
        if (root.check) {
            if (root.checkEnabled)
                root.checkToggled(!root.checkedState);
        } else if (root.radio) {
            if (root.checkEnabled && !root.checkedState)
                root.radioPicked();
        } else if (root.soleSwitch && root.soleSwitch.enabled) {
            root.soleSwitch.forceActiveFocus();
            root.soleSwitch.toggled(!root.soleSwitch.checked);
        }
    }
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
            x: root.inset
            width: parent.width - 2 * root.inset
            height: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)
            color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
        }

        // Selected (a list the window acts on) or held down (an interactive row): a plate inside the group's edge.
        Rectangle {
            anchors.fill: parent
            anchors.topMargin: root.separator + Tokens.settingsRowPlateInset
            anchors.leftMargin: Tokens.settingsRowPlateInset
            anchors.rightMargin: Tokens.settingsRowPlateInset
            anchors.bottomMargin: Tokens.settingsRowPlateInset
            // Concentric with the group's corner (K15).
            radius: Tokens.settingsRowPlateRadius
            visible: root.selected || (root.interactive && root.down)
            color: root.selected ? Appearance.colors.selection : Appearance.withAlpha(Appearance.colors.hover, Tokens.controlPressedOpacity)
        }

        // Found by a search: the hover ink behind the row, there at once and gone a moment later in a fade (motion.normal; Reduce Motion:
        // at most 100 ms). The title above it says what was found; nothing is told by the colour alone.
        Rectangle {
            objectName: "rowMark"
            anchors.fill: parent
            anchors.topMargin: root.separator + Tokens.settingsRowPlateInset
            anchors.leftMargin: Tokens.settingsRowPlateInset
            anchors.rightMargin: Tokens.settingsRowPlateInset
            anchors.bottomMargin: Tokens.settingsRowPlateInset
            radius: Tokens.settingsRowPlateRadius
            color: Appearance.withAlpha(Appearance.colors.hover, Tokens.controlPressedOpacity)
            opacity: root.marked ? 1 : 0
            visible: opacity > 0

            Behavior on opacity {
                enabled: !root.marked
                NumberAnimation {
                    duration: Appearance.duration(Tokens.motionNormal)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curve
                }
            }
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
        readonly property real labelsTop: root.stacked ? root.grid(root.separator + Tokens.spacingSm + Math.max(0, (root.labelsHeight - labels.implicitHeight) / 2))
            : root.grid(root.middle - labels.implicitHeight / 2)
        readonly property real leadMiddle: root.stacked ? root.separator + Tokens.spacingSm + root.labelsHeight / 2 : root.middle

        // Made for a check row and a choice row only: a plain row holds no hidden box.
        Loader {
            id: checkBox
            active: root.marks
            visible: root.marks
            x: root.inset
            y: root.grid(parent.leadMiddle - height / 2)
            sourceComponent: root.radio ? radioMark : checkMark

            Component {
                id: checkMark
                CheckBox {
                    enabled: root.checkEnabled
                    accessibleName: root.checkAccessibleName
                    checked: root.checkedState
                    onToggled: root.checkToggled(checked)
                }
            }

            Component {
                id: radioMark
                RadioButton {
                    enabled: root.checkEnabled
                    accessibleName: root.checkAccessibleName
                    checked: root.checkedState
                    onClicked: root.radioPicked()
                }
            }
        }

        Icon {
            id: symbolIcon
            objectName: "rowSymbol"
            visible: root.hasSymbol && !root.hasPicture && root.symbolComponent === null
            x: root.grid(root.labelX - Tokens.spacingMd - Appearance.symbolSize(Tokens.settingsRowSymbolSize) + (Appearance.symbolSize(Tokens.settingsRowSymbolSize) - width) / 2)
            y: root.grid(parent.leadMiddle - height / 2)
            name: root.symbol
            size: Tokens.settingsRowSymbolSize
            color: root.selected ? Appearance.colors.selectionText : root.symbolColor
            opacity: root.dimmed ? Tokens.materialDisabledOpacity : 1
        }

        Loader {
            id: symbolItem
            objectName: "rowSymbolItem"
            active: root.symbolComponent !== null && !root.hasPicture
            x: root.grid(root.labelX - Tokens.spacingMd - Appearance.symbolSize(Tokens.settingsRowSymbolSize) + (Appearance.symbolSize(Tokens.settingsRowSymbolSize) - width) / 2)
            y: root.grid(parent.leadMiddle - height / 2)
            sourceComponent: root.symbolComponent
            opacity: root.dimmed ? Tokens.materialDisabledOpacity : 1
        }

        AppIcon {
            visible: root.useAppIcon
            x: root.grid(root.labelX - Tokens.spacingMd - Tokens.settingsRowPictureSize)
            y: root.grid(parent.leadMiddle - height / 2)
            width: Tokens.settingsRowPictureSize
            height: width
            icon: root.appIcon
            symbolColor: root.selected ? Appearance.colors.selectionText : Appearance.windowSecondary
        }

        Item {
            id: leadSlot
            visible: root.leadingWidth > 0
            x: root.grid(root.labelX - Tokens.spacingMd - root.leadingWidth)
            y: root.grid(parent.leadMiddle - height / 2)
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

            // Three lines, then an ellipsis with the whole title in the shared tooltip over the row (or while the row holds the
            // keyboard's focus): the one text that may be cut (ElidedText, R-8.5).
            ElidedText {
                id: titleText
                objectName: "rowTitle"
                width: parent.width
                text: root.title
                visible: root.title !== ""
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                maximumLineCount: root.titleLines
                color: root.selected ? Appearance.colors.selectionText : Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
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
                    lineHeightMode: Text.FixedHeight
                    lineHeight: Tokens.typographyCaptionLineHeight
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

        // A cut value shows itself whole in the tooltip under the pointer over it (its own host, so the title's tooltip stays the row's).
        ElidedText {
            id: valueLabel
            objectName: "rowValue"
            host: valueLabel
            visible: root.valueText !== ""
            // The natural width comes from TextMetrics, not from this Text's implicitWidth, which changes as the text elides.
            width: Math.min(root.valueNatural, root.maxValueWidth)
            x: root.grid((root.stacked || !root.hasControls ? root.trailEnd - root.badgeWidth : slot.x - Tokens.spacingSm) - width)
            y: root.stacked ? parent.labelsTop + (titleText.visible ? titleText.y : 0) : root.grid(root.middle - height / 2)
            text: root.valueText
            horizontalAlignment: Text.AlignRight
            color: root.selected ? Appearance.colors.selectionText : Appearance.windowSecondary
            opacity: root.dimmed ? Tokens.materialDisabledOpacity : 1
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
        }

        Row {
            id: slot
            objectName: "rowControls"
            // Side by side: before the value's column end, centred on the row; stacked: under the labels, at the title's edge, but a pop-up
            // (its value is written at its end) stays with the other rows' controls (audit 2, A2b-15: it floated in the middle).
            x: root.stacked && !root.popupAlone ? root.labelX : root.grid(root.trailEnd - root.badgeWidth - width)
            y: root.stacked ? root.grid(root.separator + Tokens.spacingSm + root.labelsHeight + Tokens.spacingSm) : root.grid(root.middle - height / 2)
            width: root.wide ? (root.stacked ? root.trailEnd - root.badgeWidth - root.labelX : root.sideControlWidth) : implicitWidth
            spacing: Tokens.spacingSm
        }

        CountBadge {
            id: countBadge
            x: root.grid(root.trailEnd - width)
            y: root.grid(root.middle - height / 2)
            count: root.badge
        }

        Icon {
            id: chevron
            visible: root.navigation
            x: root.grid(root.width - width - Tokens.settingsNavChevronInset)
            y: root.grid(root.middle - height / 2)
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

        // The value's one line, from its font: the row's height never reads the label's own layout (its implicit height,
        // re-laid while the row's height moves it, made a binding loop on bodyHeight in the sheets).
        FontMetrics {
            id: valueLine
            font: valueLabel.font
        }
    }
}
