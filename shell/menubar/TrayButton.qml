pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Grassfield.Ui
import qs.services
import "../platform/MenuBridge.js" as Bridge
import "StatusLogic.js" as Logic

// A third-party status item (StatusNotifierItem) in the menu bar. The app's own icon at the bar's icon size, a dot
// while it needs attention, its title as the accessible name. Left press: the menu or Activate (StatusLogic.clickAction),
// right press: the menu, middle press: SecondaryActivate, wheel: Scroll. Menus open as popup kind "tray".
BarButton {
    id: root

    // The Quickshell SystemTrayItem; the delegate's identity is this object (service and path), never its id.
    required property var item
    // The bar window (MenuBar's PanelWindow): menu bookkeeping.
    required property var bar

    objectName: "menubar-tray"
    padding: Tokens.menubarStatusItemPadding
    accessibleName: Logic.accessibleName(root.item)
    opensMenu: Logic.opensMenu(root.item)
    active: root.bar.isOpen("tray") && Popups.data.item === root.item

    function perform(button: string): void {
        if (!root.item)
            return;
        switch (Logic.clickAction(root.item, button)) {
        case "menu":
            root.bar.openTray(root, root.item);
            break;
        case "activate":
            Popups.close();
            root.item.activate();
            break;
        case "secondary":
            Popups.close();
            root.item.secondaryActivate();
            break;
        }
    }

    onActivated: root.perform("left")
    onAuxPressed: button => root.perform(button)
    onEntered: root.bar.hoverSwitchTray(root, root.item)
    onScrolled: delta => {
        if (root.item)
            root.item.scroll(delta, false);
    }
    onScrolledHorizontally: delta => {
        if (root.item)
            root.item.scroll(delta, true);
    }

    Item {
        width: root.bar.glyphSize
        height: root.bar.glyphSize

        Image {
            id: trayIcon
            objectName: "menubar-tray-icon"
            anchors.fill: parent
            // A symbolic icon is drawn by the effect below in the bar's text colour, not as the app shipped it; the stand-in for an
            // icon that is not found keeps its colours (flattened, it would be a blank shape).
            readonly property var shown: TrayHost.iconOf(root.item)
            readonly property bool symbolic: trayIcon.shown.symbolic
            visible: !trayIcon.symbolic
            // The item can already be gone while its delegate is being removed. Never the item's icon URL as such: an app's
            // IconThemePath or a path-like IconName would have Quickshell read any file (review of 423766f); TrayHost.iconOf
            // gives a plain theme name (a copy the shell made when the file is the app's) or the bridge's picture of its pixels.
            source: trayIcon.shown.source !== "" || (trayIcon.shown.pending && !waited.passed) ? trayIcon.shown.source : ThemeIcons.source("application-x-executable")
            sourceSize: Qt.size(width * 2, height * 2)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            smooth: true
        }

        // An item whose picture is on its way keeps its place empty for a moment, not the stand-in icon.
        Timer {
            id: waited
            property bool passed: false
            interval: Bridge.limits.trayWaitMs
            running: trayIcon.shown.pending && !waited.passed
            onTriggered: waited.passed = true
        }

        // A symbolic icon in the bar's text colour (MenuBar's barText, dark or light with the bar), as the bar's own glyphs.
        MultiEffect {
            anchors.fill: parent
            visible: trayIcon.symbolic
            source: trayIcon
            autoPaddingEnabled: false
            brightness: 1.0
            colorization: 1.0
            colorizationColor: root.bar.barText
        }

        // Needs attention (SNI NeedsAttention): a dot at the corner.
        Rectangle {
            visible: Logic.needsAttention(root.item)
            width: parent.width / 3
            height: width
            radius: width / 2
            anchors {
                right: parent.right
                top: parent.top
            }
            color: Appearance.colors.accent
        }
    }
}
