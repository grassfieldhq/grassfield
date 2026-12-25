import QtQuick
import Grassfield.Ui

// The text of a paste that could run by itself, in the alert that asks (docs/specs/terminal.md TM22): whole, line by line, with what
// could reorder or hide it written out. The sheet scrolls when it is long; past a limit it says how much is left.
Rectangle {
    id: root

    property string text: ""
    readonly property int limit: 20000

    visible: root.text !== ""
    height: visible ? body.height + 2 * Tokens.spacingSm : 0
    radius: Tokens.radiusControl
    color: Appearance.withAlpha(Appearance.colors.fill, Appearance.fillOpacity)

    Text {
        id: body
        objectName: "pasted"
        x: Tokens.spacingSm
        y: Tokens.spacingSm
        width: parent.width - 2 * x
        textFormat: Text.PlainText
        wrapMode: Text.WrapAnywhere
        text: {
            const start = root.text.slice(0, root.limit).replace(/\r\n?/g, "\n").split("\n").map(line => DisplayName.text(line)).join("\n");
            const more = root.text.length - root.limit;
            return more > 0 ? start + "\n" + (more === 1 ? qsTr("… and 1 more character") : qsTr("… and %n more characters", "", more)) : start;
        }
        color: Appearance.colors.text
        font.family: Tokens.typographyMonoFamily
        font.pixelSize: Tokens.typographyCalloutSize
        lineHeightMode: Text.FixedHeight
        lineHeight: Tokens.typographyCalloutLineHeight
        Accessible.role: Accessible.StaticText
        Accessible.name: text
    }
}
