pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "MouseTrackpad.js" as MT

// Mouse and Trackpad > Clicks (audit 2, A8-14), for a slow, shaking or left hand: the main button (Mouse only), the time between the two
// clicks of a double click with a folder to try it on, and Open with one click. The main button goes to mouse-trackpad.lua with the
// page's other choices (`leftHandedPicked`); the two others are settings of their own (pointer.doubleClickMs, pointer.openWithOneClick),
// which the portal hands to the apps, and Files and the desktop read.
SettingsGroup {
    id: root

    required property var store
    // Mouse: the main button is asked for here.
    property bool withMainButton: false
    property bool leftHanded: false

    signal leftHandedPicked(bool on)

    readonly property int limit: root.store.value("pointer.doubleClickMs")
    // The trial: when the last click came, whether the folder is open, and what to say.
    property real lastClick: 0
    property bool opened: false
    property string answer: ""

    function tryClick(at: real): void {
        const pair = MT.clickPair(root.lastClick, at, root.limit);
        root.lastClick = pair === "double" ? 0 : at;
        if (pair === "double")
            root.opened = !root.opened;
        root.answer = pair === "double" ? (root.opened ? qsTr("Open: that was a double click.") : qsTr("Closed: that was a double click."))
            : pair === "slow" ? qsTr("Two clicks, too far apart for this speed. Choose a slower one.") : qsTr("One click. Click again.");
    }

    caption: qsTr("Clicks")

    SettingsRow {
        visible: root.withMainButton
        title: qsTr("Main button")
        subtitle: root.leftHanded ? qsTr("The right button chooses and opens; the left one shows the menu.") : ""

        SegmentedControl {
            objectName: "mainButton"
            accessibleName: qsTr("Main button")
            model: [{id: "left", text: qsTr("Left")}, {id: "right", text: qsTr("Right")}]
            value: root.leftHanded ? "right" : "left"
            onPicked: id => root.leftHandedPicked(id === "right")
        }
    }

    SettingsRow {
        title: qsTr("Double-click speed")
        wide: true

        LabelledSlider {
            objectName: "doubleClickSpeed"
            width: parent.width
            title: qsTr("Double-click speed")
            labels: [{text: qsTr("Slow"), at: 0}, {text: qsTr("Fast"), at: 1}]
            slider.from: 0
            slider.to: MT.DOUBLE_CLICK.length - 1
            slider.stops: MT.DOUBLE_CLICK.length
            slider.value: MT.doubleClickIndex(root.limit)
            onMoved: v => {
                root.store.set("pointer.doubleClickMs", MT.DOUBLE_CLICK[Math.round(v)]);
                root.answer = "";
                root.lastClick = 0;
            }
        }
    }

    SettingsRow {
        title: qsTr("Try it on this folder")
        subtitle: root.answer !== "" ? root.answer : qsTr("Double-click it: it opens when the speed suits you.")

        Item {
            objectName: "tryFolder"
            implicitWidth: Tokens.settingsRowPictureSize * 2
            implicitHeight: Tokens.settingsRowPictureSize
            Accessible.role: Accessible.Button  // button-ok: a place to click, nothing happens elsewhere
            Accessible.name: root.opened ? qsTr("Folder to try, open") : qsTr("Folder to try, closed")

            Rectangle {
                anchors.fill: parent
                radius: Tokens.radiusControl
                color: Appearance.withAlpha(Appearance.colors.accent, root.opened ? Tokens.materialFillOpacity : 0)
                border.width: PixelGrid.stroke(Tokens.appsBorderWidth, PixelGrid.ratio(Window.window, Screen.devicePixelRatio))
                border.color: root.opened ? Appearance.colors.accent : Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
            }

            Icon {
                anchors.centerIn: parent
                name: "folder"
                size: Tokens.settingsRowSymbolSize
                color: root.opened ? Appearance.colors.accentInk : Appearance.colors.text
            }

            MouseArea {
                anchors.fill: parent
                onPressed: root.tryClick(Date.now())
            }
        }
    }

    SettingsRow {
        title: qsTr("Open with one click")
        subtitle: qsTr("In Files and on the desktop. To choose an item without opening it, hold Ctrl.")

        Toggle {
            objectName: "oneClick"
            accessibleName: qsTr("Open with one click")
            checked: root.store.value("pointer.openWithOneClick")
            onToggled: c => root.store.set("pointer.openWithOneClick", c)
        }
    }
}
