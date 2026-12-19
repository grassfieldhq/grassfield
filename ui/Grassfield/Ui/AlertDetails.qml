pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T

// An alert's Details (docs/design-system.md section 12.10; the UI audit of 2026-12-09, section 10.5): the identifiers behind the
// alert's plain sentences (a polkit action, the program it runs, the service that asked), out of sight until asked for. A
// disclosure, "Details" and its chevron, reached with Tab and opened or closed with Space or Return or a click, then the lines
// under it: each a label and its value, plain text, wrapped anywhere and capped in lines, read whole by assistive technologies.
// Display only: it shows what the host gives and answers nothing; it takes the focus only while it is enabled (a security sheet
// disables it while its window keeps the keys on its sink).
Column {
    id: root

    // [{key, label, value}]: plain text; a line with an empty value is left out. `key` names the line (objectName
    // "alertDetail_<key>").
    property var lines: []
    property bool expanded: false
    // Rendered lines of a value (elided past them).
    property int maximumLines: 2
    readonly property var shownLines: (root.lines || []).filter(line => line && String(line.value ?? "") !== "")

    visible: root.shownLines.length > 0
    spacing: Tokens.spacingXs

    function toggle(): void {
        root.expanded = !root.expanded;
    }

    T.AbstractButton {
        id: disclosure
        objectName: "alertDetailsToggle"

        enabled: root.enabled
        focusPolicy: Qt.StrongFocus
        hoverEnabled: true
        implicitWidth: Math.ceil(chevron.width + Tokens.spacingXs + label.implicitWidth)
        implicitHeight: Math.max(Tokens.densityMinHit, label.implicitHeight)
        width: Math.min(root.width, implicitWidth)
        Accessible.role: Accessible.Button
        Accessible.name: qsTr("Details")
        // Accessible.expandable and Accessible.expanded are Qt 6.12; a direct assignment fails the whole component on 6.11 (the
        // polkit agent with it), so they are bound only where the attached object has them.
        Binding {
            target: disclosure.Accessible
            property: "expandable"
            value: true
            when: "expandable" in disclosure.Accessible
        }
        Binding {
            target: disclosure.Accessible
            property: "expanded"
            value: root.expanded
            when: "expanded" in disclosure.Accessible
        }
        Accessible.onPressAction: if (disclosure.visible && disclosure.enabled)
            root.toggle()
        onClicked: root.toggle()

        // Space, Return and Enter toggle it (the shared activation keys); a hidden or disabled one swallows them and acts on none.
        Keys.onPressed: event => {
            if (!ActivationKeys.activation(event.key))
                return;
            if (disclosure.visible && disclosure.enabled)
                root.toggle();
            event.accepted = true;
        }

        contentItem: Item {
            Icon {
                id: chevron
                anchors.verticalCenter: parent.verticalCenter
                name: root.expanded ? "chevron-down" : "chevron-right"
                size: Tokens.menuIconSize
                color: Appearance.colors.textSecondary
            }

            ElidedText {
                id: label
                x: chevron.width + Tokens.spacingXs
                width: parent.width - x
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: qsTr("Details")
                color: Appearance.colors.textSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
                font.weight: Tokens.typographyTitleWeight
                Accessible.ignored: true
            }
        }

        FocusRing {
            shapeRadius: Tokens.radiusControl
            visible: disclosure.visualFocus
        }
    }

    Repeater {
        model: root.expanded ? root.shownLines : []

        ElidedText {
            required property var modelData
            objectName: "alertDetail_" + (modelData.key ?? "")
            width: root.width
            textFormat: Text.PlainText
            text: modelData.label !== undefined && modelData.label !== "" ? qsTr("%1: %2").arg(modelData.label).arg(modelData.value) : String(modelData.value)
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            wrapMode: Text.WrapAnywhere
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            maximumLineCount: root.maximumLines
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }
    }
}
