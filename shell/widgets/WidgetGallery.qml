pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// "Edit Widgets" gallery: every available widget with a live preview, a size picker and
// Add (Notification Center) / Add to Desktop. Esc or Done closes it. Keyboard: Tab walks the
// size segments and buttons, Space or Return activates.
FocusScope {
    id: root

    // Output the "Add to Desktop" button places the widget on.
    property string screenName: ""

    signal closed

    property string note: ""
    // The Notification Center content that owns the blur regions (null: no glass registration, e.g. in a test).
    property var surfaceHost: null

    Accessible.role: Accessible.Dialog
    Accessible.name: qsTr("Widget gallery")
    Keys.onEscapePressed: root.closed()

    // The gallery that adds widgets is a panel over Le Fil: the panel class, as the widgets it shows (docs/design-system.md
    // sections 4.3 and 12.18).
    Material {
        id: glass
        mistClass: "panel"
        anchors.fill: parent
        radius: Tokens.radiusPanel
    }

    Component.onCompleted: {
        if (root.surfaceHost)
            root.surfaceHost.addSurface(glass, false, Tokens.radiusPanel, null);
    }

    // Swallows clicks on the gallery.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    Item {
        id: galleryHeader
        x: Tokens.spacingLg
        y: Tokens.spacingLg
        width: parent.width - 2 * Tokens.spacingLg
        height: done.implicitHeight

        WidgetLabel {
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("Widgets")
            font.pixelSize: Tokens.typographyTitleSize
            font.weight: Tokens.typographyMenuBoldWeight
        }

        Button {
            id: done
            anchors.right: parent.right
            primary: true
            focus: true
            text: qsTr("Done")
            onClicked: root.closed()
        }
    }

    WidgetLabel {
        id: noteLabel
        x: Tokens.spacingLg
        y: parent.height - height - Tokens.spacingMd
        width: parent.width - 2 * Tokens.spacingLg
        height: implicitHeight
        text: root.note
        color: Appearance.colors.textSecondary
        font.pixelSize: Tokens.typographyCaptionSize
        Accessible.role: Accessible.StaticText
        Accessible.name: root.note
    }

    ListView {
        id: list
        x: Tokens.spacingLg
        y: galleryHeader.y + galleryHeader.height + Tokens.spacingMd
        width: parent.width - 2 * Tokens.spacingLg
        height: Math.max(0, noteLabel.y - y - Tokens.spacingSm)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        spacing: Tokens.spacingLg
        cacheBuffer: Math.max(0, height)
        model: Registry.manifests.filter(m => Widgets.available(m.id))

        delegate: Column {
            id: row

            required property var modelData
            property string pickedSize: modelData.sizes[0]
            readonly property real previewScale: Math.min(1, Tokens.widgetGalleryRowHeight / preview.height, list.width / preview.width)

            width: list.width
            spacing: Tokens.spacingSm

            Item {
                width: parent.width
                height: Math.min(Tokens.widgetGalleryRowHeight, preview.height * row.previewScale)

                WidgetHost {
                    id: preview
                    entry: ({
                            uid: "preview",
                            id: row.modelData.id,
                            size: row.pickedSize
                        })
                    cell: Tokens.widgetCell
                    flat: true
                    interactive: false
                    scale: row.previewScale
                    transformOrigin: Item.Top
                    x: (parent.width - width) / 2
                }
            }

            WidgetLabel {
                width: parent.width
                text: Registry.title(row.modelData.id)
                font.weight: Tokens.typographyMenuBoldWeight
            }

            // Where a widget's data comes from when it is not this computer (Weather: wttr.in).
            WidgetLabel {
                width: parent.width
                visible: text !== ""
                text: Registry.description(row.modelData.id)
                color: Appearance.colors.textSecondary
                size: Tokens.typographyCaptionSize
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
            }

            // The size: Grassfield.Ui's segmented control, the one form of a choice of two to four (UI audit 2026-12-09, 5.3).
            SegmentedControl {
                objectName: "sizePicker"
                model: row.modelData.sizes.map(s => ({id: s, text: Registry.sizeLabel(s)}))
                value: row.pickedSize
                accessibleName: qsTr("Widget size")
                onPicked: id => row.pickedSize = id
            }

            Row {
                spacing: Tokens.spacingSm

                Button {
                    text: qsTr("Add")
                    Accessible.name: qsTr("Add %1 to the Feed").arg(Registry.title(row.modelData.id))
                    onClicked: {
                        Widgets.addCenter(row.modelData.id, row.pickedSize);
                        root.note = qsTr("%1 added to the Feed.").arg(Registry.title(row.modelData.id));
                    }
                }

                Button {
                    text: qsTr("Add to Desktop")
                    Accessible.name: qsTr("Add %1 to the desktop").arg(Registry.title(row.modelData.id))
                    onClicked: {
                        const ok = Widgets.addDesktop(row.modelData.id, row.pickedSize, root.screenName);
                        root.note = ok ? qsTr("%1 added to the desktop.").arg(Registry.title(row.modelData.id)) : qsTr("There is no room left on the desktop.");
                    }
                }
            }
        }
    }
}
