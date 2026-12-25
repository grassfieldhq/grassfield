pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// About > Licences… (audit 2, A2a-36): in a few words what Grassfield and what it ships are under, then the files the package installs,
// whole and as they are (in English): Grassfield's licence, the other people's work it holds, its pictures, icons and sounds. The text
// can be selected and copied.
Sheet {
    id: root

    required property var backend

    readonly property string folder: "/usr/share/licenses/grassfield-desktop/"
    property string file: "LICENSE"
    readonly property string text: root.shown ? root.backend.readText(root.folder + root.file).text : ""

    title: qsTr("Licences")
    message: qsTr("Grassfield’s code is free: anyone may use it, study it, change it and share it (MIT licence). Grassfield also uses the work of others: the Inter and Fraunces typefaces (Open Font License), app icons by Vince Liuice and others (GPL 3), photographs whose authors are named in Wallpaper, and parts of Omarchy (MIT).")
    confirmText: qsTr("Done")
    showCancel: false

    onShownChanged: if (root.shown)
        root.file = "LICENSE"

    bodyComponent: Component {
        Column {
            spacing: Tokens.spacingMd

            SegmentedControl {
                width: parent.width
                fill: true
                accessibleName: qsTr("Licence")
                model: [{id: "LICENSE", text: qsTr("Grassfield")}, {id: "THIRD_PARTY.md", text: qsTr("Other software")}, {id: "BRANDING.md", text: qsTr("Pictures")}]
                value: root.file
                onPicked: id => root.file = id
            }

            Rectangle {
                width: parent.width
                height: Tokens.settingsPickerListHeight
                radius: Tokens.radiusGroup
                color: Appearance.colors.groupFill

                Flickable {
                    id: scroller
                    anchors.fill: parent
                    anchors.margins: Tokens.spacingSm
                    contentWidth: width
                    contentHeight: words.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {}

                    Connections {
                        target: root
                        function onFileChanged(): void {
                            scroller.contentY = 0;
                        }
                    }

                    TextEdit {
                        id: words
                        objectName: "licenceText"
                        width: scroller.width
                        readOnly: true
                        selectByMouse: true
                        textFormat: TextEdit.PlainText
                        wrapMode: TextEdit.Wrap
                        text: root.text !== "" ? root.text : qsTr("This file is not installed on this computer.")
                        color: Appearance.colors.text
                        selectionColor: Appearance.highlight
                        selectedTextColor: Appearance.highlightText
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCaptionSize
                        activeFocusOnTab: true
                        Accessible.role: Accessible.EditableText
                        Accessible.readOnly: true
                        Accessible.name: qsTr("Licence")
                        // The arrows and the page keys scroll the text.
                        Keys.onPressed: event => {
                            const step = event.key === Qt.Key_PageDown ? scroller.height : event.key === Qt.Key_PageUp ? -scroller.height
                                : event.key === Qt.Key_Down ? Tokens.typographyBodyLineHeight : event.key === Qt.Key_Up ? -Tokens.typographyBodyLineHeight : 0;
                            if (step === 0)
                                return;
                            scroller.contentY = Math.max(0, Math.min(scroller.contentHeight - scroller.height, scroller.contentY + step));
                            event.accepted = true;
                        }
                    }
                }
            }
        }
    }
}
