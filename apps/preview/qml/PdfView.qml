pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Pdf
import Grassfield.Ui

// PDF through QtPdf (pdfium, no JavaScript): continuous pages, zoom, rotation (view only), search
// text and page navigation. A document protected by a password asks for it here, and keeps it no longer than the view.
FocusScope {
    id: root

    focus: true // the keys turn its pages (Content's loader)

    property var info: ({})
    property int fileIndex: 0
    // Search text from the window's search field.
    property string searchText: ""
    // The page shown first, from 1; 0 for the first.
    property int startPage: 0

    readonly property bool canZoom: doc.status === PdfDocument.Ready
    readonly property bool canRotate: doc.status === PdfDocument.Ready
    readonly property bool canSearch: doc.status === PdfDocument.Ready
    readonly property string zoomLabel: qsTr("%1%").arg(Math.round(view.renderScale * 100))
    readonly property int pageCount: doc.status === PdfDocument.Ready ? doc.pageCount : 1
    readonly property int currentPage: view.currentPage
    readonly property alias document: doc
    // Find: how many places have the text, and which of them is shown (-1: none yet).
    property int matches: 0
    property int matchIndex: -1
    // One opened with a password cannot be printed: the print sheet has no password to open it with.
    readonly property bool canPrint: root.password === ""
    property string password: ""

    Accessible.role: Accessible.Document
    Accessible.name: (root.info.office === true ? qsTr("Document %1") : qsTr("PDF document %1")).arg(DisplayName.text(root.info.name ?? ""))

    // Not before the view has a width: a small document can be ready first, and a page fitted to nothing stays at nothing.
    property bool fitted: false
    function fit(): void {
        if (view.width <= 0)
            return;
        root.fitted = true;
        view.scaleToWidth(view.width, view.height);
    }
    // Fitted first: the place of a page follows the scale.
    function open(): void {
        root.fit();
        if (root.startPage > 1)
            pageSoon.restart();
    }

    // Once the pages have their places. A timer, which goes with the view: Qt.callLater calls a view that has gone.
    Timer {
        id: fitSoon
        interval: 0
        onTriggered: root.open()
    }
    Timer {
        id: pageSoon
        interval: 0
        onTriggered: root.goToPage(root.startPage - 1)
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
    // Round and round, as a text's.
    function nextMatch(): void {
        if (root.matches > 0)
            root.showMatch((view.searchModel.currentResult + 1) % root.matches);
    }
    function previousMatch(): void {
        if (root.matches > 0)
            root.showMatch((Math.max(view.searchModel.currentResult, 0) + root.matches - 1) % root.matches);
    }
    // The page view puts off a jump to a page it does not hold, and forgets it when another one follows at once: laid out now.
    function showMatch(index: int): void {
        view.searchModel.currentResult = index;
        const pages = root.pagesView as TableView;
        if (pages)
            pages.forceLayout();
    }
    // A long document is searched a page after the other.
    readonly property bool searching: view.searchModel.status === PdfSearchModel.Status.Searching
    // The first match on `page` (from 0), when there is one: the same words can be elsewhere before it.
    function showMatchOn(page: int): bool {
        const found = view.searchModel;
        for (let i = 0; i < found.rowCount(); i++) {
            if (found.data(found.index(i, 0), PdfSearchModel.Role.Page) === page) {
                root.showMatch(i);
                return true;
            }
        }
        return false;
    }
    function countMatches(): void {
        root.matches = root.searchText === "" ? 0 : view.searchModel.rowCount();
        root.matchIndex = root.matches > 0 ? view.searchModel.currentResult : -1;
    }

    // The page view's own parts that QtQuick.Pdf does not expose: the pages' Flickable (the arrows scroll it, and its margin places a
    // match) and the colours of its marks. Looked up by what they hold; without them the view is as Qt draws it.
    property Item pagesView: null
    property var marks: null
    function firstWith(things: var, name: string): var {
        for (let i = 0; i < things.length; i++) {
            if (things[i][name] !== undefined)
                return things[i];
        }
        return null;
    }
    function findParts(): void {
        root.pagesView = root.firstWith(view.children, "jumpLocationMargin");
        root.marks = root.firstWith(view.resources, "currentSearchResultStrokeColor");
    }
    Binding {
        target: root.marks
        when: root.marks !== null
        property: "currentSearchResultStrokeColor"
        value: Appearance.colors.accent
    }
    Binding {
        target: root.marks
        when: root.marks !== null
        property: "pageSearchResultsColor"
        value: Appearance.withAlpha(Appearance.highlight, Tokens.previewTextSelectionOpacity)
    }
    // A match stands a third of the way down, with what is around it, not on the first line under the toolbar.
    Binding {
        target: root.pagesView
        when: root.pagesView !== null && root.searchText !== ""
        property: "jumpLocationMargin"
        value: Qt.point(Tokens.spacingLg, Math.round(view.height / 3))
    }

    // It glides to a match or a page, and is there at once under Reduce Motion.
    Binding {
        target: root.pagesView
        when: root.pagesView !== null
        property: "animate"
        value: !Appearance.reduceMotion
    }

    // Down and Up scroll by a few lines while there is something left of the document; Page Down and Page Up turn the pages.
    function scrollBy(delta: real): void {
        const pages = root.pagesView as Flickable;
        if (!pages) {
            root.goToPage(view.currentPage + (delta > 0 ? 1 : -1));
            return;
        }
        pages.contentY = Math.max(pages.originY, Math.min(pages.originY + pages.contentHeight - pages.height, pages.contentY + delta));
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
        password: root.password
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
        Component.onCompleted: root.findParts()
        onWidthChanged: if (doc.status === PdfDocument.Ready && width > 0 && (!root.fitted || renderScale === 1))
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
                // The page view is a TableView that does not scroll by keys.
                root.scrollBy((event.key === Qt.Key_Down ? 1 : -1) * view.height * Tokens.previewScrollStep);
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
                root.countMatches();
            }
            function onRowsInserted(): void {
                root.countMatches();
            }
            function onRowsRemoved(): void {
                root.countMatches();
            }
            function onCurrentResultChanged(): void {
                root.countMatches();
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
        if (root.passwordAsked || root.password !== "")
            return true;
        const e = doc.error;
        return typeof e === "number" && [PdfDocument.IncorrectPassword, PdfDocument.UnsupportedSecurityScheme].some(v => typeof v === "number" && v === e);
    }

    Message {
        anchors.fill: parent
        visible: doc.status === PdfDocument.Error && !root.locked
        alert: true
        title: qsTr("This PDF cannot be opened.")
        text: qsTr("The file is damaged or not a PDF document.")
    }

    // The password of a protected document (a bank statement, a payslip): asked here, handed to the reader and to nothing else.
    onLockedChanged: if (root.locked)
        Qt.callLater(() => passwordField.forceActiveFocus())

    Column {
        id: passwordForm
        objectName: "passwordForm"
        anchors.centerIn: parent
        width: Math.min(Tokens.panelAlertWidth, parent.width - 2 * Tokens.spacingLg)
        visible: root.locked
        spacing: Tokens.spacingMd

        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            name: "lock-fill"
            size: Tokens.captureThumbnailButtonSize
            color: Appearance.windowSecondary
        }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyBodyLineHeight
            text: qsTr("This document is protected by a password")
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyBodySize
            font.weight: Tokens.typographyTitleWeight
            Accessible.role: Accessible.Heading
        }
        Text {
            objectName: "passwordRefused"
            width: parent.width
            visible: root.password !== ""
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            text: qsTr("This password does not open it. Try again.")
            color: Appearance.colors.danger
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            Accessible.role: Accessible.AlertMessage
        }
        PasswordField {
            id: passwordField
            objectName: "passwordField"
            width: parent.width
            placeholderColor: Appearance.fieldPlaceholder
            accessibleName: qsTr("Password of the document")
            onSubmitted: text => root.password = text
        }
        Button {
            objectName: "passwordOpen"
            anchors.horizontalCenter: parent.horizontalCenter
            primary: true
            push: true
            text: qsTr("Open")
            onClicked: passwordField.submit()
        }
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
