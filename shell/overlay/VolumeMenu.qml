pragma ComponentBehavior: Bound
import qs.overlay.controlcenter
import qs.services
import QtQuick
import Grassfield.Ui

// Sound menu: output volume slider with mute, the volume of each app that plays, and the list of output devices (PipeWire). On PopupMenu's metrics (ADR-0039
// step 8, G17): rows a row tall with no gap between them, the Output section titled by the menus' MenuHeader after the check
// column, and one highlight, the pointer's and the keyboard's.
FocusScope {
    id: root

    readonly property var devices: Audio.sinks
    // One left edge for the menu's words: after the check column when there are devices to choose from (MenuHeader's two insets).
    readonly property bool checkColumn: root.devices.length > 0

    width: Tokens.panelStatusPopupWidth
    height: column.implicitHeight + 2 * Tokens.menuPadding
    Accessible.role: Accessible.Window
    Accessible.name: qsTr("Sound")

    Keys.onEscapePressed: Popups.close()
    // Left/Right on the mute button or a device row: the previous or next status menu (the slider keeps them for the volume).
    Keys.onLeftPressed: Popups.stepMenu(-1)
    Keys.onRightPressed: Popups.stepMenu(1)
    // The keyboard starts on the mute button so that Left/Right walk the status menus; Up/Down change the volume from anywhere
    // (the slider itself answers to all four arrows once it has the focus, Tab).
    Keys.onUpPressed: if (Audio.ready)
        slider.nudge(1)
    Keys.onDownPressed: if (Audio.ready)
        slider.nudge(-1)

    // A status menu of the menu bar: the menu class (docs/design-system.md sections 4.3 and 12.6).
    Material {
        mistClass: "menu"
        anchors.fill: parent
        radius: Tokens.radiusMenu
    }

    Column {
        id: column
        x: Tokens.menuPadding
        y: Tokens.menuPadding
        width: root.width - 2 * Tokens.menuPadding

        // The menu's own title (the status menu's name, bold, in the label colour), a row tall.
        Text {
            objectName: "soundTitle"
            textFormat: Text.PlainText
            x: root.checkColumn ? Tokens.menuCheckInset : Tokens.menuItemPadding
            height: Tokens.menuItemHeight
            verticalAlignment: Text.AlignVCenter
            text: qsTr("Sound")
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyMenuSize
            font.variableAxes: Appearance.axes(Tokens.typographyMenuSize)
            font.weight: Tokens.typographyTitleWeight
        }

        // Without an output (the sound service does not answer, or there is no device) the mute button and the slider are
        // hidden, never left dead: the menu says so in the shared state form, and Sound Settings explains (docs/specs/ui.md,
        // States: the shell hides the control, Settings explains).
        StateMessage {
            objectName: "soundUnavailable"
            visible: !Audio.ready
            x: Tokens.menuItemPadding
            width: parent.width - 2 * Tokens.menuItemPadding
            leading: true
            text: qsTr("Sound is not available")
        }

        Row {
            visible: Audio.ready
            x: Tokens.menuItemPadding
            width: parent.width - 2 * Tokens.menuItemPadding
            spacing: Tokens.spacingSm
            height: Tokens.controlSliderHeight

            Item {
                id: muteButton
                width: Tokens.menuIconSize + Tokens.spacingSm
                height: parent.height
                activeFocusOnTab: true
                focus: Audio.ready
                Accessible.role: Accessible.Button  // button-ok: a menu's first control, its ring by how the menu opened
                Accessible.name: Audio.muted ? qsTr("Unmute") : qsTranslate("VolumeMenu", "Mute")
                Accessible.onPressAction: Audio.toggleMute()
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Space || event.key === Qt.Key_Return) {
                        Audio.toggleMute();
                        event.accepted = true;
                    }
                }

                // The shared ring outside the button, after a key only (ADR-0039 step 7); the focus it has on open is the
                // pointer's when a click opened the menu (step 8).
                KeyFocus {
                    id: muteFocus
                    pointer: Popups.openedByPointer
                }

                FocusRing {
                    visible: muteFocus.active
                }

                Icon {
                    anchors.centerIn: parent
                    size: Tokens.menuIconSize
                    name: Audio.iconName
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: Audio.toggleMute()
                }
            }

            Slider {
                id: slider
                knobless: true
                trackHeight: Tokens.controlSliderTrackCompact
                width: parent.width - muteButton.width - parent.spacing
                anchors.verticalCenter: parent.verticalCenter
                accessibleName: qsTr("Output volume")
                to: Audio.maxVolume
                value: Audio.volume
                onMoved: v => Audio.setVolume(v)
            }
        }

        // The apps that play or have just played, each with its own level (A11-41).
        MenuSeparator {
            width: parent.width
            visible: apps.visible
        }

        MenuHeader {
            width: parent.width
            visible: apps.visible
            text: qsTr("Apps")
            checkColumn: root.checkColumn
        }

        AppVolumeList {
            id: apps
            objectName: "appVolumes"
            visible: Audio.ready && apps.count > 0
            x: Tokens.menuItemPadding
            width: parent.width - 2 * Tokens.menuItemPadding
        }

        MenuSeparator {
            width: parent.width
            visible: root.devices.length > 0
        }

        // Every device row is checkable: the title starts after the check column, with their labels.
        MenuHeader {
            width: parent.width
            visible: root.devices.length > 0
            text: qsTr("Output")
            checkColumn: true
        }

        Repeater {
            model: root.devices

            delegate: FocusScope {
                id: deviceRow

                required property var modelData

                width: column.width
                height: Tokens.menuItemHeight
                activeFocusOnTab: true
                Accessible.role: Accessible.RadioButton
                Accessible.name: Audio.describe(deviceRow.modelData)
                Accessible.checked: Audio.sink === deviceRow.modelData
                Accessible.onPressAction: Audio.select(deviceRow.modelData)
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Space || event.key === Qt.Key_Return) {
                        Audio.select(deviceRow.modelData);
                        event.accepted = true;
                    }
                }

                // Whether the pointer gave the row its focus: such a row goes dark when the pointer leaves it, as a menu's row
                // does (the review of #88); a row the keyboard chose stays lit.
                property bool pointerFocus: false
                onActiveFocusChanged: if (!deviceRow.activeFocus)
                    deviceRow.pointerFocus = false

                HoverHandler {
                    id: rowHover
                }

                MenuItem {
                    anchors.fill: parent
                    text: Audio.describe(deviceRow.modelData)
                    checked: Audio.sink === deviceRow.modelData
                    // Every device row is checkable: all labels start after the check column, aligned.
                    checkColumn: true
                    // One highlight: the pointer moving onto a row gives it the focus (a menu's hover and keys share one
                    // current row), so a focused row and a hovered one are never both lit.
                    highlighted: deviceRow.activeFocus && (!deviceRow.pointerFocus || rowHover.hovered)
                    onClicked: Audio.select(deviceRow.modelData)
                    onHovered: if (!deviceRow.activeFocus) {
                        deviceRow.pointerFocus = true;
                        deviceRow.forceActiveFocus(Qt.MouseFocusReason);
                    }
                }
            }
        }

        MenuSeparator {
            width: parent.width
        }

        // The menu's last row: Sound Settings, where a missing output is explained and every device is set. The keyboard starts
        // here when the controls above are hidden.
        FocusScope {
            id: settingsRow
            objectName: "soundSettingsRow"

            property bool pointerFocus: false

            width: column.width
            height: Tokens.menuItemHeight
            activeFocusOnTab: true
            focus: !Audio.ready
            Accessible.role: Accessible.MenuItem
            Accessible.name: settingsItem.text
            Accessible.onPressAction: settingsRow.open()
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return) {
                    settingsRow.open();
                    event.accepted = true;
                }
            }
            onActiveFocusChanged: if (!settingsRow.activeFocus)
                settingsRow.pointerFocus = false

            function open(): void {
                Popups.close();
                SettingsApp.openSection("sound");
            }

            HoverHandler {
                id: settingsHover
            }

            MenuItem {
                id: settingsItem
                anchors.fill: parent
                text: qsTr("Sound Settings…")
                checkColumn: root.checkColumn
                highlighted: settingsRow.activeFocus && (!settingsRow.pointerFocus || settingsHover.hovered)
                onClicked: settingsRow.open()
                onHovered: if (!settingsRow.activeFocus) {
                    settingsRow.pointerFocus = true;
                    settingsRow.forceActiveFocus(Qt.MouseFocusReason);
                }
            }
        }
    }
}
