pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Grassfield.Ui

// "Edit Widgets" gallery: every available widget, two to a row, with a live preview, a size picker and Add to Desktop / Add to
// Feed, the place the gallery was opened from first and as the main button. Esc or Done closes it. Keyboard: Tab walks the
// size segments and buttons and brings them into view, Space or Return activates. The Weather widget asks for its place once, when it is
// added with none saved: the one found from the IP address is a guess (a VPN moves it).
FocusScope {
    id: root

    // Output the "Add to Desktop" button places the widget on.
    property string screenName: ""
    // Opened from the desktop's own menu, not from the Feed.
    property bool fromDesktop: false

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
        WeatherSampler.prepare();
    }

    function addToDesktop(id: string, size: string): void {
        const ok = Widgets.addDesktop(id, size, root.screenName);
        root.note = ok ? qsTr("Added to the desktop: %1").arg(Registry.title(id)) : qsTr("There is no room left on the desktop.");
        if (ok)
            root.askPlace(id);
    }

    function addToFeed(id: string, size: string): void {
        Widgets.addCenter(id, size);
        root.note = qsTr("Added to the Feed: %1").arg(Registry.title(id));
        root.askPlace(id);
    }

    function askPlace(id: string): void {
        if (id === "weather" && WeatherSampler.byIp && WeatherSampler.canEditLocation)
            placeLoader.active = true;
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
            font.weight: Tokens.typographyTitleWeight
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

    Flickable {  // focus-ok: goes to the whole row of widgets (onFocusedChanged below)
        id: list
        objectName: "galleryList"
        x: Tokens.spacingLg
        y: galleryHeader.y + galleryHeader.height + Tokens.spacingMd
        width: parent.width - 2 * Tokens.spacingLg
        // To the panel's edge, or to the note when there is one: cut above the edge, the row that goes on looked broken (VQ-071).
        height: Math.max(0, (root.note === "" ? parent.height : noteLabel.y - Tokens.spacingSm) - y)
        contentWidth: width
        contentHeight: grid.height + Tokens.spacingLg
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        // The control the keyboard reached, whole in view with its row.
        readonly property Item focused: root.Window.window ? root.Window.window.activeFocusItem : null
        onFocusedChanged: {
            let row = focused;
            while (row && row.parent !== grid)
                row = row.parent;
            if (row)
                contentY = Math.max(0, Math.min(contentHeight - height, Math.max(row.y + row.height - height, Math.min(contentY, row.y))));
        }

        Grid {
            id: grid
            columns: 2
            columnSpacing: Tokens.spacingXl
            rowSpacing: Tokens.spacingXl

            Repeater {
                model: Registry.manifests.filter(m => Widgets.available(m.id))

                delegate: Column {
                    id: row

                    required property var modelData
                    property string pickedSize: modelData.sizes[0]
                    readonly property real previewScale: Math.min(1, Tokens.widgetGalleryRowHeight / preview.height, row.width / preview.width)

                    width: Math.floor((list.width - grid.columnSpacing) / 2)
                    spacing: Tokens.spacingSm

                    Item {
                        width: parent.width
                        height: Tokens.widgetGalleryRowHeight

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
                        font.weight: Tokens.typographyTitleWeight
                    }

                    // Where a widget's data comes from when it is not this computer (Weather: wttr.in).
                    WidgetLabel {
                        width: parent.width
                        visible: text !== ""
                        text: Registry.description(row.modelData.id)
                        color: Appearance.colors.textSecondary
                        size: Tokens.typographyCaptionSize
                        wrapMode: Text.WordWrap
                        lineHeightMode: Text.FixedHeight
                        lineHeight: Tokens.typographyCaptionLineHeight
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

                    // Each button says where the widget goes; the place the gallery was opened from comes first.
                    Row {
                        spacing: Tokens.spacingSm

                        Button {
                            objectName: "galleryAddHere"
                            text: root.fromDesktop ? qsTr("Add to Desktop") : qsTr("Add to Feed")
                            Accessible.name: (root.fromDesktop ? qsTr("Add %1 to the desktop") : qsTr("Add %1 to the Feed")).arg(Registry.title(row.modelData.id))
                            onClicked: root.fromDesktop ? root.addToDesktop(row.modelData.id, row.pickedSize) : root.addToFeed(row.modelData.id, row.pickedSize)
                        }

                        Button {
                            objectName: "galleryAddThere"
                            text: root.fromDesktop ? qsTr("Add to Feed") : qsTr("Add to Desktop")
                            Accessible.name: (root.fromDesktop ? qsTr("Add %1 to the Feed") : qsTr("Add %1 to the desktop")).arg(Registry.title(row.modelData.id))
                            onClicked: root.fromDesktop ? root.addToFeed(row.modelData.id, row.pickedSize) : root.addToDesktop(row.modelData.id, row.pickedSize)
                        }
                    }
                }
            }
        }
    }

    // The place of the Weather widget that was just added: the popover of its own Edit Location…, over the gallery.
    Loader {
        id: placeLoader
        active: false
        anchors.centerIn: parent
        sourceComponent: LocationEditor {
            onClosed: {
                placeLoader.active = false;
                done.forceActiveFocus();
            }
            Component.onCompleted: forceActiveFocus()
        }
    }
}
