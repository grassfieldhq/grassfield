pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// General > Fonts > All fonts on this computer: every family by name, each written in its own letters, with a field to find one. Look
// only: a font of the system goes with the app or the package that brought it.
Sheet {
    id: root

    property var families: []
    readonly property string filter: SearchIndex.fold(root.fieldText)
    readonly property var matches: root.filter === "" ? root.families : root.families.filter(f => SearchIndex.fold(f).indexOf(root.filter) >= 0)

    title: qsTr("All Fonts")
    message: root.families.length === 1 ? qsTr("1 font family is installed.") : qsTr("%n font families are installed.", "", root.families.length)
    confirmText: qsTr("Done")
    showCancel: false
    withField: true
    placeholder: qsTr("Search")

    function openSheet(): void {
        // Families whose name starts with a dot or an @ are the systems' own (hidden, or turned for vertical writing).
        root.families = Qt.fontFamilies().filter(f => !/^[.@]/.test(f)).sort((a, b) => a.localeCompare(b));
        root.setField("");
        root.open();
    }

    bodyComponent: Component {
        Rectangle {
            height: Tokens.settingsPickerListHeight
            radius: Tokens.radiusGroup
            color: Appearance.colors.groupFill
            clip: true

            ListView {
                id: list
                anchors.fill: parent
                anchors.margins: Tokens.spacingXs
                model: root.matches
                boundsBehavior: Flickable.StopAtBounds
                activeFocusOnTab: true
                keyNavigationEnabled: true
                Accessible.role: Accessible.List
                Accessible.name: qsTr("Font families")

                delegate: Item {
                    id: entry
                    required property string modelData
                    width: ListView.view.width
                    height: Tokens.settingsRowHeight
                    Accessible.role: Accessible.ListItem
                    Accessible.name: entry.modelData

                    ElidedText {
                        textFormat: Text.PlainText
                        x: Tokens.settingsRowInset
                        width: parent.width - 2 * Tokens.settingsRowInset
                        anchors.verticalCenter: parent.verticalCenter
                        text: entry.modelData
                        color: Appearance.colors.text
                        font.family: entry.modelData
                        font.pixelSize: Tokens.typographyBodySize
                    }
                }

                StateMessage {
                    anchors.fill: parent
                    visible: list.count === 0
                    text: qsTr("No font has this name")
                }
            }
        }
    }
}
