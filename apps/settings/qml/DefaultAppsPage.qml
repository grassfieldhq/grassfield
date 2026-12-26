pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "DefaultBrowser.js" as DefaultBrowser
import "DefaultApps.js" as DefaultApps

// Settings > General > Default Apps (split from Desktop & Dock, UI audit of 2026-12-09, 5.10): the web browser, the email reader
// and the terminal, then the app that opens each kind of document. Other… asks Main for its application picker
// (appPickerRequested).
SettingsPage {
    id: root

    // The Settings backend (files and folders); null in a test: the rows are then not shown.
    property var backend: null

    title: qsTr("Default Apps")

    // Default web browser (ADR-0055 D-6): the installed browsers, never Omarchy's routing entry nor a launcher that
    // resolves the default again. The choice is written to the session's own list and recorded as the user's (DefaultBrowser.js).
    property var browserChoices: []
    property string browserCurrent: ""
    // A short sentence under the row when the last choice could not be kept ("" otherwise).
    property string browserError: ""

    function entriesOf(dir: string): var {
        return root.backend.desktopEntries(dir).map(f => ({file: f, text: root.backend.readText(dir + "/" + f).text}));
    }

    // The text of the user's own lists (the configuration folder's desktop lists and mimeapps.list), in lookup order; null when one
    // exists and cannot be read as UTF-8 (nothing is decided on a list that is not understood).
    function ownListTexts(): var {
        const texts = [];
        for (const name of DefaultBrowser.ownListNames(root.backend.currentDesktops)) {
            const file = root.backend.readText(root.backend.xdgConfigDir + "/" + name);
            if (file.exists && !file.ok)
                return null;
            texts.push(file.text);
        }
        return texts;
    }

    // The applications folders are read off the GUI thread (Backend.readDesktopEntries: only the entries that name WebBrowser,
    // and every copy of such a name); a backend without that door (a test's) is read here.
    function readBrowsers(): void {
        if (!root.backend || (typeof root.backend.desktopEntries !== "function" && typeof root.backend.readDesktopEntries !== "function")) {
            root.browserChoices = [];
            return;
        }
        if (typeof root.backend.readDesktopEntries === "function") {
            root.backend.readDesktopEntries(root.backend.applicationDirs, "desktop.browsers", "WebBrowser");
            return;
        }
        let all = [];
        for (const dir of root.backend.applicationDirs)
            all = all.concat(root.entriesOf(dir));
        root.takeBrowsers(all);
    }

    function takeBrowsers(all: var): void {
        root.browserChoices = DefaultBrowser.browsers(all, root.backend.entryLanguage || Qt.uiLanguage || Qt.locale().name, program => root.backend.programExists(program));
        const own = root.ownListTexts();
        const session = root.backend.readText(root.backend.xdgConfigDir + "/" + DefaultBrowser.LIST_NAME);
        // Always the browser links open in now (never blank while a browser is installed); a list that cannot be read is left out.
        root.browserCurrent = DefaultBrowser.effective([session.text].concat(own === null ? [] : own), root.browserChoices);
    }

    function failBrowser(): bool {
        root.browserError = qsTr("The default web browser could not be changed.");
        return false;
    }

    // Records the choice as the user's first (with what the user's own lists name now, the baseline a later change is seen against),
    // then writes the session's list: a failure of the first leaves the list as it was. Neither goes through any other path than the
    // backend's guarded writer (a dev session writes only under .dev). A failure shows a short sentence under the row.
    function setBrowser(id: string): bool {
        root.browserError = "";
        if (!root.backend || !root.browserChoices.some(b => b.id === id))
            return root.failBrowser();
        const own = root.ownListTexts();
        if (own === null)
            return root.failBrowser();
        const listPath = root.backend.xdgConfigDir + "/" + DefaultBrowser.LIST_NAME;
        const list = root.backend.readText(listPath);
        if (list.exists && !list.ok)
            return root.failBrowser();
        const next = DefaultBrowser.withBrowser(list.text, id);
        if (next === null)
            return root.failBrowser();
        const statePath = root.backend.grassfieldStateDir + "/" + DefaultBrowser.STATE_NAME;
        const record = root.backend.readText(statePath);
        if (record.exists && !record.ok)
            return root.failBrowser();
        if (root.backend.writeDefaultAppsFile(statePath, DefaultBrowser.stateWithUser(record.text, id, DefaultBrowser.baseline(own))) !== "")
            return root.failBrowser();
        if (root.backend.writeDefaultAppsFile(listPath, next) !== "")
            return root.failBrowser();
        root.browserCurrent = id;
        return true;
    }

    // ---- Default Apps (owner report 2026-11-22): Mail, Terminal and the kinds of documents under the browser -----------------
    // Every installed, runnable application (DefaultApps.applications), read off the GUI thread as the browsers are.
    property var allApps: []
    // Every entry's name, hidden ones too (DefaultApps.entryNames).
    property var entryNames: ({})
    // The rows: {id, title, types, choices: [{id, text}], current}. Mail and the kinds write the session list through the backend's
    // setDefaultApps (Files' Change All… writer); Terminal writes grassfield-xdg-terminals.list (setDefaultTerminal).
    property var mailRow: null
    property var terminalRow: null
    property var kindRows: []
    // A short sentence under a row whose last choice could not be kept: {rowId: text}.
    property var rowErrors: ({})
    // The terminal xdg-terminal-exec opens now ("" until it answered, or when it could not say).
    property string printedTerminal: ""

    // Other… in a row: Main opens its application picker over the window and calls `chosen(app)` with the one picked
    // ({file, name, icon}).
    signal appPickerRequested(var apps, var texts, var chosen)

    readonly property var kindTitles: ({
        documents: qsTr("Documents"), spreadsheets: qsTr("Spreadsheets"), presentations: qsTr("Presentations"), pdf: qsTr("PDF documents"),
        pictures: qsTr("Pictures"), music: qsTr("Music"), videos: qsTr("Videos"), archives: qsTr("Archives"), text: qsTr("Text and code")
    })

    function readApps(): void {
        if (!root.backend)
            return;
        if (typeof root.backend.readDesktopEntries === "function") {
            root.backend.readDesktopEntries(root.backend.applicationDirs, "desktop.apps");
        } else if (typeof root.backend.desktopEntries === "function") {
            let all = [];
            for (const dir of root.backend.applicationDirs)
                all = all.concat(root.entriesOf(dir));
            root.takeApps(all);
        }
        if (typeof root.backend.readOnlyQuery === "function")
            root.backend.readOnlyQuery(["xdg-terminal-exec", "--print-id"], "desktop.terminal");
    }

    // The lists the rows read, in lookup order: the session's own list first, then the user's and the applications folders'.
    function lookupTexts(): var {
        const texts = [root.backend.readText(root.backend.xdgConfigDir + "/" + DefaultBrowser.LIST_NAME).text];
        for (const path of DefaultApps.lookupPaths(root.backend.xdgConfigDir, root.backend.systemAutostartDirs ?? [], root.backend.applicationDirs,
                                                      root.backend.currentDesktops)) {
            const file = root.backend.readText(path);
            if (file.ok)
                texts.push(file.text);
        }
        return texts;
    }

    // The applications folders' mimeinfo.cache, in their order (DefaultApps.opener: what opens a type no list names).
    function cacheTexts(): var {
        const texts = [];
        for (const dir of root.backend.applicationDirs) {
            const file = root.backend.readText(dir + "/mimeinfo.cache");
            if (file.ok)
                texts.push(file.text);
        }
        return texts;
    }

    function takeApps(entries: var): void {
        root.allApps = DefaultApps.applications(entries, root.backend.entryLanguage || Qt.uiLanguage || Qt.locale().name, program => root.backend.programExists(program));
        root.entryNames = DefaultApps.entryNames(entries, Qt.locale().name);
        root.refreshRows();
    }

    function refreshRows(): void {
        if (!root.backend)
            return;
        const texts = root.lookupTexts();
        const caches = root.cacheTexts();
        const none = qsTr("None");
        const other = qsTr("Other…");
        const row = (id, title, types, capableApps, current) => ({id: id, title: title, types: types, current: current,
                                                                  choices: DefaultApps.choices(capableApps, root.entryNames, current, none, other)});
        root.mailRow = row("mail", qsTr("Default email reader"), DefaultApps.MAIL_TYPES, DefaultApps.capable(root.allApps, DefaultApps.MAIL_TYPES),
                           DefaultApps.shown(texts, caches, DefaultApps.MAIL_TYPES, root.allApps));
        const terms = DefaultApps.terminals(root.allApps);
        const own = DefaultApps.listedTerminal(root.backend.readText(root.backend.xdgConfigDir + "/" + DefaultApps.TERMINAL_LIST).text);
        const termCurrent = root.printedTerminal !== "" ? root.printedTerminal : own !== "" ? own : terms.length > 0 ? terms[0].id : "";
        // Terminals only: Other… would let any application be started as a terminal.
        const terminal = row("terminal", qsTr("Default terminal"), [], terms, termCurrent);
        terminal.choices = terminal.choices.filter(c => c.id !== DefaultApps.OTHER);
        root.terminalRow = terminal;
        root.kindRows = DefaultApps.KINDS.map(k => row(k.id, root.kindTitles[k.id], k.types, DefaultApps.capable(root.allApps, k.types),
                                                        DefaultApps.shown(texts, caches, k.types, root.allApps)));
    }

    function failRow(rowId: string): bool {
        const next = Object.assign({}, root.rowErrors);
        next[rowId] = qsTr("The default app could not be changed.");
        root.rowErrors = next;
        return false;
    }

    // A choice in a row: Other… asks for any application first; "" (None) and the shown one change nothing.
    function pick(r: var, id: string): void {
        if (id === DefaultApps.OTHER) {
            root.appPickerRequested(root.allApps.map(a => ({file: a.id, name: a.name, icon: a.icon})),
                                    {title: qsTr("Choose an App"), message: qsTr("Choose the app for “%1”.").arg(r.title), confirm: qsTr("Choose")},
                                    app => root.choose(r, app.file, true));
            return;
        }
        if (id !== "" && id !== r.current)
            root.choose(r, id, false);
    }

    // `other`: picked with Other…, which sets every type of the kind.
    function choose(r: var, id: string, other: bool): bool {
        const next = Object.assign({}, root.rowErrors);
        delete next[r.id];
        root.rowErrors = next;
        const app = root.allApps.find(a => a.id === id);
        if (!root.backend || !app)
            return root.failRow(r.id);
        const error = r.id === "terminal" ? root.backend.setDefaultTerminal(id) : root.backend.setDefaultApps(DefaultApps.typesFor(app, r.types, other === true), id);
        if (error !== "")
            return root.failRow(r.id);
        if (r.id === "terminal")
            root.printedTerminal = id;
        root.refreshRows();
        return true;
    }

    Component.onCompleted: {
        root.readBrowsers();
        root.readApps();
    }

    Connections {
        target: root.backend
        ignoreUnknownSignals: true

        function onDesktopEntriesRead(tag: string, entries: var): void {
            if (tag === "desktop.browsers")
                root.takeBrowsers(entries);
            else if (tag === "desktop.apps")
                root.takeApps(entries);
        }

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag !== "desktop.terminal")
                return;
            root.printedTerminal = ok ? DefaultApps.printedTerminal(output) : "";
            root.refreshRows();
        }
    }

    component DefaultAppRow: SettingsRow {
        id: appRow
        required property var row
        visible: appRow.row !== null && appRow.row.choices.length > 1
        title: appRow.row ? appRow.row.title : ""
        subtitle: appRow.row ? (root.rowErrors[appRow.row.id] ?? "") : ""
        ComboBox {
            inline: true
            accessibleName: appRow.title
            model: appRow.row ? appRow.row.choices : []
            value: appRow.row ? appRow.row.current : ""
            onPicked: id => root.pick(appRow.row, id)
        }
    }

    SettingsGroup {
        visible: root.browserChoices.length > 0 || root.allApps.length > 0
        // The apps for links, mail and the terminal; the pane's heading names the group.

        SettingsRow {
            visible: root.browserChoices.length > 0
            title: qsTr("Default web browser")
            subtitle: root.browserError
            ComboBox {
                inline: true
                accessibleName: qsTr("Default web browser")
                model: root.browserChoices.map(b => ({id: b.id, text: b.name}))
                value: root.browserCurrent
                onPicked: id => root.setBrowser(id)
            }
        }

        DefaultAppRow {
            row: root.mailRow
        }

        DefaultAppRow {
            row: root.terminalRow
        }
    }

    SettingsGroup {
        visible: root.allApps.length > 0
        caption: qsTr("Open Documents With")
        footnote: qsTr("You can also choose the app for one kind of document in Files: Show Card › Open with › Change All…")

        Repeater {
            model: root.kindRows

            delegate: DefaultAppRow {
                required property var modelData
                row: modelData
            }
        }
    }
}
