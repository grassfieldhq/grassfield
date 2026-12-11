pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Displays' resolution (UI audit of 2026-12-09, 5.10, which retired the five window thumbnails of another system's chooser): one
// row of the group, "Resolution" with what the choice looks like on the right ("Looks like 1440 × 900", "(default)" on
// Hyprland's default), a stepped slider across the group with one stop per choice, "Larger text" under its start and "More
// room" under its end. The choices and their order do not change (Displays.scaleChoices, largest text first). A drag shows the
// choice under the pointer and chooses at the release; an arrow key, Home or End chooses at once (`chosen(index)`, the trial
// and its sheet follow), never the choice already in use.
Item {
    id: root

    // Displays.scaleChoices: [{scale, width, height, isDefault}], largest text first.
    property var choices: []
    // The choice in use (-1: none), and the one being tried, shown as chosen until the display says so.
    property int current: -1
    property int pending: -1
    property bool settable: true

    signal chosen(int index)

    readonly property int shown: root.pending >= 0 ? root.pending : root.current
    // The choice the slider stands on: the pointer's while it drags, else the one shown.
    // Read from the slider only while it is held: otherwise the host's choice, so that a choice made at the release (which
    // drops the slider's held value) does not have this binding read the slider while it changes (a binding loop on `shown`).
    readonly property int pointed: root.choices.length === 0 ? -1 : slider.pressed ? root.stopAt(slider.shown) : Math.max(0, Math.min(root.choices.length - 1, root.shown))
    readonly property string valueText: {
        const c = root.pointed >= 0 ? root.choices[root.pointed] : null;
        if (!c)
            return "";
        return c.isDefault ? qsTr("Looks like %1 × %2 (default)").arg(c.width).arg(c.height) : qsTr("Looks like %1 × %2").arg(c.width).arg(c.height);
    }

    // The stop nearest a slider position.
    function stopAt(position: real): int {
        return Math.max(0, Math.min(root.choices.length - 1, Math.round(position)));
    }

    // The slider stands on `index`: it shows the host's choice again, and the host hears of a new one.
    function choose(index: int): void {
        slider.reset();
        if (root.settable && index >= 0 && index !== root.shown)
            root.chosen(index);
    }

    width: parent ? parent.width : implicitWidth
    implicitHeight: column.implicitHeight
    Accessible.role: Accessible.Grouping
    Accessible.name: qsTr("Resolution")

    Column {
        id: column
        x: Tokens.settingsRowInset
        width: root.width - 2 * Tokens.settingsRowInset
        bottomPadding: Tokens.spacingMd

        Item {
            width: parent.width
            height: Tokens.settingsRowHeight

            ElidedText {
                id: titleText
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width / 2)
                text: qsTr("Resolution")
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                Accessible.ignored: true
            }

            ElidedText {
                objectName: "resolutionValue"
                textFormat: Text.PlainText
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width - titleText.width - Tokens.spacingLg)
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideLeft
                text: root.valueText
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                Accessible.ignored: true
            }
        }

        Slider {
            id: slider
            objectName: "resolutionSlider"
            width: parent.width
            from: 0
            to: Math.max(1, root.choices.length - 1)
            stops: root.choices.length
            value: Math.max(0, root.shown)
            enabled: root.settable && root.choices.length > 1
            accessibleName: qsTr("Resolution")
            Accessible.description: root.valueText
            onMoved: v => {
                if (!slider.pressed)
                    root.choose(Math.round(v));
            }
            onReleased: root.choose(root.stopAt(slider.shown))
        }

        Item {
            width: parent.width
            height: Tokens.spacingXs
        }

        // The two ends in words, under the slider's ends (the caption size; the French words fit at +30 %).
        Item {
            width: parent.width
            height: Math.max(largerText.implicitHeight, moreRoom.implicitHeight)

            ElidedText {
                id: largerText
                objectName: "resolutionLargerText"
                textFormat: Text.PlainText
                width: Math.min(implicitWidth, (parent.width - Tokens.spacingLg) / 2)
                text: qsTr("Larger text")
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
            }

            ElidedText {
                id: moreRoom
                objectName: "resolutionMoreRoom"
                textFormat: Text.PlainText
                anchors.right: parent.right
                width: Math.min(implicitWidth, (parent.width - Tokens.spacingLg) / 2)
                horizontalAlignment: Text.AlignRight
                text: qsTr("More room")
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
            }
        }
    }
}
