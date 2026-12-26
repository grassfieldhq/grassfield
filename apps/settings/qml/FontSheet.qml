pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Fonts.js" as Fonts

// A font file, shown in its own letters, and the question whether to install it for this account (FontsPage's Choose a File…, a font
// opened from Files). One that is there already is said, with nothing to do.
Sheet {
    id: root

    required property var backend
    property string path: ""
    property string family: ""
    property bool readable: true

    signal installed

    title: !root.readable ? qsTr("Not a Font") : root.family !== "" ? qsTr("Install “%1”?").arg(root.family) : qsTr("Install this font?")
    message: root.readable ? qsTr("It is added for your account only. Apps that are open can use it once you open them again.")
        : qsTr("“%1” is not a font that can be installed. Fonts are .ttf and .otf files.").arg(root.path.split("/").pop())
    confirmText: qsTr("Install")
    confirmEnabled: root.readable && root.family !== ""
    confirmHandler: () => {
        const problem = root.backend.installFont(root.path);
        if (problem !== "")
            return qsTr("The font was not installed: %1.").arg(problem);
        root.installed();
        return "";
    }

    function openFor(path: string): void {
        root.path = path;
        root.family = "";
        root.readable = true;
        root.errorText = "";
        root.backend.readFonts(path, "fonts.one");
        root.open();
    }

    Connections {
        target: root.backend
        enabled: root.shown

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag !== "fonts.one")
                return;
            const faces = ok ? Fonts.parseFiles(output) : [];
            root.readable = faces.length > 0;
            root.family = faces.length > 0 ? faces[0].name : "";
        }
    }

    bodyComponent: Component {
        Rectangle {
            height: root.readable ? sample.implicitHeight + 2 * Tokens.spacingLg : 0
            radius: Tokens.radiusGroup
            color: Appearance.colors.groupFill
            visible: root.readable

            FontLoader {
                id: face
                source: root.family !== "" ? "file://" + encodeURI(root.path).replace(/#/g, "%23").replace(/\?/g, "%3F") : ""
            }

            Text {
                id: sample
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: Tokens.spacingLg
                anchors.rightMargin: Tokens.spacingLg
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap // line-height-ok: a sample in a font nobody has measured: its own height, or its letters are cut
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("The quick brown fox jumps over the lazy dog.") + "\n0123456789 " // i18n-ignore: the figures
                font: face.status === FontLoader.Ready ? Qt.font({family: face.font.family, weight: face.font.weight, italic: face.font.italic, pixelSize: Tokens.typographyTitleSize})
                    : Qt.font({family: Appearance.fontFamilyFor(Tokens.typographyTitleSize), pixelSize: Tokens.typographyTitleSize})
                color: Appearance.colors.text
                Accessible.name: qsTr("A sentence written with this font")
            }
        }
    }
}
