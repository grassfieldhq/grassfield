pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The Weather widget's Edit Location… (ADR-0045 OC-14): a popover on the menus' glass where the widget's menu was (the
// edit stays beside the widget): the place to look up, prefilled with Omarchy's saved one, a line saying what an
// empty field means, Cancel and Done. Return or Done saves it through WeatherSampler.setLocation (Omarchy's own
// `omarchy-weather-location --set <name>`, `--clear` when empty: back to the place wttr.in finds from the IP address); Esc,
// Cancel or a click outside (the host's) closes without saving. The host places it, gives it the keyboard and a blur region
// of its shape (`surface`, Tokens.radiusPopover: a popover's corner, as the Emoji & Characters popover's).
FocusScope {
    id: root

    signal closed

    readonly property Item surface: glass

    width: Tokens.widgetWeatherEditorWidth
    height: column.implicitHeight + 2 * Tokens.spacingMd
    Accessible.role: Accessible.Dialog
    Accessible.name: qsTr("Weather location")
    Keys.onEscapePressed: root.closed()

    // The name is looked up first: one the service does not know keeps the popover open with the reason, and the saved place stays
    // (audit of 2026-12-25: a mistyped town replaced it, and the widget then only said that the weather was unavailable). Without a
    // network the name is saved as it is.
    property bool checking: false
    property string problem: ""

    function save(): void {
        if (root.checking)
            return;
        root.checking = true;
        root.problem = "";
        WeatherSampler.checkPlace(field.text, verdict => {
            root.checking = false;
            if (verdict === "unknown") {
                root.problem = qsTr("Place not found. Check its spelling, or add its country: “Lyon, France”.");
                field.forceActiveFocus();
                return;
            }
            WeatherSampler.setLocation(field.text);
            root.closed();
        });
    }

    // The one popover (Grassfield.Ui's Popover, docs/design-system.md section 12.10; UI audit of 2026-12-12, K6): the panel Mist
    // at the menu's elevation and the floating corner (radius.popover), which the host's blur region takes. No tail: it opens
    // where the widget's menu was, at a point.
    Popover {
        id: glass
        objectName: "locationPopover"
        anchors.fill: parent
    }

    // Clicks on the popover stay on it.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    Column {
        id: column
        x: Tokens.spacingMd
        y: Tokens.spacingMd
        width: root.width - 2 * Tokens.spacingMd
        spacing: Tokens.spacingSm

        WidgetLabel {
            width: parent.width
            text: qsTr("Location")
            font.weight: Tokens.typographyTitleWeight
        }

        TextField {
            id: field
            width: parent.width
            focus: true
            text: WeatherSampler.location.name
            placeholderText: qsTr("City or place")
            accessibleName: qsTr("Location")
            maximumLength: Tokens.widgetWeatherLocationMaxChars
            onAccepted: root.save()
            onTextChanged: root.problem = ""
            Component.onCompleted: selectAll()
        }

        WidgetLabel {
            objectName: "locationProblem"
            width: parent.width
            visible: root.problem !== ""
            text: root.problem
            size: Tokens.typographyCaptionSize
            color: Appearance.colors.danger
            wrapMode: Text.WordWrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            elide: Text.ElideNone
            Accessible.role: Accessible.AlertMessage
            Accessible.name: root.problem
        }

        WidgetLabel {
            width: parent.width
            visible: root.problem === ""
            text: qsTr("Leave it empty to use the place wttr.in finds from your IP address.")
            size: Tokens.typographyCaptionSize
            color: Appearance.colors.textSecondary
            wrapMode: Text.WordWrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            elide: Text.ElideNone
        }

        Row {
            anchors.right: parent.right
            spacing: Tokens.spacingSm

            Button {
                push: true
                text: qsTr("Cancel")
                onClicked: root.closed()
            }

            Button {
                push: true
                primary: true
                enabled: !root.checking
                text: root.checking ? qsTr("Looking…") : qsTr("Done")
                onClicked: root.save()
            }
        }
    }
}
