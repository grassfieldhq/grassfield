pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Pdf
import Grassfield.Ui

// PDF through QtPdf (pdfium, no JavaScript): continuous pages, zoom, rotation (view only), search
// text and page navigation. Encrypted documents are not supported in v1.
FocusScope {
    id: root

    focus: true // the keys turn its pages (Content's loader)

    property var info: ({})
    property int fileIndex: 0
    // Search text from the window's search field.
    property string searchText: ""

    readonly property bool canZoom: doc.status === PdfDocument.Ready
    readonly property bool canRotate: doc.status === PdfDocument.Ready
    readonly property bool canSearch: doc.status === PdfDocument.Ready
    readonly property string zoomLabel: Math.round(view.renderScale * 100) + "%"
    readonly property int pageCount: doc.status === PdfDocument.Ready ? doc.pageCount : 1
    readonly property int currentPage: view.currentPage
    readonly property alias document: doc
    property int matches: 0

    Accessible.role: Accessible.Document
    Accessible.name: (root.info.office === true ? qsTr("Document %1") : qsTr("PDF document %1")).arg(DisplayName.text(root.info.name ?? ""))

    function fit(): void {
        view.scaleToWidth(view.width, view.height);
    }
    // Once the pages have their places. A timer, which goes with the view: Qt.callLater calls a view that has gone.
    Timer {
        id: fitSoon
        interval: 0
        onTriggered: root.fit()
    }
    function actualSize(): void {
        view.resetScale();
    }
    function zoomIn(): void {
        view.renderScale = Math.min(Tokens.previewZoomMax, view.renderScale * Tokens.previewZoomStep);
    }
    function zoomOut(): void {
        view.renderScale = Math.max(Tokens.previewZoomMin, view.renderScale / Tokens.previewZoomStep);
    }
    function rotate(direction: int): void {
        view.pageRotation += direction * 90;
    }
    function goToPage(page: int): void {
        view.goToPage(Math.max(0, Math.min(doc.pageCount - 1, page)));
    }
    function nextMatch(): void {
        view.searchForward();
    }
    function previousMatch(): void {
        view.searchBack();
    }

    // Kept when the item leaves: an empty one would load, and its pages fail, in a view about to go.
    property url source
    onInfoChanged: {
        if (root.info.url)
            root.source = root.info.url;
    }

    PdfDocument {
        id: doc
        source: root.source
        onStatusChanged: () => {
            // Each load starts at Loading: what the load before it asked for is forgotten.
            if (doc.status !== PdfDocument.Error)
                root.passwordAsked = false;
            if (doc.status === PdfDocument.Ready)
                fitSoon.restart();
        }
    }

    // The document asked for a password while loading (its passwordRequired signal; a Qt without it is not an error here).
    property bool passwordAsked: false
    Connections {
        target: doc
        ignoreUnknownSignals: true
        function onPasswordRequired(): void {
            root.passwordAsked = true;
        }
    }

    // The content has scrolled under the window's toolbar: the toolbar draws its rule (ADR-0039 D3, step 16). The page view is
    // a TableView it does not expose, so past the first page (within it, the rule waits; NOT VERIFIED here: QtQuick.Pdf is not
    // in the test container).
    readonly property bool scrolled: view.currentPage > 0

    PdfMultiPageView {
        id: view
        anchors {
            fill: parent
            bottomMargin: some.visible ? some.height : 0
        }
        clip: some.visible // its pages would show under the words below them
        document: doc
        visible: doc.status === PdfDocument.Ready
        searchString: root.searchText
        focus: true
        onWidthChanged: if (doc.status === PdfDocument.Ready && width > 0 && renderScale === 1)
            fitSoon.restart()

        Keys.onPressed: event => {
            if (event.key === Qt.Key_PageDown) {
                root.goToPage(view.currentPage + 1);
                event.accepted = true;
            } else if (event.key === Qt.Key_PageUp) {
                root.goToPage(view.currentPage - 1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Home) {
                root.goToPage(0);
                event.accepted = true;
            } else if (event.key === Qt.Key_End) {
                root.goToPage(doc.pageCount - 1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                // The page view is a TableView that does not scroll by keys: arrows turn pages.
                root.goToPage(view.currentPage + (event.key === Qt.Key_Down ? 1 : -1));
                event.accepted = true;
            }
        }

        WheelHandler {
            acceptedModifiers: Qt.ControlModifier
            onWheel: event => {
                if (event.angleDelta.y > 0)
                    root.zoomIn();
                else if (event.angleDelta.y < 0)
                    root.zoomOut();
            }
        }

        Connections {
            target: view.searchModel
            function onModelReset(): void {
                root.matches = view.searchModel.rowCount();
            }
            function onRowsInserted(): void {
                root.matches = view.searchModel.rowCount();
            }
        }
    }

    // passwordRequired is a signal of PdfDocument, not a property (always truthy when read): the document having asked for
    // a password says that it is the password that stops it. PdfDocument.error is a translated text in QtQuick.Pdf (nothing
    // to compare with an enum value); where it is the error's number it is compared with the names that are numbers there,
    // so that a name this Qt does not have never matches.
    readonly property bool locked: {
        if (doc.status !== PdfDocument.Error)
            return false;
        if (root.passwordAsked)
            return true;
        const e = doc.error;
        return typeof e === "number" && [PdfDocument.IncorrectPassword, PdfDocument.UnsupportedSecurityScheme].some(v => typeof v === "number" && v === e);
    }

    Message {
        anchors.fill: parent
        visible: doc.status === PdfDocument.Error
        alert: !root.locked
        title: root.locked ? qsTr("Password protected") : qsTr("This PDF cannot be opened.")
        text: root.locked ? qsTr("Encrypted documents are not supported yet.") : qsTr("The file is damaged or not a PDF document.")
    }

    // An office document's pages stop at a count (ADR-0085): said when they reach it, as nothing else would (R-6.13.3).
    Text {
        id: some
        objectName: "firstPagesOnly"
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        visible: root.info.mostPages !== undefined && root.pageCount >= root.info.mostPages
        topPadding: Tokens.spacingSm
        bottomPadding: Tokens.spacingSm
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        text: qsTr("The first %n pages are shown.", "", root.info.mostPages ?? 0)
        color: Appearance.windowSecondary
        font.family: Appearance.fontFamily
        font.pixelSize: Tokens.typographyCaptionSize
    }

    // Loading: the shared Spinner with its word (the state form of every surface).
    Message {
        anchors.fill: parent
        visible: doc.status === PdfDocument.Loading
        busy: true
        text: qsTr("Loading…")
    }
}
