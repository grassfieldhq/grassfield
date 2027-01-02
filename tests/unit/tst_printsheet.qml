pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Grassfield.Ui
import "../../apps/files/qml"

// grassfield-portal's print sheet (apps/files/qml/PrintSheet.qml; ADR-0035 D-7, steps 6a and 6b; docs/specs/system-dialogs.md
// section 7, PR1-PR6; owner decisions Q-32 and Q-35, UI audit 2026-12-09 section 10.4) on a stand-in for Print
// (apps/portal/src/print.h): Grassfield's own form (the Mist of the panel class, the title in the window title style, grouped
// rows, no right-aligned label form, no "PDF" pull-down), looking for printers with the Spinner, the default one and its options,
// another printer, the pages typed in their own row, Print with Return and Cancel with Esc, no printer with Add a printer…, Save
// as PDF… (through the Save panel and back) and Open in Viewer as plain buttons, what the application cannot do left out; step
// 6b: Same settings as last time, the printer's own options as rows of the Paper and Output groups, and a document sent first
// with its preview and its page arrows.
TestCase {
    id: test
    name: "PrintSheet"
    when: windowShown
    visible: true
    width: 400
    height: 300

    Component {
        id: choice
        ComboBox {}
    }

    // Print as the sheet uses it: it records the calls and answers what the test makes it say.
    QtObject {
        id: fakeHost

        property var answers: []
        property var chosen: []
        property var saves: []
        property var reshown: []
        property var presets: []
        property var rendered: []
        property int added: 0
        property bool refuse: false

        signal printersListed(int id, var printers, string current, bool ok)
        signal printerChosen(int id, string printer, var capabilities, var choices)
        signal pdfChosen(int id, string uri)
        signal pdfCancelled(int id)
        signal documentRead(int id)
        signal documentReady(int id, int pages)
        signal documentPaper(int id, var media)
        signal pageRendered(int id, int page, string source)
        signal dismissed(int id)
        signal closed(int id)

        function choosePreset(id: int, preset: string, choices: var): void {
            fakeHost.presets = fakeHost.presets.concat([{id: id, preset: preset, choices: choices}]);
        }
        function renderPage(id: int, page: int, width: int, height: int): void {
            fakeHost.rendered = fakeHost.rendered.concat([{id: id, page: page, width: width, height: height}]);
        }

        function choosePrinter(id: int, printer: string, choices: var): void {
            fakeHost.chosen = fakeHost.chosen.concat([{id: id, printer: printer, choices: choices}]);
        }
        // Print::tidyRanges: "1-3, 5" for what reads, "" for what does not (a range that runs backwards, a page 0, text).
        function tidyRanges(text: string): string {
            const parts = String(text).split(",").map(p => p.trim());
            if (parts.length === 0 || parts.some(p => !/^[0-9]+(-[0-9]+)?$/.test(p)))
                return "";
            for (const p of parts) {
                const ends = p.split("-").map(Number);
                if (ends[0] < 1 || (ends.length > 1 && ends[1] < ends[0]))
                    return "";
            }
            return parts.join(", ");
        }
        function answer(id: int, response: int, choices: var): bool {
            if (fakeHost.refuse && response === 0)
                return false;
            fakeHost.answers = fakeHost.answers.concat([{id: id, response: response, choices: choices}]);
            return true;
        }
        function addPrinter(): void {
            fakeHost.added += 1;
        }
        function savePdf(id: int, name: string, title: string): void {
            fakeHost.saves = fakeHost.saves.concat([{id: id, name: name, title: title}]);
        }
        property var windows: ({})
        function present(id: int, window: var): void {
            fakeHost.windows[id] = window;
            window.visible = true;
        }
        function reshow(id: int): void {
            fakeHost.reshown = fakeHost.reshown.concat([id]);
            const window = fakeHost.windows[id];
            if (window)
                window.visible = true;
        }
        function fail(id: int): void {
        }
    }

    QtObject {
        id: fakeManager
        property string testAnswer: ""
        property var app: null
    }

    Component {
        id: sheetComponent
        PrintSheet {}
    }

    readonly property var a4: ({name: "iso_a4_210x297mm", displayName: "A4", widthMm: 210, heightMm: 297, topMm: 3, bottomMm: 3, leftMm: 3, rightMm: 3})
    readonly property var a5: ({name: "iso_a5_148x210mm", displayName: "A5", widthMm: 148, heightMm: 210, topMm: 3, bottomMm: 3, leftMm: 3, rightMm: 3})
    readonly property var officeCaps: ({known: true, media: [test.a4, test.a5], defaultMedia: "iso_a4_210x297mm", twoSided: true, color: true, maxCopies: 50})
    readonly property var monoCaps: ({known: true, media: [test.a4], defaultMedia: "iso_a4_210x297mm", twoSided: false, color: false, maxCopies: 9})
    readonly property var printers: [{name: "Office", displayName: "Office Printer", location: "Hall", isDefault: true},
        {name: "Mono", displayName: "Mono Laser", location: "", isDefault: false}]

    // A printer with options of its own (print::toQml(Capabilities).options): two in Media & Quality, one in Printer Options.
    readonly property var optionCaps: Object.assign({}, test.officeCaps, {
        options: [{name: "media-source", section: "quality", defaultValue: "auto", values: [{value: "auto", label: "Automatic"}, {value: "tray-1", label: "Tray 1"}]},
            {name: "print-quality", section: "quality", defaultValue: "4", values: [{value: "3", label: "3"}, {value: "4", label: "4"}, {value: "5", label: "5"}]},
            {name: "output-bin", section: "printer", defaultValue: "upper", values: [{value: "upper", label: "Upper Bin"}, {value: "lower", label: "Lower Bin"}]},
            {name: "finishings", section: "printer", defaultValue: "3", values: [{value: "3", label: "None", keyword: "none"},
                    {value: "20", label: "Staple Top Left", keyword: "staple-top-left"}, {value: "99", label: "Odd Thing", keyword: "odd-thing"}]}]
    })

    function choices(fields: var): var {
        return Object.assign({printer: "", copies: 1, collate: true, pages: "all", ranges: "", media: test.a4, orientation: "portrait",
                                 scale: 100, duplex: "simplex", color: true, outputUri: "", preview: false, options: {}, preset: "default"}, fields || {});
    }

    function request(fields: var): var {
        return Object.assign({appId: "org.example.Writer", title: "Print", modal: true, parented: false, acceptLabel: "", hasCurrentPage: false,
                                 hasSelection: false, canSavePdf: true, outputBasename: "", choices: test.choices({}), document: false,
                                 hasLastUsed: false}, fields || {});
    }

    function open(fields: var): var {
        fakeHost.answers = [];
        fakeHost.chosen = [];
        fakeHost.saves = [];
        fakeHost.reshown = [];
        fakeHost.presets = [];
        fakeHost.rendered = [];
        fakeHost.added = 0;
        fakeHost.refuse = false;
        // No window under it, as FilePanels.qml makes it (a Window made under an Item would be that item's window's child).
        const sheet = createTemporaryObject(sheetComponent, test, {host: fakeHost, manager: fakeManager, requestId: 7, request: test.request(fields),
                                                transientParent: null});
        verify(sheet !== null, "the sheet");
        fakeHost.present(7, sheet);
        tryVerify(() => sheet.visible, 1000);
        verify(waitForRendering(sheet.contentItem, 2000));
        return sheet;
    }

    // Office listed and chosen, its options read.
    function ready(sheet: var): void {
        fakeHost.printersListed(7, test.printers, "Office", true);
        compare(sheet.printer, "Office");
        verify(sheet.reading, "its options are being read");
        fakeHost.printerChosen(7, "Office", test.officeCaps, test.choices({printer: "Office", copies: 2}));
        verify(!sheet.reading);
    }

    function find(item: var, check: var): var {
        const stack = [item];
        while (stack.length) {
            const it = stack.pop();
            if (check(it))
                return it;
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        return null;
    }

    function control(sheet: var, name: string): var {
        return test.find(sheet.contentItem, it => it.accessibleName === name);
    }

    function button(sheet: var, text: string): var {
        return test.find(sheet.contentItem, it => it.text === text && it.primary !== undefined);
    }

    // The sheet's row (PanelRow) that holds `item`.
    function rowOf(item: var): var {
        for (let p = item; p; p = p.parent) {
            if (p.subtitle !== undefined && p.title !== undefined && p.control !== undefined)
                return p;
        }
        return null;
    }

    // The sheet's group (PanelGroup) that holds `item`.
    function groupOf(item: var): var {
        for (let p = item; p; p = p.parent) {
            if (p.caption !== undefined && p.rows !== undefined)
                return p;
        }
        return null;
    }

    function test_looking_then_the_default_printer(): void {
        const sheet = test.open({});
        const printer = test.control(sheet, "Printer");
        verify(printer !== null);
        compare(printer.model[0].text, "Looking for printers…");
        compare(printer.model[printer.model.length - 1].id, "__add", "Add a printer… last");
        const print = test.button(sheet, "Print");
        verify(print !== null);
        verify(!print.enabled, "nothing to print on yet");
        test.ready(sheet);
        compare(printer.value, "Office");
        compare(printer.model.map(m => m.text), ["Office Printer", "Mono Laser", "Add a printer…"]);
        verify(print.enabled);
        compare(test.control(sheet, "Copies").value, 2, "the choices carried to the printer");
        verify(test.control(sheet, "Both sides").visible, "Office prints on two sides");
        verify(test.control(sheet, "Colour").visible);
        compare(test.control(sheet, "Colour").model.map(m => m.text), ["Colour", "Black and white"]);
        compare(test.control(sheet, "Both sides").model.map(m => m.text), ["Off", "Flip on the long edge", "Flip on the short edge"]);
        compare(test.control(sheet, "Paper size").model.map(m => m.text), ["A4", "A5"]);
    }

    // Grassfield's own form (Q-35, UI audit 10.4): the Mist of the panel class, the title in the window title style (never
    // a heading role), the settings as grouped rows (Printer, Copies and pages, Layout, Paper) with no right-aligned label form and no
    // label ending in a colon, the Spinner while the printers are looked for and while the chosen one's options are read.
    function test_grassfields_own_form(): void {
        const sheet = test.open({title: "Quarterly Report"});
        const surface = test.find(sheet.contentItem, it => it.mistClass !== undefined && it.parent === sheet.contentItem);
        verify(surface !== null, "a Material");
        compare(surface.mistClass, "panel", "the Mist panel class (docs/design-system.md 12.10)");
        compare(surface.radius, Tokens.radiusSheet);
        compare(String(sheet.color), String(Qt.rgba(0, 0, 0, 0)), "the window clear under the Mist");
        // The Mist lets what is behind through, though this process's own windows are opaque (FilesAppearance): at the session's
        // transparency (FilesApp.mistTransparency), the token's default when none is stored, opaque with Reduce Transparency (VQ-081).
        Appearance.transparency = 0;
        fakeManager.app = null;
        compare(surface.transparency, Tokens.materialDefaultTransparency, "no setting: the default");
        for (const t of [-1, 0.5, 0]) {
            fakeManager.app = {mistTransparency: t};
            compare(surface.transparency, t < 0 ? Tokens.materialDefaultTransparency : t);
            compare(surface.blurActive, t !== 0);
            verify(t === 0 ? surface.tintAlpha === Tokens.mistLevelOpaque : surface.tintAlpha < 1, "the tint at " + t + ": " + surface.tintAlpha);
        }
        fakeManager.app = null;
        const heading = test.find(sheet.contentItem, it => it.Accessible.role === Accessible.Heading && it.text === "Quarterly Report");
        verify(heading !== null, "the title over the groups");
        compare(heading.font.pixelSize, Tokens.windowTitleSize);
        compare(heading.font.weight, Tokens.typographyTitleWeight);
        verify(heading.role === undefined, "never a heading role on a sheet");
        const captions = [];
        const stack = [sheet.contentItem];
        while (stack.length) {
            const it = stack.pop();
            if (it.caption !== undefined && it.rows !== undefined && it.visible)
                captions.push(it.caption !== "" ? it.caption : "(" + it.Accessible.name + ")");
            if (it.horizontalAlignment === Text.AlignRight && it.visible && it.text !== undefined && it.text !== "")
                fail("a right-aligned label: " + it.text);
            if (it.text !== undefined && typeof it.text === "string" && it.visible && /:$/.test(it.text))
                fail("a label ending in a colon: " + it.text);
            for (let i = 0; i < it.children.length; i++)
                stack.push(it.children[i]);
        }
        captions.sort();
        compare(captions, ["(Printer)", "Copies and pages", "Layout", "Paper"], "the groups, the printer's named by its one row");
        // Each caption is Grassfield.Ui's one section header (docs/design-system.md section 12.21), at the rows' inset.
        const layoutHeader = test.find(sheet.contentItem, it => it.objectName === "printGroupHeader" && it.text === "Layout");
        verify(layoutHeader !== null, "the Layout group's section header");
        compare(layoutHeader.Accessible.role, Accessible.Heading);
        compare(layoutHeader.inset, Tokens.filesPrintRowInset);
        const printer = test.control(sheet, "Printer");
        compare(test.rowOf(printer).title, "Printer");
        const spinner = test.find(test.rowOf(printer), it => it.Accessible.role === Accessible.ProgressBar);
        verify(spinner !== null && spinner.visible, "the Spinner while the printers are looked for");
        fakeHost.printersListed(7, test.printers, "Office", true);
        verify(spinner.visible, "and while Office's options are read");
        fakeHost.printerChosen(7, "Office", test.officeCaps, test.choices({printer: "Office"}));
        verify(!spinner.visible);
        compare(test.groupOf(test.control(sheet, "Copies")).caption, "Copies and pages");
        compare(test.groupOf(test.control(sheet, "Orientation")).caption, "Layout");
        compare(test.groupOf(test.control(sheet, "Both sides")).caption, "Layout");
        compare(test.groupOf(test.control(sheet, "Paper size")).caption, "Paper");
        verify(sheet.width >= Tokens.filesPrintSheetWidth, "at least the sheet's width");
        verify(sheet.height <= Math.max(Screen.height - Tokens.filesPrintScreenRoom, sheet.naturalHeight), "never past its screen's room");
    }

    function test_another_printer(): void {
        const sheet = test.open({});
        test.ready(sheet);
        test.control(sheet, "Copies").value = 4;
        test.control(sheet, "Copies").valueModified();
        test.control(sheet, "Printer").picked("Mono");
        compare(fakeHost.chosen.length, 1);
        compare(fakeHost.chosen[0].printer, "Mono");
        compare(fakeHost.chosen[0].choices.copies, 4, "the choices made so far go with it");
        verify(!test.button(sheet, "Print").enabled, "not while its options are read");
        // Office's late answer is not Mono's.
        fakeHost.printerChosen(7, "Office", test.officeCaps, test.choices({printer: "Office"}));
        verify(sheet.reading);
        fakeHost.printerChosen(7, "Mono", test.monoCaps, test.choices({printer: "Mono", copies: 4, color: false}));
        verify(!test.control(sheet, "Both sides").visible, "Mono has one side");
        verify(!test.control(sheet, "Colour").visible);
        compare(test.control(sheet, "Copies").to, 9);
        verify(test.button(sheet, "Print").enabled);
        test.control(sheet, "Printer").picked("__add");
        compare(fakeHost.added, 1, "Add a printer… opens Settings > Printers");
        compare(sheet.printer, "Mono", "and changes no printer");
    }

    // The printer's options being read: Print is dimmed and Return prints nothing (they would be missing from the job).
    function test_no_print_while_the_options_are_read(): void {
        const sheet = test.open({});
        fakeHost.printersListed(7, test.printers, "Office", true);
        verify(sheet.reading);
        verify(!test.button(sheet, "Print").enabled);
        sheet.requestActivate();
        tryVerify(() => sheet.active, 1000);
        keyClick(Qt.Key_Return);
        compare(fakeHost.answers.length, 0, "Return waits for the options");
        fakeHost.printerChosen(7, "Office", test.officeCaps, test.choices({printer: "Office"}));
        keyClick(Qt.Key_Return);
        compare(fakeHost.answers.length, 1);
    }

    function test_pages_typed(): void {
        const sheet = test.open({hasCurrentPage: true});
        test.ready(sheet);
        compare(test.control(sheet, "Pages").model.map(m => m.id), ["all", "current", "ranges"], "no selection to print");
        compare(test.control(sheet, "Pages").model.map(m => m.text), ["All pages", "Current page", "Some pages"]);
        const field = test.control(sheet, "Pages to print, for example 1-3, 5");
        verify(!test.rowOf(field).visible, "the page numbers' row only for Some pages");
        test.control(sheet, "Pages").picked("ranges");
        verify(field.visible && test.rowOf(field).visible, "their own row, under Pages");
        compare(test.rowOf(field).title, "Page numbers");
        tryVerify(() => field.activeFocus, 1000, "its field takes the keyboard at once (A5-44)");
        compare(test.rowOf(field).subtitle, "Type the pages to print, for example 1-3, 5.", "why Print waits");
        field.text = "3-1";
        field.textEdited();
        verify(!test.button(sheet, "Print").enabled, "pages that do not read");
        field.text = "5,1-3";
        field.textEdited();
        verify(test.button(sheet, "Print").enabled);
        compare(test.rowOf(field).subtitle, "");
        sheet.requestActivate();
        tryVerify(() => sheet.active, 1000);
        keyClick(Qt.Key_Return);
        compare(fakeHost.answers.length, 1, "Return prints");
        compare(fakeHost.answers[0].response, 0);
        compare(fakeHost.answers[0].choices.printer, "Office");
        compare(fakeHost.answers[0].choices.ranges, "5, 1-3", "the pages as Print tidies them");
        compare(fakeHost.answers[0].choices.outputUri, "");
        keyClick(Qt.Key_Escape);
        compare(fakeHost.answers.length, 1, "answered once");
    }

    function test_escape_cancels_and_a_refused_answer_keeps_the_sheet(): void {
        const sheet = test.open({});
        test.ready(sheet);
        fakeHost.refuse = true;
        test.button(sheet, "Print").clicked();
        verify(!sheet.answered, "the sheet stays");
        fakeHost.refuse = false;
        sheet.requestActivate();
        tryVerify(() => sheet.active, 1000);
        keyClick(Qt.Key_Escape);
        compare(fakeHost.answers.length, 1);
        compare(fakeHost.answers[0].response, 1);
    }

    function test_no_printer(): void {
        const sheet = test.open({});
        fakeHost.printersListed(7, [], "", true);
        const printer = test.control(sheet, "Printer");
        compare(printer.model.map(m => m.text), ["No printers available", "Add a printer…"]);
        verify(!test.button(sheet, "Print").enabled);
        const save = test.button(sheet, "Save as PDF…");
        verify(save.visible && save.enabled, "Save as PDF… still");
        verify(test.button(sheet, "Open in Viewer").enabled, "and Open in Viewer");
        printer.picked("__add");
        compare(fakeHost.added, 1);
        fakeHost.printersListed(7, [], "", false);
        compare(printer.model[0].text, "Printers aren’t responding");
    }

    // A list's own words fit its field in French, the printers' state first: "Les imprimantes ne réponden…" hid the one word
    // that says what is wrong (audit of January 2027, VQ-040).
    function test_the_french_choices_fit_their_field(): void {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", Qt.resolvedUrl("../../translations/grassfield_fr.ts"), false);
        xhr.send();
        const catalog = xhr.responseText.substring(xhr.responseText.indexOf("<name>PrintSheet</name>"));
        const french = source => {
            const at = catalog.indexOf("<source>" + source + "</source>");
            verify(at >= 0, source);
            return catalog.substring(catalog.indexOf("<translation>", at) + 13, catalog.indexOf("</translation>", at));
        };
        for (const source of ["Looking for printers…", "Printers aren’t responding", "No printers available", "Add a printer…", "All pages", "Current page",
            "Some pages", "Flip on the long edge", "Flip on the short edge", "Black and white", "Semi-gloss photo paper", "High-gloss photo paper", "Two Staples Left"]) {
            const box = createTemporaryObject(choice, test, {model: [{id: "", text: french(source)}]});
            tryVerify(() => box.widest > 0);
            verify(box.implicitWidth <= Tokens.filesPrintFieldWidth, french(source) + ": " + box.implicitWidth);
        }
    }

    function test_save_as_pdf(): void {
        const sheet = test.open({outputBasename: "Quarterly Report"});
        test.ready(sheet);
        compare(test.control(sheet, "PDF"), null, "no \"PDF\" pull-down");
        const save = test.button(sheet, "Save as PDF…");
        verify(save !== null && save.visible, "a plain button");
        verify(!save.primary, "never the default");
        compare(save.parent, test.button(sheet, "Print").parent, "beside Cancel and Print");
        save.clicked();
        compare(fakeHost.saves.length, 1);
        compare(fakeHost.saves[0].name, "Quarterly Report");
        compare(fakeHost.saves[0].title, "Save as PDF");
        verify(!sheet.visible, "the Save panel takes its place");
        fakeHost.pdfCancelled(7);
        verify(sheet.visible, "Cancel there: the sheet comes back");
        compare(fakeHost.reshown, [7], "under the application's id (Print's reshow)");
        compare(fakeHost.answers.length, 0);
        // A file the backend refuses (the request ending meanwhile): the sheet comes back the same way.
        fakeHost.refuse = true;
        save.clicked();
        fakeHost.pdfChosen(7, "file:///home/u/Quarterly%20Report.pdf");
        verify(sheet.visible && !sheet.answered, "refused: the sheet again");
        compare(fakeHost.reshown, [7, 7]);
        fakeHost.refuse = false;
        save.clicked();
        fakeHost.pdfChosen(7, "file:///home/u/Quarterly%20Report.pdf");
        compare(fakeHost.answers.length, 1);
        compare(fakeHost.answers[0].response, 0);
        compare(fakeHost.answers[0].choices.outputUri, "file:///home/u/Quarterly%20Report.pdf");
        compare(fakeHost.answers[0].choices.printer, "");
        compare(fakeHost.answers[0].choices.copies, 2, "the sheet's choices with it");
        compare(fakeHost.answers[0].choices.preview, false);

        const untitled = test.open({});
        test.button(untitled, "Save as PDF…").clicked();
        compare(fakeHost.saves[0].name, "Untitled");
    }

    // Open in Viewer (a plain button at the footer's leading edge): the document goes to the Viewer, not to a printer.
    function test_open_in_viewer(): void {
        const sheet = test.open({});
        test.ready(sheet);
        const viewer = test.button(sheet, "Open in Viewer");
        verify(viewer !== null && viewer.visible && viewer.enabled);
        verify(!viewer.primary);
        verify(typeof sheet.openInViewer === "function" && sheet.openInPreview === undefined, "the identifier names the Viewer");
        viewer.clicked();
        compare(fakeHost.answers.length, 1);
        compare(fakeHost.answers[0].response, 0);
        compare(fakeHost.answers[0].choices.preview, true);
        compare(fakeHost.answers[0].choices.printer, "");
        compare(fakeHost.answers[0].choices.outputUri, "");
        verify(sheet.answered);
    }

    // Same settings as last time (grassfield-portal's Last Used Settings, no presets menu): a switch row of the Printer group once
    // something was printed (on at first then, the sheet opening on them); grassfield-portal applies the choice (it needs the
    // printer's options) and answers with the choices.
    function test_same_settings_as_last_time(): void {
        const first = test.open({});
        test.ready(first);
        compare(test.control(first, "Presets"), null, "no presets menu");
        const none = test.control(first, "Same settings as last time");
        verify(none === null || !test.rowOf(none).visible, "nothing printed yet: no row");

        const sheet = test.open({hasLastUsed: true, choices: test.choices({preset: "last"})});
        fakeHost.printersListed(7, test.printers, "Office", true);
        fakeHost.printerChosen(7, "Office", test.officeCaps, test.choices({printer: "Office", preset: "last", duplex: "vertical"}));
        const same = test.control(sheet, "Same settings as last time");
        verify(same !== null && test.rowOf(same).visible);
        verify(test.groupOf(same) === test.groupOf(test.control(sheet, "Printer")), "in the printer's group");
        verify(test.rowOf(same).subtitle !== "", "it says what it brings back");
        verify(same.checked, "on: the sheet opened on them");
        same.toggled(false);
        compare(fakeHost.presets.length, 1);
        compare(fakeHost.presets[0].preset, "default");
        compare(fakeHost.presets[0].choices.preset, "default");
        fakeHost.printerChosen(7, "Office", test.officeCaps, test.choices({printer: "Office", preset: "default"}));
        verify(!same.checked);
        compare(test.control(sheet, "Both sides").value, "simplex", "the printer's own choices shown");
        same.toggled(false);
        compare(fakeHost.presets.length, 1, "off already: nothing asked");
        same.toggled(true);
        compare(fakeHost.presets.length, 2);
        compare(fakeHost.presets[1].preset, "last");
    }

    // The printer's own options: rows of the Paper group (paper source, paper type, quality) and of the Output group (output tray,
    // finishing), only the ones it reports, its values with their names (the standard qualities named here), the choice going with
    // the answer. No disclosure sections.
    // The usual papers and trays in our own words, whatever CUPS says; a vendor's own as the printer names it (A5-44).
    function test_papers_and_trays_have_our_words(): void {
        const sheet = test.open({});
        const label = (name, keyword) => sheet.valueLabel(name, keyword, "Vendor text", keyword);
        compare(label("media-type", "stationery"), "Plain paper");
        compare(label("media-type", "photographic-glossy"), "Glossy photo paper");
        compare(label("media-type", "com.vendor-x"), "Vendor text");
        compare(label("media-source", "main"), "Main tray");
        compare(label("media-source", "tray-3"), "Tray 3");
        compare(label("output-bin", "face-down"), "Printed side down");
        compare(sheet.valueLabel("print-quality", "4", "x", ""), "Normal");
    }

    function test_printer_options(): void {
        const sheet = test.open({});
        fakeHost.printersListed(7, test.printers, "Office", true);
        fakeHost.printerChosen(7, "Office", test.optionCaps, test.choices({printer: "Office", options: {"media-source": "auto", "print-quality": "4", "output-bin": "upper"}}));
        compare(test.find(sheet.contentItem, it => it.Accessible.name === "Media & Quality"), null, "no disclosure section");
        compare(test.find(sheet.contentItem, it => it.Accessible.name === "Printer Options"), null);
        const qualityBox = test.control(sheet, "Quality");
        verify(qualityBox !== null && qualityBox.visible, "shown at once");
        compare(test.groupOf(qualityBox).caption, "Paper");
        compare(test.rowOf(qualityBox).title, "Quality");
        compare(qualityBox.model.map(m => m.text), ["Draft", "Normal", "Best"]);
        compare(qualityBox.value, "4", "the printer's default");
        const source = test.control(sheet, "Paper source");
        compare(source.model.map(m => m.text), ["Automatic", "Tray 1"]);
        compare(test.groupOf(source).caption, "Paper");
        const tray = test.control(sheet, "Output tray");
        verify(tray !== null && tray.visible);
        compare(test.groupOf(tray).caption, "Output");
        verify(test.groupOf(tray).visible);
        qualityBox.picked("5");
        compare(sheet.choices.options["print-quality"], "5");
        compare(test.control(sheet, "Finishing").model.map(m => m.text), ["None", "Staple Top Left", "Odd Thing"],
                "the standard finishings named by their keyword (in the UI language), another one as the printer named it");
        test.button(sheet, "Print").clicked();
        compare(fakeHost.answers.length, 1);
        compare(fakeHost.answers[0].choices.options["print-quality"], "5");
        compare(fakeHost.answers[0].choices.options["output-bin"], "upper");

        // A printer that reports none of its own: no such row, no Output group.
        const mono = test.open({});
        fakeHost.printersListed(7, test.printers, "Mono", true);
        fakeHost.printerChosen(7, "Mono", test.monoCaps, test.choices({printer: "Mono"}));
        compare(test.control(mono, "Quality"), null);
        const output = test.find(mono.contentItem, it => it.caption === "Output" && it.rows !== undefined);
        verify(output !== null && !output.visible, "the Output group hidden");
    }

    // A document the application sent first: its preview on the left, its pages turned with the arrows and Page Down; no
    // Orientation or Scale (the document is laid out already); nothing printed before it is read.
    function test_a_document_sent_first(): void {
        const sheet = test.open({document: true, title: "Report"});
        compare(sheet.width, Tokens.filesPrintSheetWidth + Tokens.filesPrintPreviewWidth, "the preview column on the left");
        verify(!test.control(sheet, "Orientation").visible, "the document is laid out already");
        verify(!test.control(sheet, "Scale, in per cent").visible);
        const preparing = test.find(sheet.contentItem, it => it.text === "Preparing preview…" && it.visible && it.busy !== undefined);
        verify(preparing !== null, "the shared state message");
        verify(preparing.busy, "with the Spinner");
        test.ready(sheet);
        verify(!test.button(sheet, "Print").enabled, "not before the document is kept");
        verify(!test.button(sheet, "Save as PDF…").enabled);
        verify(!test.button(sheet, "Open in Viewer").enabled);
        fakeHost.documentRead(7);
        verify(test.button(sheet, "Print").enabled, "as soon as it is kept, before its preview (the counter-review's NIT)");
        verify(test.button(sheet, "Save as PDF…").enabled);
        verify(test.find(sheet.contentItem, it => it.text === "Preparing preview…" && it.visible) !== null, "its pages not counted yet");
        // The document's paper, found after the printer's options: taken, unless the user chose one.
        fakeHost.documentPaper(7, test.a5);
        compare(test.control(sheet, "Paper size").value, "iso_a5_148x210mm");
        test.control(sheet, "Paper size").picked("iso_a4_210x297mm");
        fakeHost.documentPaper(7, test.a5);
        compare(test.control(sheet, "Paper size").value, "iso_a4_210x297mm", "the user's own paper stays");
        fakeHost.documentReady(7, 3);
        compare(fakeHost.rendered.length, 1);
        compare(fakeHost.rendered[0].page, 0);
        verify(fakeHost.rendered[0].width > 0 && fakeHost.rendered[0].height > 0, "drawn for the page area's pixels");
        verify(test.find(sheet.contentItem, it => it.text === "1 of 3" && it.visible) !== null);
        fakeHost.pageRendered(7, 0, "");
        const noPreview = test.find(sheet.contentItem, it => it.text === "No preview" && it.visible && it.busy !== undefined);
        verify(noPreview !== null && !noPreview.busy, "a page that cannot be drawn");
        const previous = test.control(sheet, "Previous Page");
        const next = test.control(sheet, "Next Page");
        compare(previous.navigation, "back", "the toolbar's back chevron");
        compare(next.navigation, "forward");
        verify(previous.parent === next.parent && previous.parent.parent.dividerXs !== undefined, "in one ToolbarGroup");
        verify(!previous.enabled);
        fakeHost.pageRendered(7, 0, "image://printpreview/first");
        compare(sheet.pageSource, "image://printpreview/first");
        next.clicked();
        compare(fakeHost.rendered[fakeHost.rendered.length - 1].page, 1);
        compare(sheet.pageSource, "", "the page before goes at once, never under the new number");
        verify(test.find(sheet.contentItem, it => it.text === "Preparing preview…" && it.visible) !== null, "until the new page is drawn");
        fakeHost.pageRendered(7, 0, "image://printpreview/late");
        compare(sheet.pageSource, "", "a page no longer shown is not shown");
        sheet.requestActivate();
        tryVerify(() => sheet.active, 1000);
        keyClick(Qt.Key_PageDown);
        compare(sheet.page, 2);
        verify(!next.enabled, "the last page");
        keyClick(Qt.Key_PageUp);
        compare(sheet.page, 1);
        compare(test.control(sheet, "Pages").model.map(m => m.id), ["all", "ranges"]);
        keyClick(Qt.Key_Return);
        compare(fakeHost.answers.length, 1);
        compare(fakeHost.answers[0].choices.printer, "Office");
        compare(fakeHost.answers[0].choices.preview, false);
    }

    function test_what_the_application_cannot_do(): void {
        const sheet = test.open({canSavePdf: false, hasSelection: true, acceptLabel: "Print Now"});
        test.ready(sheet);
        verify(!test.button(sheet, "Save as PDF…").visible, "an application that makes no PDF");
        verify(!test.button(sheet, "Open in Viewer").visible);
        compare(test.control(sheet, "Pages").model.map(m => m.id), ["all", "selection", "ranges"]);
        verify(test.button(sheet, "Print Now") !== null, "the application's own label");
    }

    // A sheet that gets the keyboard late (behind the lock, under another window) takes keys only after a click.
    function test_a_late_sheet_waits_for_a_click(): void {
        const sheet = test.open({});
        test.ready(sheet);
        // Another window has the keyboard; the sheet gets it long after it was shown.
        const elsewhere = createTemporaryQmlObject("import QtQuick; Window { width: 120; height: 80; visible: true; transientParent: null }", test);
        elsewhere.requestActivate();
        tryVerify(() => elsewhere.active && !sheet.active, 1000);
        sheet.shownAt = Date.now() - 2 * Tokens.filesPanelLateFocusMs;
        sheet.pressedAt = 0;
        sheet.everActive = false;
        sheet.requestActivate();
        tryVerify(() => sheet.everActive, 1000);
        verify(sheet.keysHeld, "held");
        // It says so beside the buttons, not under one (VQ-080), and keeps its width when the others come back.
        const hint = test.find(sheet.contentItem, i => i.objectName === "keysHint");
        const held = {width: sheet.width, right: hint.mapToItem(sheet.contentItem, hint.width, 0).x};
        verify(hint.visible && hint.contentWidth <= hint.width, "whole");
        for (const name of ["Save as PDF…", "Cancel", "Print"]) {
            const other = test.button(sheet, name);
            verify(other === null || !other.visible || other.mapToItem(sheet.contentItem, 0, 0).x >= held.right, name + " is not over the words");
        }
        keyClick(Qt.Key_Return);
        compare(fakeHost.answers.length, 0, "a Return meant for another window prints nothing");
        mousePress(sheet.contentItem, 10, 10);
        mouseRelease(sheet.contentItem, 10, 10);
        verify(!sheet.keysHeld);
        verify(!hint.visible && test.button(sheet, "Save as PDF…").visible && test.button(sheet, "Open in Viewer").visible);
        compare(sheet.width, held.width, "the sheet does not jump");
        keyClick(Qt.Key_Return);
        compare(fakeHost.answers.length, 1);
    }
}
