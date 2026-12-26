pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// The window of a card: one item's (InfoCard) or that of several (SharedInfoCard), whichever `info` is about. The selection card
// (`follows`; docs/specs/files.md "Selection card") is the same window turned to what is selected in the browser window that opened it.
Window {
    id: root

    required property var app
    // FolderModel.info(), or FolderModel.sharedInfo() for several items.
    required property var info
    // The browser window that owns this one; null for `--info`.
    property var browser: null
    property bool follows: false
    // The card itself.
    readonly property var card: page.item

    title: root.follows ? qsTr("Selection Card") : root.card ? root.card.title : ""
    width: Tokens.filesInfoWindowWidth
    height: Tokens.filesInfoWindowHeight
    minimumWidth: Tokens.filesInfoWindowWidth
    minimumHeight: Tokens.filesInfoWindowHeight / 2
    color: Appearance.windowFill
    visible: true

    onClosing: {
        if (root.card)
            root.card.commit();
        Qt.callLater(root.destroy);
    }

    // Only while this window is the key window: Qt also matches a window's Shortcuts while its transient parent (the
    // browser) has the keyboard, and Escape or Ctrl+W typed there closed the card or went astray. Not under a question: Escape
    // answers it, and closed the card with it.
    readonly property bool keysHere: root.app.focusWindow === root && !(root.card && root.card.asking)
    Shortcut {
        sequences: [StandardKey.Close, "Escape"]
        enabled: root.keysHere
        onActivated: root.close()
    }
    // The key that opened the selection card closes it, here as in the browser window.
    Shortcut {
        sequence: "Ctrl+Alt+I"
        enabled: root.follows && root.keysHere
        onActivated: root.close()
    }

    // An item renamed or moved, here or elsewhere: its card goes with it.
    Connections {
        target: root.app
        ignoreUnknownSignals: true
        function onItemsMoved(from: var, to: var): void {
            const moved = root.app.infoAfterMove(root.info, from, to);
            if (moved.url !== undefined)
                root.info = moved;
        }
    }

    // The selection card -------------------------------------------------------------------------

    readonly property var listing: root.follows && root.browser && root.browser.tab ? root.browser.tab.activeFolder : null
    onListingChanged: settle.restart()

    Connections {
        target: root.listing
        ignoreUnknownSignals: true
        function onSelectionChanged(): void {
            settle.restart();
        }
        function onUrlChanged(): void {
            settle.restart();
        }
        function onLoadingChanged(): void {
            settle.restart();
        }
        // Dates, sizes, thumbnails. They arrive all the time while a folder is read: the wait is not begun again for each.
        function onDataChanged(): void {
            if (!settle.running)
                settle.start();
        }
        // The folder itself says its Git project.
        function onGitChanged(): void {
            if (!settle.running)
                settle.start();
        }
    }

    // An arrow held down goes through the list without a card made for each item.
    Timer {
        id: settle
        interval: Tokens.filesCardFollowDelay
        onTriggered: root.follow()
    }

    function sameItems(a: var, b: var): bool {
        if (a.urls !== undefined || b.urls !== undefined)
            return a.urls !== undefined && b.urls !== undefined && JSON.stringify(a.urls) === JSON.stringify(b.urls);
        return root.app.sameUrl(a.url, b.url);
    }

    function follow(): void {
        // A question over the card is about the item it shows: answered first.
        if (!root.listing || !root.card || root.card.asking)
            return;
        const next = root.browser.tab.cardInfo();
        // A folder that has not answered yet.
        if (next.name === undefined && next.urls === undefined)
            return;
        if (root.sameItems(root.info, next)) {
            if (JSON.stringify(root.info) !== JSON.stringify(next))
                root.info = next;
            return;
        }
        // A comment that could not be written stays in its field, on its item.
        if (!root.card.commit())
            return;
        const at = root.card.scrolled;
        page.active = false;
        root.info = next;
        page.active = true;
        root.card.scrolled = at;
    }

    // Opened to be read beside the list: the keyboard goes back to the browser window the first time this one takes it.
    property bool givesKeyboardBack: root.follows
    Connections {
        target: root.app
        ignoreUnknownSignals: true
        function onFocusWindowChanged(): void {
            if (!root.givesKeyboardBack || root.app.focusWindow !== root)
                return;
            root.givesKeyboardBack = false;
            Qt.callLater(() => root.browser.requestActivate());
        }
    }

    // ADR-0015: the window draws its own chrome (the titlebar style of grassfield-ui); the apps' tagger
    // (apps/windowchrome.h) names its role for the compositor, whose plugin then draws no titlebar on it.
    property string gfChromeRole: "info"

    UnifiedToolbar {
        id: chrome
        width: parent.width
        window: root
        style: "titlebar"
        title: root.title
        doubleClickAction: root.app.titlebarDoubleClick
        canMinimize: root.app.canMinimize
    }

    // Over the whole window, for the questions a card asks; its page starts under the titlebar.
    Loader {
        id: page
        anchors.fill: parent
        sourceComponent: root.info.urls !== undefined ? severalComponent : oneComponent
    }

    Component {
        id: oneComponent
        InfoCard {
            app: root.app
            info: root.info
            browser: root.browser
            topMargin: chrome.height
            onAskingChanged: settle.restart()
        }
    }

    Component {
        id: severalComponent
        SharedInfoCard {
            app: root.app
            info: root.info
            topMargin: chrome.height
        }
    }
}
