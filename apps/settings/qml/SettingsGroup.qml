import QtQuick
import Grassfield.Ui

// Rounded inset list: rows (SettingsRow, or any Item) are stacked with a separator between them, on a light group fill
// without a border. An optional caption sits above the list, a footnote below it. The caption is Grassfield.Ui's one section
// header (SectionHeader, docs/design-system.md section 12.21): the title in Inter 13/600, an optional description under it in
// Callout, at the rows' inset.
Item {
    id: root

    property string caption: ""
    // A line under the caption that says what the section is for (Login Items: "These items will open
    // automatically when you log in.").
    property string captionDetail: ""
    property string footnote: ""
    // Something of the section is under way (Wi-Fi > Other Networks while it scans): a spinner at the caption's right.
    property bool busy: false
    // No group fill: the rows are groups of their own (Network > Other Services).
    property bool plain: false
    default property alias rows: column.data
    // The caption, for tests.
    readonly property alias header: header

    width: parent ? parent.width : implicitWidth
    // A hidden caption or footnote keeps its implicit height, so only visible ones count.
    implicitHeight: column.y + column.height + (footnoteText.visible ? footnoteText.height : 0)
    // The caption's baseline: 13 below the pane's content top for the first group, 43 below the previous group's end
    // otherwise (the page's column already puts settingsGroupGap between them); its group starts at the header's foot.
    readonly property real captionBaseline: root.Positioner.index > 0 ? Tokens.settingsCaptionGap - Tokens.settingsGroupGap : Tokens.settingsCaptionFirstBaseline
    implicitWidth: Tokens.settingsContentMaxWidth
    Accessible.role: Accessible.Grouping
    Accessible.name: root.caption

    // The title's first baseline on captionBaseline; the rows' inset on both sides (a long caption or description wraps).
    SectionHeader {
        id: header
        objectName: "settingsGroupHeader"
        visible: root.caption !== ""
        width: parent.width - Tokens.settingsRowInset
        y: root.captionBaseline - baselineOffset
        inset: Tokens.settingsRowInset
        text: root.caption
        detail: root.captionDetail
    }

    Spinner {
        visible: header.visible && root.busy
        x: root.width - width - Tokens.settingsSpinnerInset
        // Centred on the title's capitals.
        y: header.y + header.baselineOffset - captionMetrics.capitalHeight / 2 - height / 2
    }

    // The section header's title font (the Headline role).
    FontMetrics {
        id: captionMetrics
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyHeadlineSize
        font.weight: Tokens.typographyTitleWeight
    }

    Rectangle {
        visible: !root.plain
        anchors.fill: column
        radius: Tokens.radiusGroup
        color: Appearance.colors.groupFill
        // Increase Contrast outlines the group; otherwise the fill alone separates it.
        border.width: Appearance.increaseContrast ? Tokens.controlBorderWidth : 0
        border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
    }

    Column {
        id: column
        // At the section header's foot, which ends with the header's gap to its group.
        y: header.visible ? Math.round(header.y + header.height) : 0
        width: parent.width
    }

    Text {
        id: footnoteText
        textFormat: Text.PlainText
        visible: root.footnote !== ""
        y: column.y + column.height
        topPadding: Tokens.spacingXs
        bottomPadding: Tokens.spacingSm
        width: parent.width
        leftPadding: Tokens.settingsRowInset
        rightPadding: Tokens.settingsRowInset
        text: root.footnote
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
        wrapMode: Text.Wrap
    }
}
