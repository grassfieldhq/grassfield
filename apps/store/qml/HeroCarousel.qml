pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The hero block (spec SR4): one card per page in the content's width, its pages as lines under it (CarouselPager: a click
// shows a page), the Left and Right keys, never an automatic turn (Reduce Motion or not); Return opens the shown card's app.
FocusScope {
    id: root

    property var items: []
    // The page's content width: one card's width.
    property real cardWidth: width

    signal opened(string id)

    implicitHeight: Tokens.storeHeroHeight + (pager.visible ? pager.height : 0)
    activeFocusOnTab: true
    Accessible.role: Accessible.List
    Accessible.name: qsTr("Featured")

    function step(delta: int): void {
        view.currentIndex = Math.max(0, Math.min(view.count - 1, view.currentIndex + delta));
    }

    Keys.onLeftPressed: root.step(-1)
    Keys.onRightPressed: root.step(1)
    Keys.onPressed: event => {
        if (ActivationKeys.activation(event.key) && view.currentItem) {
            root.opened(root.items[view.currentIndex].app.id);
            event.accepted = true;
        }
    }

    ListView {
        id: view
        // One card in the content's width; nothing peeks into the margin.
        width: root.width
        height: Tokens.storeHeroHeight
        clip: true
        orientation: ListView.Horizontal
        spacing: Tokens.storeHeroGap
        model: root.items
        snapMode: ListView.SnapOneItem
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: 0
        preferredHighlightEnd: root.cardWidth
        highlightMoveDuration: Appearance.reduceMotion ? 0 : Tokens.storeCarouselMoveMs
        boundsBehavior: Flickable.StopAtBounds
        interactive: count > 1
        keyNavigationEnabled: false

        delegate: HeroCard {
            required property var modelData
            width: root.cardWidth
            height: view.height
            item: modelData
            onOpened: id => root.opened(id)
        }
    }

    // The keyboard's ring around the shown card.
    Item {
        width: root.cardWidth
        height: Tokens.storeHeroHeight

        FocusRing {
            shapeRadius: Tokens.storeHeroRadius
            visible: heroFocus.active
        }
    }

    // The keyboard's ring only, never after a click (ADR-0039 step 24, G7).
    KeyFocus {
        id: heroFocus
    }

    CarouselPager {
        id: pager
        anchors.horizontalCenter: parent.horizontalCenter
        y: Tokens.storeHeroHeight
        count: view.count
        current: view.currentIndex
        label: qsTr("Featured")
        onPicked: index => view.currentIndex = index
    }
}
