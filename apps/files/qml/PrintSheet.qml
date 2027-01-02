pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// grassfield-portal's print sheet (ADR-0035 D-7, steps 6a and 6b; docs/specs/system-dialogs.md section 7, PR1-PR6; owner
// decisions Q-32 and Q-35; UI audit 2026-12-09, section 10.4): an application's Print… (xdg-desktop-portal's PreparePrint, or
// Print with the document) on its window, in Grassfield's own form: the title in the window title style (never a heading role:
// docs/design-system.md sections 5 and 12.10), then the settings as grouped rows, the form of Settings' groups (a caption over
// rows on the group fill, the control at the row's end):
// - Printer: CUPS's printers (the default first, then Add a printer…, which opens Settings > Printers), a Spinner while they are
//   looked for or the chosen one's options are read; "Same settings as last time" when something was printed before (the
//   last print's two sides, colour and printer options, grassfield-portal's Last Used Settings);
// - Copies and pages: Copies, Pages (All pages, the current page or the selection when the application has them, or Some
//   pages, whose numbers are typed in the row that appears under it, "1-3, 5");
// - Layout: Orientation and Scale (not for a document sent first: it is laid out already), Both sides and Colour when the
//   printer has them;
// - Paper: Paper size, then the printer's own Paper source, Paper type and Quality when it reports them;
// - Output: the printer's own Output tray and Finishing, when it reports them.
// Under them, "Open in Viewer" at the leading edge, and "Save as PDF…", Cancel and Print at the trailing edge. A document the
// application sends first (Print with no token, `request.document`: Grassfield's own Viewer and Memos send theirs, Q-32) gets
// its preview on the left, page by page, its arrows the toolbar's back and forward in one group. The sheet is Highland Mist of
// the panel class (docs/design-system.md sections 4.3 and 12.10). Made by FilePanels.qml, modal over the application's window
// as its panels are.
// - Return prints when Print is enabled; Esc and the compositor's close cancel; Page Up and Page Down turn the preview's pages.
// - The printers are asked off the GUI thread (Print, apps/portal/src/print.h): "Looking for printers…" meanwhile; "No printers
//   available" with Add a printer… when there is none; a printer whose options have not come yet keeps the choices as they are.
// - On a short screen the groups scroll under the title; the footer stays.
// - A sheet that gets the keyboard late takes keys only after a click in it (the panels' rule, FilePanel.qml).
Window {
    id: sheetItem
    // A rule or frame: one point (apps.borderWidth, ADR-0039 D5) in whole device pixels, 1 px at 1.25 where 1 pt drew a soft
    // 1.25 px (UI audit 2026-11-05 U37); 1 px at 1x and 2 px at 2x as before.
    // The window's device pixels per logical pixel, and the app border as whole device pixels (PixelGrid, ADR-0073; the screen's
    // ratio is 2 on a 1.25 output, UI audit of 2026-12-12, C2).
    property real pixelRatio: PixelGrid.ratio(sheetItem, Screen.devicePixelRatio)
    readonly property real hairline: PixelGrid.stroke(Tokens.appsBorderWidth, pixelRatio)

    // Print (apps/portal/src/print.h).
    required property var host
    // FilePanels.qml.
    required property var manager
    required property int requestId
    // Print::toQml.
    required property var request

    // CUPS's printers ([{name, displayName, location, isDefault}]) and the one chosen; listing until the first answer.
    property var printers: []
    property string printer: ""
    property bool listing: true
    property bool listFailed: false
    // What the chosen printer supports (print::toQml(Capabilities)); `known` false until it says.
    property var capabilities: ({
            known: false,
            media: [],
            twoSided: false,
            color: false,
            maxCopies: 999
        })
    property bool reading: false
    // The sheet's choices (print::toQml(Choices)).
    property var choices: sheetItem.request.choices
    property bool answered: false
    // Save as PDF's Save panel is up: the sheet steps aside meanwhile.
    property bool saving: false
    property bool keysHeld: false
    property real shownAt: 0
    property real pressedAt: 0
    property bool everActive: false
    property bool testAnswered: false

    // A document sent first: its pages (-1 while it is read, 0 when they cannot be drawn), the one shown and its image.
    readonly property bool document: sheetItem.request.document === true
    property int pages: -1
    property int page: 0
    property string pageSource: ""
    // A page asked and not drawn yet.
    property bool pageDrawing: false
    // The printer's own options (print::toQml(Capabilities).options): those of the paper (print::toQml's section "quality") and
    // those of the output (section "printer"), each group showing only the ones the printer reports.
    readonly property var optionList: sheetItem.capabilities.options ? sheetItem.capabilities.options : []
    readonly property var paperOptions: sheetItem.optionList.filter(o => o.section === "quality")
    readonly property var outputOptions: sheetItem.optionList.filter(o => o.section === "printer")

    // ADR-0015: the sheet draws its own frame, as the panels do (gf-client-chrome-panel).
    property string gfChromeRole: "file-panel"

    // A group of the sheet's rows, the form of Settings' groups (apps/settings/qml/SettingsGroup.qml): its caption, the one
    // section header (SectionHeader), on the Mist (none for the first group, whose one row names it), then its rows on the
    // group fill (radius.group), Increase Contrast outlining it. The host hides a group none of whose rows is shown
    // (`visible`), and each row (`visible`); a row's height never reads its visibility.
    component PrintGroup: Column {
        id: group

        property string caption: ""
        default property alias rows: rowList.data

        width: parent ? parent.width : 0
        Accessible.role: Accessible.Grouping
        Accessible.name: group.caption

        // Grassfield.Ui's one section header (docs/design-system.md section 12.21), at the rows' inset, on the Mist itself:
        // the material's text colour (its default). Its own gap to the group stands in for the column's spacing.
        SectionHeader {
            objectName: "printGroupHeader"
            width: group.width
            visible: group.caption !== ""
            inset: Tokens.filesPrintRowInset
            text: group.caption
        }

        Item {
            width: group.width
            height: rowList.implicitHeight

            Rectangle {
                anchors.fill: parent
                radius: Tokens.radiusGroup
                color: Appearance.colors.groupFill
                border.width: Appearance.increaseContrast ? Tokens.controlBorderWidth : 0
                border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
            }

            Column {
                id: rowList
                width: parent.width
            }
        }
    }

    // One row of a PrintGroup: its title (and a line under it) at the leading edge, its control at the trailing edge, a
    // hairline above every row but the first one shown.
    component PrintRow: Item {
        id: row

        property string title: ""
        property string subtitle: ""
        default property alias control: slot.data

        width: parent ? parent.width : 0
        implicitHeight: Math.max(Tokens.filesPrintRowHeight, labels.implicitHeight + 2 * Tokens.spacingSm, slot.implicitHeight + 2 * Tokens.spacingXs)
        Accessible.role: Accessible.Grouping
        Accessible.name: row.title

        Rectangle {
            visible: !row.Positioner.isFirstItem
            x: Tokens.filesPrintRowInset
            width: parent.width - 2 * Tokens.filesPrintRowInset
            height: sheetItem.hairline
            color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
        }

        Column {
            id: labels
            anchors.left: parent.left
            anchors.leftMargin: Tokens.filesPrintRowInset
            anchors.right: slot.left
            anchors.rightMargin: Tokens.spacingLg
            anchors.verticalCenter: parent.verticalCenter

            Text {
                width: parent.width
                textFormat: Text.PlainText
                text: row.title
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyBodyLineHeight
                color: Appearance.colors.text
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyBodySize
            }

            Text {
                width: parent.width
                visible: row.subtitle !== ""
                textFormat: Text.PlainText
                text: row.subtitle
                wrapMode: Text.Wrap
                lineHeightMode: Text.FixedHeight
                lineHeight: Tokens.typographyCaptionLineHeight
                color: Appearance.windowSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
            }
        }

        Row {
            id: slot
            anchors.right: parent.right
            anchors.rightMargin: Tokens.filesPrintRowInset
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.spacingSm
        }
    }

    readonly property bool rangesValid: sheetItem.choices.pages !== "ranges" || sheetItem.host.tidyRanges(String(sheetItem.choices.ranges)) !== ""
    // A document sent first is printed, saved or opened once it is kept, whatever its preview does (documentRead).
    property bool documentKept: false
    readonly property bool documentRead: !sheetItem.document || sheetItem.documentKept
    // The user chose a paper: the document's own (documentPaper) no longer replaces it.
    property bool paperPicked: false
    // Not while the printer's options are read: Return would print with none of them (review of step 6a, MINOR 4).
    readonly property bool canPrint: !sheetItem.answered && sheetItem.printer !== "" && !sheetItem.reading && sheetItem.rangesValid && sheetItem.documentRead
    // Save as PDF… and Open in Viewer: what to do with the document instead of printing it.
    readonly property bool canKeep: !sheetItem.answered && !sheetItem.saving && sheetItem.request.canSavePdf === true && sheetItem.rangesValid && sheetItem.documentRead
    readonly property string acceptText: sheetItem.request.acceptLabel ? String(sheetItem.request.acceptLabel) : qsTr("Print")

    title: sheetItem.request.title ? String(sheetItem.request.title) : qsTr("Print")
    // The Mist draws the sheet (below); the window itself is clear, so that the compositor's blur shows through it.
    color: "transparent"
    modality: sheetItem.request.modal && sheetItem.request.parented ? Qt.WindowModal : Qt.NonModal
    // The groups' column, wider when the footer's buttons need it (French runs about 30 % longer, R-8.5).
    readonly property real formWidth: Math.max(Tokens.filesPrintSheetWidth, footerButtons.implicitWidth + 2 * Tokens.panelSheetPadding)
    // The whole sheet's natural height, and the height it takes: never past its screen less files.printScreenRoom (the groups
    // scroll then).
    readonly property real naturalHeight: Math.max(form.implicitHeight + 2 * Tokens.panelSheetPadding, preview.implicitHeight) + footer.height
    readonly property real contentHeight: Math.min(sheetItem.naturalHeight, Math.max(preview.implicitHeight + footer.height, Screen.height - Tokens.filesPrintScreenRoom))
    readonly property real contentWidth: sheetItem.formWidth + preview.width
    width: sheetItem.contentWidth
    height: sheetItem.contentHeight
    minimumWidth: sheetItem.contentWidth
    maximumWidth: sheetItem.contentWidth
    minimumHeight: sheetItem.contentHeight
    maximumHeight: sheetItem.contentHeight

    function setChoice(key: string, value: var): void {
        const next = Object.assign({}, sheetItem.choices);
        next[key] = value;
        sheetItem.choices = next;
    }

    function choosePrinter(name: string): void {
        if (name === "__add") {
            sheetItem.host.addPrinter();
            return;
        }
        if (name === "" || name === sheetItem.printer)
            return;
        sheetItem.printer = name;
        sheetItem.reading = true;
        sheetItem.host.choosePrinter(sheetItem.requestId, name, Object.assign({}, sheetItem.choices, {
            printer: name
        }));
    }

    function setOption(name: string, value: string): void {
        const next = Object.assign({}, sheetItem.choices);
        next.options = Object.assign({}, sheetItem.choices.options || {});
        next.options[name] = value;
        sheetItem.choices = next;
    }

    // "Same settings as last time" on ("last") or off ("default", the printer's own): grassfield-portal applies it (the printer's
    // options are needed) and answers with the choices (printerChosen).
    function choosePreset(preset: string): void {
        if (preset === String(sheetItem.choices.preset))
            return;
        sheetItem.setChoice("preset", preset);
        sheetItem.host.choosePreset(sheetItem.requestId, preset, sheetItem.choices);
    }

    // The name of a printer's option, its row's title and its control's accessible name.
    function optionTitle(name: string): string {
        switch (name) {
        case "media-source":
            return qsTr("Paper source");
        case "media-type":
            return qsTr("Paper type");
        case "print-quality":
            return qsTr("Quality");
        case "output-bin":
            return qsTr("Output tray");
        case "finishings":
            return qsTr("Finishing");
        }
        return name;
    }
    // A value's name: the printer's (CUPS's), except the standard ones CUPS leaves as numbers (IPP's print-quality and
    // finishings enums), named here in the UI language by their keyword; another keyword keeps CUPS's name, or the keyword in
    // words (the security review of step 6b, NIT).
    // Our own words for the usual papers, trays and bins (the keywords of PWG 5100.3, 5100.13 and RFC 8011); CUPS gives them in English,
    // some as one word. Its text stays for what only the printer names.
    readonly property var paperTypes: ({
        "auto": qsTr("Automatic"), "stationery": qsTr("Plain paper"), "stationery-lightweight": qsTr("Thin paper"), "stationery-heavyweight": qsTr("Thick paper"),
        "stationery-recycled": qsTr("Recycled paper"), "stationery-coated": qsTr("Coated paper"), "stationery-inkjet": qsTr("Inkjet paper"),
        "stationery-letterhead": qsTr("Letterhead"), "stationery-preprinted": qsTr("Preprinted paper"), "stationery-prepunched": qsTr("Punched paper"),
        "stationery-colored": qsTr("Coloured paper"), "stationery-bond": qsTr("Bond paper"), "bond": qsTr("Bond paper"), "cardstock": qsTr("Card"),
        "photographic": qsTr("Photo paper"), "photographic-glossy": qsTr("Glossy photo paper"), "photographic-high-gloss": qsTr("High-gloss photo paper"),
        "photographic-semi-gloss": qsTr("Semi-gloss photo paper"), "photographic-satin": qsTr("Satin photo paper"), "photographic-matte": qsTr("Matte photo paper"),
        "envelope": qsTr("Envelope"), "labels": qsTr("Labels"), "transparency": qsTr("Transparency"), "disc": qsTr("CD or DVD"), "other": qsTr("Other")
    })
    readonly property var paperSources: ({
        "auto": qsTr("Automatic"), "main": qsTr("Main tray"), "alternate": qsTr("Other tray"), "manual": qsTr("Manual feed"), "by-pass-tray": qsTr("Multipurpose tray"),
        "top": qsTr("Top tray"), "middle": qsTr("Middle tray"), "bottom": qsTr("Bottom tray"), "left": qsTr("Left tray"), "right": qsTr("Right tray"),
        "side": qsTr("Side tray"), "rear": qsTr("Rear tray"), "center": qsTr("Middle tray"), "envelope": qsTr("Envelope tray"), "photo": qsTr("Photo tray"),
        "large-capacity": qsTr("Large tray"), "disc": qsTr("Disc tray"), "main-roll": qsTr("Main roll"), "alternate-roll": qsTr("Other roll")
    })
    readonly property var outputBins: ({
        "auto": qsTr("Automatic"), "face-down": qsTr("Printed side down"), "face-up": qsTr("Printed side up"), "top": qsTr("Top"), "middle": qsTr("Middle"),
        "center": qsTr("Middle"), "bottom": qsTr("Bottom"), "left": qsTr("Left"), "right": qsTr("Right"), "side": qsTr("Side"), "rear": qsTr("Rear"),
        "large-capacity": qsTr("Large tray")
    })

    function valueLabel(name: string, value: string, label: string, keyword: string): string {
        const known = name === "media-type" ? sheetItem.paperTypes : name === "media-source" ? sheetItem.paperSources : name === "output-bin" ? sheetItem.outputBins : null;
        if (known !== null) {
            const numbered = /^(tray|roll)-([0-9]{1,2})$/.exec(keyword);
            return numbered ? (numbered[1] === "tray" ? qsTr("Tray %1") : qsTr("Roll %1")).arg(numbered[2]) : known[keyword] ?? label;
        }
        if (name === "print-quality") {
            if (value === "3")
                return qsTr("Draft");
            if (value === "4")
                return qsTr("Normal");
            if (value === "5")
                return qsTr("Best");
        }
        if (name === "finishings") {
            switch (keyword) {
            case "none":
                return qsTr("None");
            case "staple":
                return qsTr("Staple");
            case "punch":
                return qsTr("Punch");
            case "fold":
                return qsTr("Fold");
            case "bind":
                return qsTr("Bind");
            case "saddle-stitch":
                return qsTr("Saddle Stitch");
            case "staple-top-left":
                return qsTr("Staple Top Left");
            case "staple-bottom-left":
                return qsTr("Staple Bottom Left");
            case "staple-top-right":
                return qsTr("Staple Top Right");
            case "staple-bottom-right":
                return qsTr("Staple Bottom Right");
            case "staple-dual-left":
                return qsTr("Two Staples Left");
            case "staple-dual-top":
                return qsTr("Two Staples Top");
            case "punch-dual-left":
                return qsTr("Two Holes Left");
            case "punch-dual-top":
                return qsTr("Two Holes Top");
            }
            if (value === "3")
                return qsTr("None");
        }
        return label;
    }

    // The preview of a document sent first: the page shown, drawn for the page area's pixels.
    function requestPage(): void {
        if (!sheetItem.document || sheetItem.pages <= 0)
            return;
        const ratio = sheetItem.pixelRatio;
        sheetItem.host.renderPage(sheetItem.requestId, sheetItem.page, PixelGrid.devicePixels(pageArea.width, ratio), PixelGrid.devicePixels(pageArea.height, ratio));
    }

    function turnPage(step: int): void {
        const next = Math.max(0, Math.min(sheetItem.pages - 1, sheetItem.page + step));
        if (next === sheetItem.page)
            return;
        sheetItem.page = next;
        // The page before goes at once (never under the new number): "Preparing preview…" until this one is drawn.
        sheetItem.pageSource = "";
        sheetItem.pageDrawing = true;
        sheetItem.requestPage();
    }

    function pressPrint(): void {
        if (!sheetItem.canPrint || sheetItem.keysHeld)
            return;
        const given = Object.assign({}, sheetItem.choices, {
            printer: sheetItem.printer,
            outputUri: "",
            preview: false
        });
        if (given.pages === "ranges")
            given.ranges = sheetItem.host.tidyRanges(String(given.ranges));
        sheetItem.answered = sheetItem.host.answer(sheetItem.requestId, 0, given);
    }

    function cancel(): void {
        if (sheetItem.answered)
            return;
        sheetItem.answered = true;
        sheetItem.host.answer(sheetItem.requestId, 1, {});
    }

    // Open in Viewer: the document goes to Grassfield's Viewer (a private copy), not to a printer (the answer's `preview`).
    function openInViewer(): void {
        if (!sheetItem.canKeep)
            return;
        const given = Object.assign({}, sheetItem.choices, {
            printer: "",
            outputUri: "",
            preview: true
        });
        if (given.pages === "ranges")
            given.ranges = sheetItem.host.tidyRanges(String(given.ranges));
        sheetItem.answered = sheetItem.host.answer(sheetItem.requestId, 0, given);
    }

    function savePdf(): void {
        if (!sheetItem.canKeep)
            return;
        sheetItem.saving = true;
        sheetItem.visible = false;
        const name = sheetItem.request.outputBasename ? String(sheetItem.request.outputBasename) : qsTr("Untitled");
        sheetItem.host.savePdf(sheetItem.requestId, name, qsTr("Save as PDF"));
    }

    Connections {
        target: sheetItem.host
        function onPrintersListed(id: int, printers: var, current: string, ok: bool): void {
            if (id !== sheetItem.requestId)
                return;
            sheetItem.printers = printers;
            sheetItem.listing = false;
            sheetItem.listFailed = !ok;
            if (current !== "" && current !== sheetItem.printer) {
                sheetItem.printer = current;
                sheetItem.reading = true;
            }
            if (current === "")
                sheetItem.printer = "";
        }
        function onPrinterChosen(id: int, printer: string, capabilities: var, choices: var): void {
            if (id !== sheetItem.requestId || printer !== sheetItem.printer)
                return;
            sheetItem.capabilities = capabilities;
            sheetItem.choices = choices;
            sheetItem.reading = false;
            sheetItem.testPrint();
        }
        function onPdfChosen(id: int, uri: string): void {
            if (id !== sheetItem.requestId || sheetItem.answered)
                return;
            sheetItem.saving = false;
            const given = Object.assign({}, sheetItem.choices, {
                printer: "",
                outputUri: uri,
                preview: false
            });
            if (given.pages === "ranges")
                given.ranges = sheetItem.host.tidyRanges(String(given.ranges));
            sheetItem.answered = sheetItem.host.answer(sheetItem.requestId, 0, given);
            if (!sheetItem.answered)
                sheetItem.host.reshow(sheetItem.requestId);
        }
        function onDocumentRead(id: int): void {
            if (id === sheetItem.requestId)
                sheetItem.documentKept = true;
        }
        function onDocumentPaper(id: int, media: var): void {
            if (id === sheetItem.requestId && !sheetItem.paperPicked)
                sheetItem.setChoice("media", media);
        }
        function onDocumentReady(id: int, pages: int): void {
            if (id !== sheetItem.requestId)
                return;
            sheetItem.pages = pages;
            sheetItem.page = 0;
            sheetItem.pageDrawing = pages > 0;
            sheetItem.requestPage();
            sheetItem.testPrint();
        }
        function onPageRendered(id: int, page: int, source: string): void {
            if (id !== sheetItem.requestId || page !== sheetItem.page)
                return;
            sheetItem.pageSource = source;
            sheetItem.pageDrawing = false;
        }
        function onPdfCancelled(id: int): void {
            if (id !== sheetItem.requestId)
                return;
            // Cancel in the Save panel: back to the print sheet, the choices made kept.
            sheetItem.saving = false;
            // Shown again under the application's id, as it first was (Print's reshow).
            sheetItem.host.reshow(sheetItem.requestId);
            sheetItem.requestActivate();
        }
    }

    // Dev plumbing (GRASSFIELD_PORTAL_TEST_ANSWER): "accept" prints on the chosen printer once its options are read, "cancel"
    // cancels once the sheet has drawn.
    function testPrint(): void {
        // A document sent first: once its pages are counted too (the integration test checks the backend's child did it).
        if (sheetItem.manager.testAnswer !== "accept" || sheetItem.testAnswered || !sheetItem.canPrint || (sheetItem.document && sheetItem.pages < 0))
            return;
        sheetItem.testAnswered = true;
        Qt.callLater(sheetItem.pressPrint);
    }

    onFrameSwapped: {
        if (sheetItem.shownAt === 0)
            sheetItem.shownAt = Date.now();
        if (sheetItem.manager.testAnswer === "cancel" && !sheetItem.testAnswered) {
            sheetItem.testAnswered = true;
            Qt.callLater(sheetItem.cancel);
        }
    }

    onActiveChanged: {
        if (!sheetItem.active || sheetItem.everActive)
            return;
        sheetItem.everActive = true;
        // Late (shown a while ago, behind the lock or another window) and no click in it just now: keys wait for a click.
        const now = Date.now();
        const late = sheetItem.shownAt > 0 && now - sheetItem.shownAt > Tokens.filesPanelLateFocusMs;
        const clicked = sheetItem.pressedAt > 0 && now - sheetItem.pressedAt <= Tokens.filesPanelLateFocusMs;
        if (late && !clicked)
            sheetItem.keysHeld = true;
        else
            home.forceActiveFocus();
    }

    // Closed by the compositor (no answer yet): Cancel.
    onClosing: sheetItem.cancel()

    // The sheet's surface: Highland Mist of the panel class (docs/design-system.md sections 4.3 and 12.10), at the sheet's radius
    // (the window's own corner, R-4.5.1), at the session's transparency: this process's own windows are opaque (FilesAppearance), and the
    // sheet was with them, over a blur nobody saw (VQ-081). The compositor draws the window's shadow, so the material draws none of its own.
    Material {
        id: surface
        anchors.fill: parent
        transparency: {
            const t = sheetItem.manager.app?.mistTransparency ?? -1;
            return t < 0 ? Tokens.materialDefaultTransparency : t;
        }
        mistClass: "panel"
        radius: Tokens.radiusSheet
        shadowEnabled: false
    }

    Item {
        id: home
        anchors.fill: parent
        focus: true
        // The sheet is a dialog named by its title (docs/specs/system-dialogs.md, common rule 4).
        Accessible.role: Accessible.Dialog
        Accessible.name: sheetItem.title

        // Return on a switch or a box of the sheet is Print's too (ActivationKeys.handReturn).
        function handleKey(key: int, autoRepeat: bool): bool {
            if (key !== Qt.Key_Return && key !== Qt.Key_Enter)
                return false;
            if (!sheetItem.keysHeld && !autoRepeat)
                sheetItem.pressPrint();
            return true;
        }

        Keys.onPressed: event => {
            if (sheetItem.keysHeld) {
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Escape) {
                sheetItem.cancel();
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                sheetItem.pressPrint();
                event.accepted = true;
            } else if (sheetItem.document && (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp)) {
                sheetItem.turnPage(event.key === Qt.Key_PageDown ? 1 : -1);
                event.accepted = true;
            }
        }

        // The document's preview, on the left (a document sent first only), with its page arrows under it.
        Item {
            id: preview
            visible: sheetItem.document
            width: sheetItem.document ? Tokens.filesPrintPreviewWidth : 0
            height: parent.height - footer.height
            implicitHeight: sheetItem.document ? 2 * Tokens.panelSheetPadding + pageArea.height + Tokens.spacingMd + pageNav.height : 0

            Item {
                id: pageArea
                anchors.top: parent.top
                anchors.topMargin: Tokens.panelSheetPadding
                anchors.horizontalCenter: parent.horizontalCenter
                width: Tokens.filesPrintPreviewWidth - 2 * Tokens.panelSheetPadding
                height: Tokens.filesPrintPreviewHeight

                Image {
                    id: pageImage
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectFit
                    source: sheetItem.pageSource
                    cache: false
                    smooth: true
                    visible: sheetItem.pageSource !== ""
                    Accessible.role: Accessible.Graphic
                    Accessible.name: qsTr("Page %1 of %2").arg(sheetItem.page + 1).arg(sheetItem.pages)
                }

                // The sheet of paper's edge.
                Rectangle {
                    visible: pageImage.visible && pageImage.status === Image.Ready
                    anchors.centerIn: parent
                    width: pageImage.paintedWidth
                    height: pageImage.paintedHeight
                    color: "transparent"
                    border.width: sheetItem.hairline
                    border.color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
                }

                // While the page is made, and when it cannot be drawn (docs/design-system.md section 12.20).
                StateMessage {
                    anchors.fill: parent
                    visible: !pageImage.visible
                    busy: sheetItem.pages < 0 || sheetItem.pageDrawing
                    text: sheetItem.pages < 0 || sheetItem.pageDrawing ? qsTr("Preparing preview…") : qsTr("No preview")
                    color: Appearance.colors.textSecondary
                }
            }

            // The page arrows: the toolbar's back and forward in one group (docs/design-system.md section 12.9), then "n of N".
            Row {
                id: pageNav
                anchors.top: pageArea.bottom
                anchors.topMargin: Tokens.spacingMd
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Tokens.spacingSm
                visible: sheetItem.pages > 0

                ToolbarGroup {
                    dividers: true
                    Accessible.role: Accessible.Grouping
                    Accessible.name: qsTr("Pages")

                    ToolButton {
                        capsule: true
                        navigation: "back"
                        accessibleName: qsTr("Previous Page")
                        enabled: sheetItem.page > 0
                        onClicked: sheetItem.turnPage(-1)
                    }
                    ToolButton {
                        capsule: true
                        navigation: "forward"
                        accessibleName: qsTr("Next Page")
                        enabled: sheetItem.page < sheetItem.pages - 1
                        onClicked: sheetItem.turnPage(1)
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: qsTr("%1 of %2").arg(sheetItem.page + 1).arg(sheetItem.pages)
                    color: Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.typographyBodySize
                }
            }
        }

        // The title and the groups, scrolling under the footer on a short screen.
        Flickable {
            id: scroller
            x: preview.width
            width: sheetItem.formWidth
            height: parent.height - footer.height
            contentWidth: width
            contentHeight: form.implicitHeight + 2 * Tokens.panelSheetPadding
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            interactive: scroller.contentHeight > scroller.height

            ScrollBar.vertical: ScrollBar {}

            FocusInView {
                view: scroller
                margin: Tokens.panelSheetPadding
            }

            Column {
                id: form
                x: Tokens.panelSheetPadding
                y: Tokens.panelSheetPadding
                width: sheetItem.formWidth - 2 * Tokens.panelSheetPadding
                spacing: Tokens.spacingLg
                enabled: !sheetItem.keysHeld

                // The sheet's title in the window title style (15/600; a heading role is never used on a sheet).
                ElidedText {
                    width: parent.width
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    text: sheetItem.title
                    color: Appearance.colors.text
                    font.family: Appearance.fontFamily
                    font.pixelSize: Tokens.windowTitleSize
                    font.weight: Tokens.typographyTitleWeight
                    Accessible.role: Accessible.Heading
                    Accessible.name: sheetItem.title
                }

                // The printer: its row names the group (no caption over one row that says the same word).
                PrintGroup {
                    Accessible.name: qsTr("Printer")

                    PrintRow {
                        title: qsTr("Printer")

                        // While the printers are looked for, and while the chosen one's options are read.
                        Spinner {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: sheetItem.listing || sheetItem.reading
                        }

                        ComboBox {
                            id: printerBox
                            width: Tokens.filesPrintFieldWidth
                            accessibleName: qsTr("Printer")
                            value: sheetItem.printer
                            model: {
                                const items = [];
                                if (sheetItem.listing)
                                    items.push({id: "", text: qsTr("Looking for printers…")});
                                else if (sheetItem.printers.length === 0)
                                    items.push({id: "", text: sheetItem.listFailed ? qsTr("Printers aren’t responding") : qsTr("No printers available")});
                                for (let i = 0; i < sheetItem.printers.length; i++)
                                    items.push({id: String(sheetItem.printers[i].name), text: DisplayName.text(String(sheetItem.printers[i].displayName))});
                                items.push({id: "__add", text: qsTr("Add a printer…")});
                                return items;
                            }
                            onPicked: id => sheetItem.choosePrinter(id)
                        }
                    }

                    // grassfield-portal's Last Used Settings, once something was printed: on, the last print's two sides, colour,
                    // collation and printer options; off, the printer's own defaults.
                    PrintRow {
                        visible: sheetItem.request.hasLastUsed === true
                        title: qsTr("Same settings as last time")
                        subtitle: qsTr("Both sides, colour and the printer’s options of your last print.")

                        Toggle {
                            accessibleName: qsTr("Same settings as last time")
                            checked: String(sheetItem.choices.preset || "default") === "last"
                            enabled: sheetItem.printer !== ""
                            onToggled: checked => sheetItem.choosePreset(checked ? "last" : "default")
                        }
                    }
                }

                PrintGroup {
                    caption: qsTr("Copies and pages")

                    PrintRow {
                        title: qsTr("Copies")

                        SpinBox {
                            id: copiesBox
                            accessibleName: qsTr("Copies")
                            from: 1
                            to: Math.max(1, Number(sheetItem.capabilities.maxCopies) || 1)
                            enabled: sheetItem.printer !== ""
                            onValueModified: sheetItem.setChoice("copies", copiesBox.value)
                            // A Binding, not a plain one: a value the user stepped to would break that (the printer's limit comes later).
                            Binding on value {
                                value: Number(sheetItem.choices.copies) || 1
                            }
                        }
                    }

                    PrintRow {
                        title: qsTr("Pages")

                        ComboBox {
                            id: pagesBox
                            width: Tokens.filesPrintFieldWidth
                            accessibleName: qsTr("Pages")
                            value: String(sheetItem.choices.pages)
                            model: {
                                const items = [{id: "all", text: qsTr("All pages")}];
                                if (sheetItem.request.hasCurrentPage)
                                    items.push({id: "current", text: qsTr("Current page")});
                                if (sheetItem.request.hasSelection)
                                    items.push({id: "selection", text: qsTr("Selection")});
                                items.push({id: "ranges", text: qsTr("Some pages")});
                                return items;
                            }
                            onPicked: id => {
                                sheetItem.setChoice("pages", id);
                                // The field that has just come: the numbers are typed at once (the menu gives the keyboard back first).
                                if (id === "ranges")
                                    Qt.callLater(rangesField.forceActiveFocus);
                            }
                        }
                    }

                    // Some pages: their numbers, typed; Print waits until they read.
                    PrintRow {
                        visible: sheetItem.choices.pages === "ranges"
                        title: qsTr("Page numbers")
                        subtitle: sheetItem.rangesValid ? "" : qsTr("Type the pages to print, for example 1-3, 5.")

                        TextField {
                            id: rangesField
                            width: Tokens.filesPrintFieldWidth
                            accessibleName: qsTr("Pages to print, for example 1-3, 5")
                            placeholderText: qsTr("1-3, 5")
                            text: String(sheetItem.choices.ranges)
                            onTextEdited: sheetItem.setChoice("ranges", rangesField.text)
                        }
                    }
                }

                PrintGroup {
                    caption: qsTr("Layout")
                    visible: !sheetItem.document || sheetItem.capabilities.twoSided === true || sheetItem.capabilities.color === true

                    // A document sent first is laid out already: no Orientation or Scale.
                    PrintRow {
                        visible: !sheetItem.document
                        title: qsTr("Orientation")

                        SegmentedControl {
                            accessibleName: qsTr("Orientation")
                            value: String(sheetItem.choices.orientation)
                            model: [{id: "portrait", text: qsTr("Portrait")}, {id: "landscape", text: qsTr("Landscape")}]
                            onPicked: id => sheetItem.setChoice("orientation", id)
                        }
                    }

                    PrintRow {
                        visible: !sheetItem.document
                        title: qsTr("Scale")

                        SpinBox {
                            id: scaleBox
                            accessibleName: qsTr("Scale, in per cent")
                            from: 1
                            to: 1000
                            onValueModified: sheetItem.setChoice("scale", scaleBox.value)
                            Binding on value {
                                value: Number(sheetItem.choices.scale) || 100
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            textFormat: Text.PlainText
                            text: qsTr("%")
                            color: Appearance.colors.text
                            font.family: Appearance.fontFamily
                            font.pixelSize: Tokens.typographyBodySize
                        }
                    }

                    PrintRow {
                        visible: sheetItem.capabilities.twoSided === true
                        title: qsTr("Both sides")

                        ComboBox {
                            width: Tokens.filesPrintFieldWidth
                            accessibleName: qsTr("Both sides")
                            value: String(sheetItem.choices.duplex)
                            model: [{id: "simplex", text: qsTr("Off")}, {id: "horizontal", text: qsTr("Flip on the long edge")}, {id: "vertical", text: qsTr("Flip on the short edge")}]
                            onPicked: id => sheetItem.setChoice("duplex", id)
                        }
                    }

                    PrintRow {
                        visible: sheetItem.capabilities.color === true
                        title: qsTr("Colour")

                        SegmentedControl {
                            accessibleName: qsTr("Colour")
                            value: sheetItem.choices.color ? "color" : "mono"
                            model: [{id: "color", text: qsTr("Colour")}, {id: "mono", text: qsTr("Black and white")}]
                            onPicked: id => sheetItem.setChoice("color", id === "color")
                        }
                    }
                }

                PrintGroup {
                    caption: qsTr("Paper")

                    PrintRow {
                        title: qsTr("Paper size")

                        ComboBox {
                            width: Tokens.filesPrintFieldWidth
                            accessibleName: qsTr("Paper size")
                            value: String(sheetItem.choices.media.name)
                            model: {
                                const media = sheetItem.capabilities.known && sheetItem.capabilities.media.length > 0 ? sheetItem.capabilities.media : [sheetItem.choices.media];
                                return media.map(m => ({id: String(m.name), text: String(m.displayName)}));
                            }
                            onPicked: id => {
                                const media = sheetItem.capabilities.media || [];
                                for (let i = 0; i < media.length; i++) {
                                    if (media[i].name === id) {
                                        sheetItem.paperPicked = true;
                                        sheetItem.setChoice("media", media[i]);
                                    }
                                }
                            }
                        }
                    }

                    Repeater {
                        model: sheetItem.paperOptions
                        delegate: optionRow
                    }
                }

                PrintGroup {
                    caption: qsTr("Output")
                    visible: sheetItem.outputOptions.length > 0

                    Repeater {
                        model: sheetItem.outputOptions
                        delegate: optionRow
                    }
                }
            }
        }

        // A printer's own option: its row, its values with their names (valueLabel), the printer's default until one is chosen.
        Component {
            id: optionRow

            PrintRow {
                id: option

                required property var modelData

                title: sheetItem.optionTitle(String(option.modelData.name)) // raw-name-ok: a print option keyword, never a file name

                ComboBox {
                    width: Tokens.filesPrintFieldWidth
                    accessibleName: sheetItem.optionTitle(String(option.modelData.name)) // raw-name-ok: same
                    value: {
                        const chosen = (sheetItem.choices.options || {})[option.modelData.name];
                        return String(chosen !== undefined ? chosen : option.modelData.defaultValue);
                    }
                    model: option.modelData.values.map(v => ({
                                id: String(v.value),
                                text: sheetItem.valueLabel(String(option.modelData.name), String(v.value), String(v.label), // raw-name-ok: same
                                                       String(v.keyword || ""))
                            }))
                    onPicked: id => sheetItem.setOption(String(option.modelData.name), id)
                }
            }
        }

        Item {
            id: footer
            anchors.bottom: parent.bottom
            width: parent.width
            height: Tokens.panelSheetFooterHeight

            Rectangle {
                width: parent.width
                height: sheetItem.hairline
                color: Appearance.withAlpha(Appearance.colors.separator, Appearance.separatorOpacity)
            }

            // What to do with the document instead of printing it: open it in the Viewer (here) or save it (beside Cancel).
            Button {
                id: viewerButton
                anchors.left: parent.left
                anchors.leftMargin: Tokens.panelSheetPadding
                anchors.verticalCenter: parent.verticalCenter
                visible: sheetItem.request.canSavePdf === true && !sheetItem.keysHeld
                enabled: sheetItem.canKeep
                text: qsTr("Open in Viewer")
                onClicked: sheetItem.openInViewer()
            }

            // In the place of the two buttons that keep the document, never under them (VQ-080).
            Text {
                objectName: "keysHint"
                anchors.left: parent.left
                anchors.leftMargin: Tokens.panelSheetPadding
                anchors.right: trailingButtons.left
                anchors.rightMargin: Tokens.spacingLg
                anchors.verticalCenter: parent.verticalCenter
                visible: sheetItem.keysHeld
                textFormat: Text.PlainText
                text: qsTr("Click the panel to use the keyboard in it.")
                wrapMode: Text.Wrap
                color: Appearance.colors.textSecondary
                font.family: Appearance.fontFamily
                font.pixelSize: Tokens.typographyCaptionSize
            }

            Row {
                id: trailingButtons
                anchors.right: parent.right
                anchors.rightMargin: Tokens.panelSheetPadding
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.spacingSm

                Button {
                    id: savePdfButton
                    visible: sheetItem.request.canSavePdf === true && !sheetItem.keysHeld
                    enabled: sheetItem.canKeep
                    text: qsTr("Save as PDF…")
                    onClicked: sheetItem.savePdf()
                }

                Button {
                    id: cancelButton
                    text: qsTr("Cancel")
                    onClicked: sheetItem.cancel()
                }

                Button {
                    id: printButton
                    text: sheetItem.acceptText
                    primary: true
                    enabled: sheetItem.canPrint
                    onClicked: sheetItem.pressPrint()
                }
            }

            // The width the footer's buttons need side by side, with a large gap between the two ends. Those that wait for a click count: the
            // sheet does not change its width when they come.
            Item {
                id: footerButtons
                visible: false
                implicitWidth: (sheetItem.request.canSavePdf === true ? viewerButton.implicitWidth + Tokens.spacingXxl + savePdfButton.implicitWidth + Tokens.spacingSm : 0)
                    + cancelButton.implicitWidth + Tokens.spacingSm + printButton.implicitWidth
            }
        }
    }

    // The keys wait for a click (keysHeld): the first press anywhere ends the hold and goes on to what is under it. Every press
    // is noted on its way (pressedAt).
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: mouse => {
            sheetItem.pressedAt = Date.now();
            if (sheetItem.keysHeld) {
                sheetItem.keysHeld = false;
                home.forceActiveFocus();
            }
            mouse.accepted = false;
        }
    }
}
