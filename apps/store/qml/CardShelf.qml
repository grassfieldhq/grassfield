pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// A cards block (spec SR4): two cards per row at the reference width, one when the content is narrower; the pages as lines
// under them (CarouselPager), Left and Right keys. Nothing peeks into the margin.
FocusScope {
    id: root

    property var items: []

    signal opened(string id)

    readonly property int perPage: root.width >= Tokens.storeContentReferenceWidth ? 2 : 1
    readonly property real cardWidth: (root.width - (root.perPage - 1) * Tokens.storeCardGap) / root.perPage

    implicitHeight: Tokens.storeCardHeight + (pager.visible ? pager.height : 0)
    readonly property int pages: Math.max(1, Math.ceil(view.count / root.perPage))
    readonly property real pageWidth: root.width + Tokens.storeCardGap
    readonly property int page: Math.round((view.contentX - view.originX) / root.pageWidth)

    function showPage(index: int): void {
        view.contentX = Math.max(view.originX, Math.min(view.contentWidth - view.width + view.originX, view.originX + index * root.pageWidth));
    }
    activeFocusOnTab: true
    Accessible.role: Accessible.List
    Accessible.name: qsTr("Stories")

    function step(delta: int): void {
        view.currentIndex = Math.max(0, Math.min(view.count - 1, view.currentIndex + delta));
        view.positionViewAtIndex(view.currentIndex, ListView.Contain);
    }

    Keys.onLeftPressed: root.step(-1)
    Keys.onRightPressed: root.step(1)
    Keys.onPressed: event => {
        if (ActivationKeys.activation(event.key) && view.currentItem) {
            root.opened(root.items[view.currentIndex].app.id);
            event.accepted = true;
        }
    }

    // The keyboard's ring only, never after a click (ADR-0039 step 24, G7).
    KeyFocus {
        id: shelfFocus
    }

    ListView {
        id: view
        width: root.width
        height: Tokens.storeCardHeight
        clip: true
        orientation: ListView.Horizontal
        spacing: Tokens.storeCardGap
        model: root.items
        snapMode: ListView.SnapToItem
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: Appearance.reduceMotion ? 0 : Tokens.storeCarouselMoveMs
        keyNavigationEnabled: false
        interactive: count > root.perPage

        delegate: StoryCard {
            required property var modelData
            width: root.cardWidth
            height: view.height
            item: modelData
            onOpened: id => root.opened(id)
        }
    }

    // The ring of the card the keys are on, outside the view, which cuts at the page's edges; not while its card is out of the page.
    Item {
        readonly property Item card: view.currentItem
        x: card ? card.x - view.contentX : 0
        width: card ? card.width : 0
        height: view.height
        visible: card !== null && x > -1 && x + width < root.width + 1

        FocusRing {
            objectName: "cardRing"
            shapeRadius: Tokens.storeCardRadius
            visible: shelfFocus.active
        }
    }

    CarouselPager {
        id: pager
        anchors.horizontalCenter: parent.horizontalCenter
        y: Tokens.storeCardHeight
        count: root.pages
        current: root.page
        label: qsTr("Stories")
        onPicked: index => root.showPage(index)
    }
}
