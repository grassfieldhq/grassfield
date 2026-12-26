import QtQuick
import Grassfield.Ui
import "Crop.js" as Crop

// Save a Copy (docs/specs/preview.md P15): the picture, or the part a crop keeps, in another size or another format, always as a new
// file beside it: the picture itself is never written. `width` × `height`: the pixels there are to save.
Sheet {
    id: root

    property string fileName: ""
    property var formats: []
    property int pictureWidth: 1
    property int pictureHeight: 1
    property bool cropped: false
    property string format: "png"

    // {width, format}, for PreviewApp.saveCopy.
    signal chosen(var options)

    function ask(name: string, width: int, height: int, cropped: bool, formats: var): void {
        root.fileName = name;
        root.pictureWidth = Math.max(1, width);
        root.pictureHeight = Math.max(1, height);
        root.cropped = cropped;
        root.formats = formats;
        root.format = Crop.formatOf(name, formats);
        widthBox.value = root.pictureWidth;
        root.open();
    }

    objectName: "saveCopySheet"
    title: root.cropped ? qsTr("Save this part of “%1” as a copy").arg(DisplayName.text(root.fileName)) : qsTr("Save a copy of “%1”").arg(DisplayName.text(root.fileName))
    message: qsTr("The copy is put beside it. The picture itself stays as it is.")
    confirmText: qsTr("Save")
    onAccepted: root.chosen({width: widthBox.value, format: root.format})

    Row {
        spacing: Tokens.spacingSm

        Text {
            width: Math.max(implicitWidth, formatLabel.implicitWidth)
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: qsTr("Width")
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
        }
        SpinBox {
            id: widthBox
            objectName: "copyWidth"
            accessibleName: qsTr("Width in pixels")
            from: 1
            // Never larger than the pixels there are: more would only be blur.
            to: root.pictureWidth
            stepSize: Math.max(1, Math.round(root.pictureWidth / 100))
            editable: true
        }
        Text {
            objectName: "copyHeight"
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: qsTr("× %1 pixels").arg(Crop.heightFor(widthBox.value, root.pictureWidth, root.pictureHeight))
            font.features: {"tnum": 1}
            color: Appearance.colors.textSecondary
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
        }
    }

    Row {
        spacing: Tokens.spacingSm

        Text {
            id: formatLabel
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: qsTr("Format")
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
        }
        ComboBox {
            objectName: "copyFormat"
            accessibleName: qsTr("Format")
            model: root.formats.map(f => ({id: f, text: f === "jpeg" ? qsTr("JPEG (small, for photos)") : f === "png" ? qsTr("PNG (exact)") : qsTr("WebP (smallest)")}))
            value: root.format
            onPicked: id => root.format = id
        }
    }
}
