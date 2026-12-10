import QtQuick

// A heading in Fraunces (cahier des charges R-5.3.2, R-5.3.5; docs/design-system.md section 5; ADR-0069): the page titles of
// Settings, the Store, About Grassfield and Quoi de neuf, the first run, the brand. `role` picks the size of the hierarchy:
// "large" (typography.headingLarge, 44), "page" (typography.heading, 34, the default) or "small" (typography.headingSmall, 26);
// each follows Text Size (textScale) and never density. Weight, softness and wonky come from the tokens, the optical size from
// the size (HeadingFont.axes). A text too long for its width ends with an ellipsis, shows the whole text in a tooltip and
// keeps it as its accessible name (ElidedText, R-8.5). Never for running text, menus, controls, tables, Search or the menu bar (R-5.3.2).
ElidedText {
    id: root

    property string role: "page"

    readonly property int roleSize: role === "large" ? Tokens.typographyHeadingLarge : role === "small" ? Tokens.typographyHeadingSmall : Tokens.typographyHeading

    textFormat: Text.PlainText
    color: Appearance.colors.text
    maximumLineCount: 1
    font.family: HeadingFont.family
    font.pixelSize: root.roleSize
    font.weight: Tokens.typographyHeadingWeight
    // From the role size, not font.pixelSize: reading the font it sets made a binding loop on font.variableAxes.
    font.variableAxes: HeadingFont.axes(root.roleSize, Tokens.typographyHeadingWeight)

    Accessible.role: Accessible.Heading
    Accessible.name: root.text
}
