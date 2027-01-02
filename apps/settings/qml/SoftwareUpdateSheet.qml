pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Updates' two sheets (docs/specs/updates.md U6, U21): Grassfield's release notes (Release Notes…) and the other updates (Show
// All…). Both only show; the options and the channel are rows of the page.
Sheet {
    id: root

    // "notes" or "others".
    property string topic: "notes"
    required property var updates

    readonly property var view: root.updates.view
    readonly property var notes: SoftwareUpdateLogic.notesFor(root.view.grassfield, Qt.uiLanguage !== "" ? Qt.uiLanguage : Qt.locale().name)

    title: root.topic === "others" ? qsTr("Other Updates")
        : root.view.grassfield ? qsTr("Grassfield %1").arg(SoftwareUpdateLogic.releaseName(root.view.grassfield.available, root.view.grassfield.installed)) : qsTr("Release Notes")
    message: root.topic === "others" ? qsTr("Update Now installs these packages too.")
        : root.notes.length === 0 ? qsTr("Release notes are not available.") : ""
    confirmText: qsTr("Done")
    showCancel: false

    // A release's day as the session's language writes it ("8 janvier 2027"), from the notes' YYYY-MM-DD; the text itself when it
    // is no date.
    function dayText(date: string): string {
        const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(date);
        if (m === null)
            return date;
        const l = Qt.locale();
        return l.toString(new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3])), l.dateFormat(Locale.LongFormat).replace(/dddd?,?\s*/, ""));
    }

    function openFor(topic: string): void {
        root.topic = topic;
        root.open();
    }

    // Built the first time the sheet opens, and kept (Sheet.bodyComponent).
    bodyComponent: Component {
        Column {
            spacing: Tokens.spacingMd

            // The notes of every release newer than the installed one, newest first (U6): plain text.
            Rectangle {
                visible: root.topic === "notes" && root.notes.length > 0
                width: parent.width
                height: Tokens.settingsPickerListHeight
                // A group of Settings (radius.group, step 13's role; ADR-0039 step 26).
                radius: Tokens.radiusGroup
                color: Appearance.colors.groupFill
                clip: true

                Flickable {  // focus-ok: what is new, a text without control
                    id: notesView
                    anchors.fill: parent
                    anchors.margins: Tokens.settingsRowInset
                    contentWidth: width
                    contentHeight: notesColumn.height
                    boundsBehavior: Flickable.StopAtBounds
                    Accessible.role: Accessible.Document
                    Accessible.name: root.title

                    Column {
                        id: notesColumn
                        width: notesView.width
                        spacing: Tokens.spacingMd

                        Repeater {
                            model: root.notes

                            Column {
                                id: release
                                required property var modelData
                                width: notesColumn.width
                                spacing: Tokens.spacingXs

                                Text {
                                    textFormat: Text.PlainText
                                    width: parent.width
                                    text: qsTr("Grassfield %1 (%2)").arg(SoftwareUpdateLogic.displayVersion(release.modelData.version)).arg(root.dayText(release.modelData.date))
                                    Accessible.role: Accessible.Heading
                                    Accessible.name: text
                                    color: Appearance.colors.text
                                    font.family: Appearance.fontFamily
                                    font.pixelSize: Tokens.typographyBodySize
                                    font.weight: Tokens.typographyTitleWeight
                                    wrapMode: Text.Wrap
                                    lineHeightMode: Text.FixedHeight
                                    lineHeight: Tokens.typographyBodyLineHeight
                                }
                                // Selectable, as the details of a failure are, and read whole by a screen reader.
                                TextEdit {
                                    objectName: "releaseText"
                                    textFormat: TextEdit.PlainText
                                    width: parent.width
                                    text: release.modelData.text
                                    readOnly: true
                                    selectByMouse: true
                                    activeFocusOnTab: true
                                    color: Appearance.colors.text
                                    selectionColor: Appearance.highlight
                                    selectedTextColor: Appearance.highlightText
                                    font.family: Appearance.fontFamily
                                    font.pixelSize: Tokens.typographyBodySize
                                    wrapMode: TextEdit.Wrap
                                    Accessible.role: Accessible.StaticText
                                    Accessible.name: text
                                }
                            }
                        }
                    }

                    ScrollBar.vertical: ScrollBar {}
                }
            }

            // The other updates, by name: installed -> available.
            Rectangle {
                visible: root.topic === "others"
                width: parent.width
                height: Tokens.settingsPickerListHeight
                // A group of Settings (radius.group, step 13's role; ADR-0039 step 26).
                radius: Tokens.radiusGroup
                color: Appearance.colors.groupFill
                clip: true

                ListView {
                    anchors.fill: parent
                    anchors.margins: Tokens.spacingXs
                    model: root.topic === "others" ? root.view.otherPackages : []
                    boundsBehavior: Flickable.StopAtBounds
                    Accessible.role: Accessible.List
                    Accessible.name: qsTr("Other updates")

                    delegate: SettingsRow {
                        required property var modelData
                        width: ListView.view.width
                        title: String(modelData.name)
                        valueText: qsTr("%1 → %2").arg(String(modelData.installed)).arg(String(modelData.available))
                    }

                    ScrollBar.vertical: ScrollBar {}
                }
            }

            Text {
                textFormat: Text.PlainText
                visible: root.topic === "others" && root.view.otherPackagesTruncated
                width: parent.width
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyCaptionLineHeight
                text: qsTr("The list was too long to show in full.")
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
            }
        }
    }
}
