import QtQuick

// The one caption of a group of rows (docs/design-system.md section 12.21, Section header; section 5: Headline, Group headers;
// the UI audit of 2026-12-09, 8.4: one section anatomy): the title in Inter 13/600 in the surface's text colour, an optional
// description under it in Callout (12) in the secondary colour, both from the leading edge of the group's labels. Never
// Fraunces, never bold 700, never capitals, never a title repeated in a card. A heading for assistive technologies.
// Put it above the group; `inset` lines it up with the labels inside the group (the group's row inset). Its height ends with
// the gap to the group (spacing.sm): the group starts at its bottom. Its baseline is the title's first one (anchors.baseline,
// or a host that sets a section's first baseline). A title too long for its width (French, Text Size) wraps (R-8.5).
Item {
    id: root

    // The section's title, in sentence case ("Battery", "Displays connected").
    property string text: ""
    // An optional sentence under the title: what the group is for (Callout, secondary colour, wraps).
    property string detail: ""
    // From the item's leading edge to the title: the labels' inset inside the group below.
    property real inset: 0
    // The title's colour, and the description's: the text colour; the window's secondary text in an app, the material's in the
    // shell (Appearance.windowSecondary follows the surface and Increase Contrast).
    property color color: Appearance.colors.text
    property color detailColor: Appearance.windowSecondary

    readonly property real textWidth: Math.max(0, root.width - root.inset)

    implicitWidth: root.inset + Math.ceil(Math.max(title.implicitWidth, description.visible ? description.implicitWidth : 0))
    implicitHeight: Math.ceil(column.implicitHeight) + Tokens.spacingSm
    baselineOffset: column.y + title.y + title.baselineOffset
    Accessible.role: Accessible.Heading
    Accessible.name: root.text
    Accessible.description: root.detail

    Column {
        id: column
        x: root.inset
        width: root.textWidth
        spacing: Tokens.spacingXs

        Text {
            id: title
            objectName: "sectionTitle"
            width: parent.width
            textFormat: Text.PlainText
            text: root.text
            wrapMode: Text.Wrap
            color: root.color
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyHeadlineSize
            font.letterSpacing: Appearance.tracking(Tokens.typographyHeadlineSize)
            font.weight: Tokens.typographyTitleWeight
            Accessible.ignored: true
        }

        Text {
            id: description
            objectName: "sectionDetail"
            visible: root.detail !== ""
            width: parent.width
            textFormat: Text.PlainText
            text: root.detail
            wrapMode: Text.Wrap
            color: root.detailColor
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCalloutSize
            font.letterSpacing: Appearance.tracking(Tokens.typographyCalloutSize)
            font.weight: Tokens.typographySmallWeight
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCalloutLineHeight
            Accessible.ignored: true
        }
    }
}
