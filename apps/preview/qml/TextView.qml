pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Markdown.js" as Markdown

// Plain text and code, read only. The text is always PlainText (never interpreted as markup), except a Markdown document,
// which shows rendered (the owner's report on 1.0.0-rc9): the backend
// turns it into rich text with its pictures checked and served by Preview itself (PreviewApp.inspect `markdown`, `html`;
// previewlogic markdownHtml). `showSource` (View > Show Markdown Source, the toolbar's source button) shows its plain text.
FocusScope {
    id: root

    focus: true // its text scrolls with the keys (Content's loader)

    property var info: ({})
    property int fileIndex: 0
    // PreviewApp (Content.qml binds it): Copy of a long text goes through its clipboard call.
    property var backend: null

    // A long text comes in pieces of whole lines (PreviewApp.inspect `chunks`, P7 of the 2026-11 audit): a list lays out only
    // the pieces on screen, so a zoom step or a new window width re-lays out a screenful, not 2 MiB. Select All and Copy
    // still take the whole text; a drag selects within one piece.
    // A Markdown document shown rendered (one rich text, never in pieces), or its source.
    property bool showSource: false
    readonly property bool canShowSource: root.info.markdown === true
    readonly property bool rendered: root.canShowSource && !root.showSource && typeof root.info.html === "string"
    readonly property var chunks: root.rendered ? [] : (root.info.chunks ?? [])
    readonly property bool chunked: root.chunks.length > 0
    // The text item shown when the text is not in pieces.
    readonly property var edit: root.rendered ? rich : plain
    // Select All in pieces: every piece shows selected and Copy takes the whole text.
    property bool allSelected: false
    // The piece holding the selection made with the pointer, and its text.
    property int selectedChunk: -1
    property string chunkSelection: ""
    // The width the text wraps at: follows the window, a moment after a live resize settles (one layout, not one per step).
    property real wrapWidth: 0

    readonly property bool canZoom: true
    readonly property bool canRotate: false
    // Find (Ctrl+F, the toolbar's search field; audit of 2026-12-24): what the field holds, how many places have it, and which of
    // them is shown (-1: none). The place shown is the view's selection, so Copy takes it.
    readonly property bool canSearch: root.chunked || root.edit.length > 0
    property string searchText: ""
    readonly property int matches: root.found.length
    property int matchIndex: -1
    // The places, in the text's order: {piece, at, length} (`piece` 0 where the text is not in pieces).
    property var found: []
    readonly property string zoomLabel: qsTr("%1%").arg(Math.round(root.factor * 100))
    readonly property int pageCount: 1
    property int currentPage: 0
    property real factor: 1
    // Edit menu (GlobalMenu.qml): the selection of the text.
    readonly property bool canCopy: root.chunked ? (root.allSelected || root.chunkSelection !== "") : root.edit.selectedText !== ""
    readonly property bool canSelectAll: root.chunked || root.edit.length > 0

    Accessible.role: Accessible.Document
    Accessible.name: qsTr("Text %1").arg(root.info.name ?? "")

    function selectedText(): string {
        return !root.chunked ? root.edit.selectedText : root.allSelected ? String(root.info.text ?? "") : root.chunkSelection;
    }

    function copy(): void {
        if (!root.chunked) {
            root.edit.copy();
            return;
        }
        const text = root.selectedText();
        if (text !== "" && root.backend)
            root.backend.copyText(text, false);
    }
    function selectAll(): void {
        if (!root.chunked) {
            root.edit.selectAll();
            return;
        }
        root.selectedChunk = -1;
        root.chunkSelection = "";
        root.allSelected = true;
    }

    // At most this many places are counted: a letter in a 2 MiB text.
    readonly property int maxFound: 10000

    // Every place of `searchText`, upper and lower case alike, in what is on screen: the text, or a Markdown document as it is
    // rendered. The place shown stays the nearest one after the one before (typing on narrows it down).
    function find(): void {
        findSoon.stop();
        const before = root.matchIndex >= 0 ? root.found[root.matchIndex] : null;
        const places = [];
        if (root.searchText !== "") {
            const pattern = new RegExp(root.searchText.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"), "gi");
            const texts = root.chunked ? root.chunks : [root.rendered ? rich.getText(0, rich.length) : plain.text];
            for (let i = 0; i < texts.length && places.length < root.maxFound; i++) {
                pattern.lastIndex = 0;
                let m = pattern.exec(texts[i]);
                while (m && places.length < root.maxFound) {
                    places.push({piece: i, at: m.index, length: m[0].length});
                    m = pattern.exec(texts[i]);
                }
            }
        }
        root.matchIndex = -1;
        root.found = places;
        if (places.length === 0)
            return;
        const next = before ? places.findIndex(p => p.piece > before.piece || (p.piece === before.piece && p.at >= before.at)) : 0;
        root.showMatch(Math.max(0, next));
    }

    // Selects a place and brings it on screen.
    function showMatch(index: int): void {
        const place = root.found[index];
        if (!place)
            return;
        root.matchIndex = index;
        root.allSelected = false;
        let item = root.edit;
        const view = root.chunked ? list : flick;
        if (root.chunked) {
            list.positionViewAtIndex(place.piece, ListView.Contain);
            item = list.itemAtIndex(place.piece);
            if (!item)
                return;
        }
        item.select(place.at, place.at + place.length);
        const line = item.positionToRectangle(place.at);
        const top = item.mapToItem(view.contentItem, 0, line.y).y;
        if (top < view.contentY || top + line.height > view.contentY + view.height)
            root.scrollBy(view, top - view.contentY - (view.height - line.height) / 2);
    }

    // Next and previous go round at the ends, as in a PDF.
    function nextMatch(): void {
        if (findSoon.running)
            root.find();
        else if (root.matches > 0)
            root.showMatch((root.matchIndex + 1) % root.matches);
    }
    function previousMatch(): void {
        if (findSoon.running)
            root.find();
        else if (root.matches > 0)
            root.showMatch((root.matchIndex + root.matches - 1) % root.matches);
    }

    onSearchTextChanged: root.searchText === "" ? root.find() : findSoon.restart()
    onRenderedChanged: if (root.searchText !== "")
        findSoon.restart()

    // A debounce (logic, ADR-0039 D7), not a visible timing: a long text is searched once the typing pauses.
    Timer {
        id: findSoon
        interval: 120
        onTriggered: root.find()
    }

    function scrollBy(view: var, step: real): void {
        view.contentY = Math.max(view.originY, Math.min(view.originY + view.contentHeight - view.height, view.contentY + step));
    }
    function keyScroll(view: var, event: var): void {
        if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
            root.scrollBy(view, (event.key === Qt.Key_Down ? 1 : -1) * Tokens.previewCodeFontSize * 3);
            event.accepted = true;
        } else if (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp) {
            root.scrollBy(view, (event.key === Qt.Key_PageDown ? 1 : -1) * view.height * 0.9);
            event.accepted = true;
        }
    }

    onWidthChanged: {
        if (root.wrapWidth <= 0)
            root.wrapWidth = root.width;
        else
            settle.restart();
    }
    Component.onCompleted: root.wrapWidth = root.width
    onChunksChanged: {
        root.allSelected = false;
        root.selectedChunk = -1;
        root.chunkSelection = "";
        if (root.searchText !== "")
            findSoon.restart();
    }

    // A debounce (logic, ADR-0039 D7), not a visible timing.
    Timer {
        id: settle
        interval: 120
        onTriggered: root.wrapWidth = root.width
    }

    function zoomIn(): void {
        root.factor = Math.min(Tokens.previewZoomMax, root.factor * Tokens.previewZoomStep);
    }
    function zoomOut(): void {
        root.factor = Math.max(Tokens.previewZoomMin, root.factor / Tokens.previewZoomStep);
    }
    function fit(): void {
        root.factor = 1;
    }
    function actualSize(): void {
        root.factor = 1;
    }
    function rotate(direction: int): void {
    }
    function goToPage(page: int): void {
    }

    // The content has scrolled under the window's toolbar: the toolbar draws its rule (ADR-0039 D3, step 16).
    readonly property bool scrolled: root.chunked ? list.contentY > list.originY : flick.contentY > flick.originY

    Flickable {  // focus-ok: one text, no control
        id: flick
        anchors.fill: parent
        visible: !root.chunked
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: width
        contentHeight: root.edit.height + 2 * root.edit.y
        flickableDirection: Flickable.VerticalFlick
        focus: !root.chunked

        // The overlay scroll bar every scrolling view of the apps shows (ADR-0039 step 16).
        ScrollBar.vertical: ScrollBar {}

        Keys.onPressed: event => root.keyScroll(flick, event)

        TextEdit {
            id: plain
            visible: !root.rendered
            TextCursor {}
            x: Tokens.spacingMd
            y: Tokens.spacingMd
            width: Math.max(0, root.wrapWidth - 2 * Tokens.spacingMd)
            readOnly: true
            selectByMouse: true
            // The selection survives the global menu taking the keyboard (Edit > Copy acts on it).
            persistentSelection: true
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
            text: root.chunked || root.rendered ? "" : (root.info.text ?? "")
            color: Appearance.colors.text
            selectedTextColor: Appearance.highlightText
            selectionColor: Appearance.highlight
            font.family: Tokens.typographyMonoFamily
            font.pixelSize: Tokens.previewCodeFontSize * root.factor

            Keys.forwardTo: [plainMenu]
            TextMenu {
                id: plainMenu
            }
        }

        // The rendered Markdown: rich text made by the backend from Qt's own Markdown reader (its raw HTML off), pictures
        // only from Preview's image provider at their served size, laid out no wider than the column: the backend's
        // fitMarkdownImages changes the picture formats only, so a resize never parses the text again and keeps the
        // selection. Read only, selectable; Copy gives the text.
        TextEdit {
            id: rich
            objectName: "markdownText"
            visible: root.rendered
            x: Tokens.previewMarkdownPadding
            y: Tokens.previewMarkdownPadding
            width: Math.max(0, root.wrapWidth - 2 * Tokens.previewMarkdownPadding)
            readOnly: true
            selectByMouse: true
            persistentSelection: true
            textFormat: TextEdit.RichText
            wrapMode: TextEdit.Wrap
            // Code blocks on the control fill, which shows in both appearances (light: black at 6 %, dark: white at 14 %).
            text: root.rendered ? Markdown.styled(root.info.html, {link: Appearance.colors.accent, code: Appearance.buttonFill}) : ""
            color: Appearance.colors.text
            selectedTextColor: Appearance.highlightText
            selectionColor: Appearance.highlight
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.previewMarkdownFontSize * root.factor
            Accessible.role: Accessible.Document
            Accessible.name: qsTr("Text %1").arg(root.info.name ?? "")

            function fitPictures(): void {
                if (root.rendered && root.backend && typeof root.backend.fitMarkdownImages === "function")
                    root.backend.fitMarkdownImages(rich.textDocument, rich.width);
            }
            onTextChanged: rich.fitPictures()
            onWidthChanged: rich.fitPictures()

            // A link opens in the browser (http and https only, PreviewApp.openLink checks it again); any other target
            // (another file, an anchor in the page) does nothing.
            onLinkActivated: link => {
                if (Markdown.isWebLink(link) && root.backend && typeof root.backend.openLink === "function")
                    root.backend.openLink(link);
            }

            HoverHandler {
                cursorShape: rich.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.IBeamCursor
            }

            Keys.forwardTo: [richMenu]
            TextMenu {
                id: richMenu
            }
        }
    }

    ListView {
        id: list
        objectName: "textChunks"
        anchors.fill: parent
        visible: root.chunked
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        focus: root.chunked
        model: root.chunked ? root.chunks : []
        header: Item {
            height: Tokens.spacingMd
            width: 1
        }
        footer: Item {
            height: Tokens.spacingMd
            width: 1
        }

        ScrollBar.vertical: ScrollBar {}

        Keys.onPressed: event => root.keyScroll(list, event)

        delegate: TextEdit {
            id: piece

            required property int index
            required property string modelData

            TextCursor {}
            x: Tokens.spacingMd
            width: Math.max(0, root.wrapWidth - 2 * Tokens.spacingMd)
            readOnly: true
            selectByMouse: true
            persistentSelection: true
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
            text: piece.modelData
            color: Appearance.colors.text
            selectedTextColor: Appearance.highlightText
            selectionColor: Appearance.highlight
            font.family: Tokens.typographyMonoFamily
            font.pixelSize: Tokens.previewCodeFontSize * root.factor

            // The whole text's Copy and Select All, not this piece's.
            Keys.forwardTo: [pieceMenu]
            TextMenu {
                id: pieceMenu
                commands: ({
                        copy: () => root.copy(),
                        selectAll: () => root.selectAll()
                    })
            }

            function follow(): void {
                if (root.allSelected)
                    piece.selectAll();
                else if (root.selectedChunk !== piece.index && piece.selectedText !== "")
                    piece.deselect();
            }
            Component.onCompleted: piece.follow()
            Connections {
                target: root
                function onAllSelectedChanged(): void {
                    piece.follow();
                }
                function onSelectedChunkChanged(): void {
                    piece.follow();
                }
            }
            onSelectedTextChanged: {
                if (root.allSelected || piece.selectedText === "")
                    return;
                root.selectedChunk = piece.index;
                root.chunkSelection = piece.selectedText;
            }
            TapHandler {
                onPressedChanged: {
                    if (pressed && root.allSelected)
                        root.allSelected = false;
                }
            }
        }
    }
}
