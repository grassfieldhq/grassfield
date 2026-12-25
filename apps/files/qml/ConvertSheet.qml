pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Convert Images… (docs/specs/files.md "The Files tools of lot 9"; R-6.14.6): the format, the size and the quality of the new
// images, and whether they keep the location and camera details. The choices stay for the next time while Files runs, but for the
// details: they are removed unless that is asked for each time. FilesApp.convertImages does the work.
Sheet {
    id: sheet

    required property var app
    property var urls: []
    property var model: null

    function convert(urls: var, model: var): void {
        sheet.urls = urls;
        sheet.model = model;
        details.checked = false;
        sheet.open();
    }

    readonly property var options: ({
        format: parseInt(format.value), resize: parseInt(size.value), amount: parseInt(amount.text) || 0, quality: Math.round(quality.value),
        keepDetails: details.checked
    })

    title: sheet.urls.length === 1 ? qsTr("Convert Image") : qsTr("Convert %n Images", "", sheet.urls.length)
    message: qsTr("The originals stay as they are. The new images are saved beside them.")
    confirmText: qsTr("Convert")
    confirmEnabled: size.value === "0" || amount.acceptableInput
    confirmHandler: () => {
        sheet.app.convertImages(sheet.urls, sheet.options, sheet.model);
        return "";
    }

    component Labelled: Row {
        id: labelled
        property string label: ""
        default property alias control: slot.data
        width: parent ? parent.width : 0
        spacing: Tokens.spacingSm

        ElidedText {
            width: Tokens.filesInfoLabelWidth
            height: slot.height
            textFormat: Text.PlainText
            verticalAlignment: Text.AlignVCenter
            text: labelled.label
            color: Appearance.windowSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            Accessible.ignored: true
        }
        Row {
            id: slot
            width: labelled.width - Tokens.filesInfoLabelWidth - labelled.spacing
            height: Tokens.controlButtonHeight
            spacing: Tokens.spacingSm
        }
    }

    Column {
        width: parent.width
        spacing: Tokens.spacingSm

        Labelled {
            label: qsTr("Format")
            SegmentedControl {
                id: format
                accessibleName: qsTr("Format")
                // ImageConvert::Format.
                model: [{id: "1", text: qsTr("JPEG")}, {id: "0", text: qsTr("PNG")}, {id: "2", text: qsTr("WebP")}]
                value: "1"
                onPicked: id => format.value = id
            }
        }

        Labelled {
            label: qsTr("Size")
            // ImageConvert::Resize. Never larger than the original.
            ComboBox {
                id: size
                accessibleName: qsTr("Size")
                model: [{id: "0", text: qsTr("Original Size")}, {id: "1", text: qsTr("Percent")}, {id: "2", text: qsTr("Longest Side")}]
                value: "0"
                onPicked: id => {
                    if (id === size.value)
                        return;
                    size.value = id;
                    amount.text = id === "1" ? "50" : "2048";
                }
            }
            TextField {
                id: amount
                visible: size.value !== "0"
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.filesCriteriaValueWidth / 2
                accessibleName: size.value === "1" ? qsTr("Percent of the original size") : qsTr("Longest side in pixels")
                inputMethodHints: Qt.ImhDigitsOnly
                validator: IntValidator {
                    bottom: 1
                    top: size.value === "1" ? 100 : 65535
                }
            }
            Text {
                textFormat: Text.PlainText
                visible: amount.visible
                height: parent.height
                verticalAlignment: Text.AlignVCenter
                text: size.value === "1" ? qsTr("%") : qsTr("px")
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                Accessible.ignored: true
            }
        }

        // A PNG loses nothing: it has no quality to choose.
        Labelled {
            label: qsTr("Quality")
            visible: format.value !== "0"
            Slider {
                id: quality
                width: Tokens.filesCriteriaValueWidth
                anchors.verticalCenter: parent.verticalCenter
                accessibleName: qsTr("Quality")
                from: 1
                to: 100
                value: 85
                stepSize: 5
                onMoved: v => quality.value = Math.round(v)
            }
            Text {
                textFormat: Text.PlainText
                height: parent.height
                verticalAlignment: Text.AlignVCenter
                text: Math.round(quality.shown)
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
                Accessible.ignored: true
            }
        }

        CheckBox {
            id: details
            text: qsTr("Keep Location and Camera Details")
        }
    }
}
