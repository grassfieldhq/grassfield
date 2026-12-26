import QtQuick
import Grassfield.Ui

// The view of one file: picks the viewer by kind (loaded on demand, so QtPdf and QtMultimedia are
// only loaded when needed) or shows why there is nothing to show.
Item {
    id: root

    required property var backend
    required property int fileIndex
    property bool autoplay: false
    property string searchText: ""

    // What the backend found in the file (PreviewApp.inspect). Read on the backend's worker (P4 of the 2026-11 audit: the
    // sniffing, an image's size, a text's 2 MiB never on this thread): until it is in, the file's name and kind from the
    // list, `pending` set (no message, no viewer yet). A backend without requestInspect (the tests' doubles) answers at once.
    property var info: ({})
    property int inspectRequest: 0

    // One entry of the list: asked alone, the list may hold a folder's thousands of files.
    function fileAt(index: int): var {
        return typeof root.backend.fileAt === "function" ? root.backend.fileAt(index) : root.backend.files[index];
    }

    function provisional(index: int): var {
        const f = root.fileAt(index);
        return {ok: false, pending: true, name: f?.name ?? "", kind: f?.kind ?? "", url: f?.url ?? ""};
    }

    function inspect(): void {
        if (typeof root.backend.requestInspect === "function") {
            root.info = root.provisional(root.fileIndex);
            root.inspectRequest = root.backend.requestInspect(root.fileIndex);
        } else {
            root.inspectRequest = 0;
            root.info = root.backend.inspect(root.fileIndex);
        }
    }

    Connections {
        target: root.backend
        ignoreUnknownSignals: true

        function onInspected(request: int, info: var): void {
            if (request !== 0 && request === root.inspectRequest)
                root.info = info;
        }
    }
    // Whether a picture's menu offers it as the wallpaper (the Viewer's window; not a Glance).
    property bool takesWallpaper: false
    // The loaded viewer (common interface: canZoom, zoomLabel, pageCount, currentPage, zoomIn() ...).
    // What the note under the view takes of its height: what floats over the foot of the view stands above it.
    readonly property real noteHeight: noteBar.visible ? noteBar.height : 0
    readonly property var view: loader.item

    // The viewers scroll their content (PDF pages, zoomed images): nothing may be drawn over the toolbar.
    clip: true

    function fileSource(kind: string): string {
        switch (kind) {
        case "image":
            return "ImageView.qml";
        case "pdf":
            return "PdfView.qml";
        case "text":
            return "TextView.qml";
        case "audio":
        case "video":
            return "MediaView.qml";
        }
        return "";
    }

    // A new file gets a fresh viewer (zoom, rotation and page do not carry over).
    // The folder listing can move the opened file to another index: the same file keeps its viewer (no flash).
    property string shownUrl: ""
    Component.onCompleted: {
        root.shownUrl = String(root.fileAt(root.fileIndex)?.url ?? "");
        root.inspect();
    }
    onFileIndexChanged: root.follow()
    // The list changed under the view (a file thrown away, a copy saved): another file may now have this place.
    Connections {
        target: root.backend
        ignoreUnknownSignals: true

        function onFilesChanged(): void {
            Qt.callLater(root.follow);
        }
    }

    function follow(): void {
        const url = String(root.fileAt(root.fileIndex)?.url ?? "");
        if (url === "") // the last file has gone, and the window with it
            return;
        const same = url === root.shownUrl;
        root.shownUrl = url;
        if (same)
            return;
        root.inspect();
        loader.active = false;
        Qt.callLater(() => loader.active = Qt.binding(() => root.info.ok === true));
    }

    Loader {
        id: loader
        objectName: "contentLoader"
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            bottom: noteBar.top
        }
        active: root.info.ok === true
        source: root.fileSource(root.info.kind ?? "")
    }

    Binding {
        target: loader.item
        property: "info"
        value: root.info
        when: loader.item !== null
    }

    Binding {
        target: loader.item
        property: "fileIndex"
        value: root.fileIndex
        when: loader.item !== null
    }

    // Select Text in Images (ADR-0045 OC-2): the text and the QR codes of a still image (one frame, not animated), read
    // while preview.textInImages is on; the image view shows them.
    ImageText {
        id: imageText
        backend: root.backend
        fileIndex: root.fileIndex
        url: root.info.ok === true && root.info.kind === "image" && root.info.animated !== true && (root.info.frames ?? 1) === 1 ? String(root.info.url ?? "") : ""
        active: root.backend.textInImages === true
    }

    Binding {
        target: loader.item
        property: "backend"
        value: root.backend
        when: loader.item !== null && (root.info.kind === "image" || root.info.kind === "text")
    }

    // The window saves copies of a picture (the viewer; not a Glance).
    property bool editable: false
    Binding {
        target: loader.item
        property: "editable"
        value: root.editable
        when: loader.item !== null && root.info.kind === "image"
    }

    Binding {
        target: loader.item
        property: "takesWallpaper"
        value: root.takesWallpaper
        when: loader.item !== null && root.info.kind === "image"
    }

    Binding {
        target: loader.item
        property: "textPage"
        value: imageText.page
        when: loader.item !== null && root.info.kind === "image"
    }

    Binding {
        target: loader.item
        property: "codes"
        value: imageText.codes
        when: loader.item !== null && root.info.kind === "image"
    }

    Binding {
        target: loader.item
        property: "searchText"
        value: root.searchText
        when: loader.item !== null && (root.info.kind === "pdf" || root.info.kind === "text")
    }

    Binding {
        target: loader.item
        property: "autoplay"
        value: root.autoplay
        when: loader.item !== null && (root.info.kind === "audio" || root.info.kind === "video")
    }

    // A word about what is shown, under it: only the beginning of a long text, a damaged picture, a turn the file did not take
    // (audit of 2026-12-26, A5-50, A5-46).
    readonly property string note: root.info.ok === true ? root.info.note ?? root.view?.note ?? "" : ""
    Rectangle {
        id: noteBar
        objectName: "contentNote"
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        height: root.note !== "" ? noteText.implicitHeight + 2 * Tokens.spacingXs : 0
        visible: height > 0
        color: Appearance.withAlpha(Appearance.colors.fill, Tokens.materialFillOpacity)

        Text {
            id: noteText
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: Tokens.spacingLg
                rightMargin: Tokens.spacingLg
            }
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            lineHeightMode: Text.FixedHeight
            lineHeight: Tokens.typographyCaptionLineHeight
            text: root.note
            color: Appearance.colors.text
            font.family: Appearance.fontFamily
            font.pixelSize: Tokens.typographyCaptionSize
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }
    }

    Message {
        objectName: "contentMessage"
        anchors.fill: parent
        visible: root.info.ok !== true && root.info.pending !== true
        // Nothing was opened: which file, and why (the backend's sentence; its English errors are the terminal's).
        readonly property var refusal: root.info.name ? null : root.backend.refusal ?? null
        title: root.info.name ? DisplayName.text(root.info.name) : refusal?.title ? DisplayName.text(refusal.title) : qsTr("Nothing to show")
        text: refusal?.text ?? root.info.error ?? ""
    }
}
