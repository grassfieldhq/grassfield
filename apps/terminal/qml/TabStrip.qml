pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "TabsLogic.js" as TabsLogic

// The tabs of a window (docs/specs/terminal.md TM2), in the form of Files' strip (apps/files/qml/TabBar.qml): a capsule track with one tab
// of equal width each, the current one a lighter pill, a close button on the tab under the pointer and a round + after the track.
// A tab drags to another place, to another window's strip, and out of every window to become one. What is the Terminal's own: the
// progress of a command as the horizon line at the tab's foot with its number beside the title (Q-44, Q-53, R-8.4), and the count
// of the bells a hidden tab has rung.
Item {
    id: root

    // TerminalWindow.qml.
    required property var win
    readonly property int count: root.win.tabs.length
    // The tab of this strip being dragged (its index), -1 for none; the slot a dragged tab is over here, -1 for none.
    property int dragFrom: -1
    property int hoverSlot: -1
    // One more slot while a tab of another window is over the strip, one less while one of ours is out of it.
    readonly property int slots: root.count + (root.hoverSlot >= 0 && root.dragFrom < 0 ? 1 : 0) - (root.dragFrom >= 0 && root.hoverSlot < 0 ? 1 : 0)
    readonly property real tabWidth: TabsLogic.tabWidth(track.width, root.slots)

    property real pixelRatio: PixelGrid.ratio(Window.window, Screen.devicePixelRatio)
    readonly property color pillColor: Appearance.withAlpha(Appearance.colors.chipFill, Appearance.dark ? Tokens.materialFillOpacity : Tokens.terminalTabPillOpacityLight)

    implicitHeight: Tokens.terminalTabBarHeight
    Accessible.role: Accessible.PageTabList
    Accessible.name: qsTr("Tabs")

    function updateHover(x: real): void {
        const slots = root.count + (root.dragFrom < 0 ? 1 : 0);
        root.hoverSlot = TabsLogic.slotAt(x - track.x, TabsLogic.tabWidth(track.width, slots), slots);
    }

    // The dragged tab: the platform's drag, so that it can leave the window, carrying "<process id>:<tab id>".
    Item {
        id: dragProxy

        width: 1
        height: 1
        Drag.dragType: Drag.Automatic
        // The grab is made at the tab's size; a size request on a grabbed image is refused (with a warning).
        Drag.imageSourceSize: Qt.size(-1, -1)
        Drag.supportedActions: Qt.MoveAction
        Drag.proposedAction: Qt.MoveAction
        // A drop on a window was only noted (Main.qml, draggedTab): the manager moves the tab now that the drag is over.
        Drag.onDragFinished: dropAction => {
            const outside = root.win.manager.tabDragAreas <= 0;
            dragProxy.Drag.active = false;
            root.dragFrom = -1;
            root.hoverSlot = -1;
            root.win.manager.tabDragFinished(dropAction === Qt.IgnoreAction && outside);
        }
    }

    Rectangle {
        id: track
        x: Tokens.terminalTabBarInset
        width: Math.max(0, root.width - track.x - Tokens.terminalTabPlusGap - plus.width - Tokens.terminalTabBarInset)
        height: Tokens.terminalTabHeight
        radius: height / 2
        color: Appearance.withAlpha(Appearance.colors.fill, Appearance.dark ? Tokens.materialFillOpacity : Tokens.terminalTabTrackOpacityLight)

        Repeater {
            model: root.win.tabs

            delegate: Item {
                id: tabItem

                required property var modelData
                required property int index
                readonly property var tab: tabItem.modelData
                readonly property bool current: tabItem.index === root.win.currentIndex
                readonly property string title: DisplayName.text(tabItem.tab.title)
                readonly property string shownTitle: tabItem.tab.progressText === "" ? tabItem.title : qsTr("%1 · %2").arg(tabItem.title).arg(tabItem.tab.progressText)
                property url dragImage

                objectName: "tab"
                x: TabsLogic.visualSlot(tabItem.index, root.dragFrom, root.hoverSlot) * root.tabWidth
                width: root.tabWidth
                height: track.height
                // The dragged tab is the drag's image while it moves.
                opacity: tabItem.index === root.dragFrom ? 0 : 1
                Accessible.role: Accessible.PageTab
                Accessible.name: tabItem.tab.bells > 0 ? qsTr("%1, bell").arg(tabItem.shownTitle) : tabItem.shownTitle
                Accessible.selected: tabItem.current
                Accessible.onPressAction: root.win.selectTab(tabItem.index)

                // Tabs make room for a dragged one on the move curve; under Reduce Motion they take their place at once.
                Behavior on x {
                    enabled: (root.dragFrom >= 0 || root.hoverSlot >= 0) && !Appearance.reduceMotion
                    NumberAnimation {
                        duration: Appearance.duration(Tokens.motionFast)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.curve
                    }
                }

                // The current tab's pill; a tab under the pointer shows it faintly.
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: Tokens.terminalTabPillInset
                    radius: height / 2
                    visible: tabItem.current
                    color: root.pillColor
                }

                HoverInk {
                    anchors.margins: Tokens.terminalTabPillInset
                    radius: height / 2
                    hovered: tabHover.hovered && !tabItem.current
                }

                ElidedText {
                    textFormat: Text.PlainText
                    anchors.centerIn: parent
                    width: Math.max(0, parent.width - 2 * (Tokens.terminalTabCloseSize + Tokens.spacingSm))
                    horizontalAlignment: Text.AlignHCenter
                    text: tabItem.shownTitle
                    elide: Text.ElideMiddle
                    // The track is a fill: the window's softer grey (windowSecondary) is under 4.5:1 on it.
                    color: tabItem.current || Appearance.increaseContrast ? Appearance.colors.text : Appearance.colors.textSecondary
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyCaptionSize
                    font.weight: Tokens.typographyMenuWeight
                    font.features: ({"tnum": 1})
                }

                // What a pane of this tab rang while nobody looked at it (TM21): a bell and how many times.
                Row {
                    objectName: "bells"
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.spacingSm
                    anchors.verticalCenter: parent.verticalCenter
                    visible: tabItem.tab.bells > 0
                    spacing: 0

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "bell"
                        size: Tokens.menuIconSize
                        color: Appearance.colors.text
                    }
                    Text {
                        textFormat: Text.PlainText
                        anchors.verticalCenter: parent.verticalCenter
                        visible: tabItem.tab.bells > 1
                        text: tabItem.tab.bells > 9 ? qsTr("9+") : tabItem.tab.bells
                        color: Appearance.colors.text
                        font.family: Appearance.fontFamily
                        font.pixelSize: Tokens.typographyCaptionSize
                    }
                }

                HoverHandler {
                    id: tabHover
                }

                MouseArea {
                    id: tabMouse
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    drag.target: dragProxy
                    drag.threshold: Tokens.terminalTabDragThreshold
                    // The drag's image is taken at the press (it comes later); a drag that starts before it is there goes without one.
                    onPressed: mouse => {
                        if (mouse.button !== Qt.LeftButton)
                            return;
                        tabItem.dragImage = "";
                        tabItem.grabToImage(result => tabItem.dragImage = result.url);
                    }
                    onClicked: mouse => {
                        if (mouse.button === Qt.MiddleButton) {
                            root.win.askToCloseTab(tabItem.tab);
                        } else if (mouse.button === Qt.RightButton) {
                            const p = tabMouse.mapToItem(null, mouse.x, mouse.y);
                            root.win.tabMenu(tabItem.tab, p.x, p.y);
                        } else {
                            root.win.selectTab(tabItem.index);
                        }
                    }
                    drag.onActiveChanged: {
                        if (!drag.active)
                            return;
                        dragProxy.Drag.mimeData = ({[TabsLogic.tabMimeType]: root.win.manager.backend.processId + ":" + tabItem.tab.tabId});
                        dragProxy.Drag.imageSource = tabItem.dragImage;
                        root.dragFrom = tabItem.index;
                        root.hoverSlot = tabItem.index;
                        root.win.manager.tabDragStarted(tabItem.tab);
                        // The platform's drag runs an event loop of its own until it ends: nothing may destroy this strip or its tabs
                        // meanwhile (Main.qml, draggedTab).
                        dragProxy.Drag.active = true;
                    }
                }

                TabProgress {
                    x: Tokens.terminalTabPillInset + Tokens.spacingMd
                    y: parent.height - height - Tokens.horizonThickness
                    width: parent.width - 2 * x
                    tab: tabItem.tab
                    accessibleName: tabItem.shownTitle
                }

                ToolButton {
                    // It comes with the pointer and fades with the tab's own ink.
                    visible: opacity > 0
                    opacity: tabHover.hovered && root.dragFrom < 0 && root.tabWidth >= Tokens.terminalTabMinWidth ? 1 : 0
                    HoverFade on opacity {}
                    anchors.left: parent.left
                    anchors.leftMargin: Tokens.terminalTabPillInset + Tokens.spacingXs
                    anchors.verticalCenter: parent.verticalCenter
                    compact: true
                    capsule: true
                    iconName: "close-glyph"
                    tint: Appearance.windowSecondary
                    accessibleName: qsTr("Close Tab")
                    onClicked: root.win.askToCloseTab(tabItem.tab)
                }
            }
        }
    }

    // The round + after the track.
    Rectangle {
        id: plus
        anchors.right: parent.right
        anchors.rightMargin: Tokens.terminalTabBarInset
        y: track.y
        width: Tokens.terminalTabHeight
        height: width
        radius: width / 2
        color: Appearance.dark ? root.pillColor : Appearance.colors.chipFill
        border.width: PixelGrid.stroke(Tokens.appsBorderWidth, root.pixelRatio)
        border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)

        ToolButton {
            anchors.centerIn: parent
            buttonSize: plus.width
            capsule: true
            iconName: "plus"
            glyphSize: Tokens.terminalTabPlusGlyph
            accessibleName: qsTr("New Tab")
            onClicked: root.win.run("new-tab")
        }
    }

    // A dragged tab over the strip: the slot it would take opens; dropped, it comes here.
    // drop-ring-exempt: an insertion, not a target: the slot that opens between the tabs is the sign
    DropArea {
        anchors.fill: parent
        keys: [TabsLogic.tabMimeType]
        onEntered: drag => {
            root.win.manager.tabDragAreas++;
            root.updateHover(drag.x);
        }
        onPositionChanged: drag => root.updateHover(drag.x)
        onExited: {
            root.win.manager.tabDragAreas = Math.max(0, root.win.manager.tabDragAreas - 1);
            root.hoverSlot = -1;
        }
        onDropped: drop => {
            const slot = root.hoverSlot;
            root.hoverSlot = -1;
            root.win.takeDroppedTab(drop, slot);
        }
    }
}
