pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Printers.js" as Printers

// Printers > a printer (its sheet): its state (and CUPS's message while it is stopped), its location, its kind, the documents
// waiting for it (`lpq`, read again while the sheet is open), each of the person's own with Cancel (`cancel`, no password), Print
// Test Page (`lp` with CUPS's page), Resume while it is stopped or refuses jobs, and Remove Printer…, which Main.qml confirms
// first (RemovePrinterSheet). `printer` is PrintersPage.details(), `live` the same as the printer is now; Resume and Remove ask for
// the administrator's password (cups-pk-helper, ADR-0030).
Sheet {
    id: root

    required property var backend
    required property var system
    property var printer: null
    // The printer as the page reads it now (null when it is gone, or while another pane is shown).
    property var live: null
    readonly property var now: root.live ?? root.printer

    // The documents not printed yet; read once the queue answered.
    property var jobs: []
    property bool jobsAnswered: false
    // The test page was handed to the queue.
    property bool testSent: false

    signal removeRequested(var printer)
    signal resumeRequested(string name)

    title: root.now ? root.now.title : ""
    confirmText: qsTr("Done")
    showCancel: false

    function openFor(printer: var): void {
        root.printer = printer;
        root.jobs = [];
        root.jobsAnswered = false;
        root.testSent = false;
        root.system.clearError("printerjobs.act");
        root.open();
        root.readJobs();
    }

    function readJobs(): void {
        const argv = root.printer === null ? null : Printers.jobsQuery(root.printer.name);
        if (argv !== null)
            root.system.query(argv, "printers.jobs:" + root.printer.name);
    }

    function jobTitle(job: var): string {
        return job.title === "" ? qsTr("A document of another person") : job.title === "testprint" ? qsTr("Test page") : job.title;
    }

    function cancelJob(id: int): void {
        root.system.act("cancel a print", Printers.cancelJob(root.printer.name, id), "printerjobs.act");
    }

    function printTestPage(): void {
        root.testSent = false;
        root.system.act("test page", Printers.testPage(root.printer.name), "printers.test.act");
    }

    Connections {
        target: root.backend
        enabled: root.shown
        ignoreUnknownSignals: true

        function onFinished(tag: string, ok: bool, output: string): void {
            if (root.printer !== null && tag === "printers.jobs:" + root.printer.name) {
                // The rows stay as they are while nothing changed: a refresh must not take the keyboard's focus from a button.
                const list = ok ? Printers.parseJobs(output) : [];
                if (JSON.stringify(list) !== JSON.stringify(root.jobs))
                    root.jobs = list;
                root.jobsAnswered = ok;
            } else if (tag === "printers.test.act") {
                root.testSent = ok;
                root.readJobs();
            } else if (tag === "printerjobs.act") {
                root.readJobs();
            }
        }
    }

    Timer {
        interval: Tokens.settingsSystemRefreshMs
        running: root.shown
        repeat: true
        onTriggered: root.readJobs()
    }

    // Built the first time the sheet opens, and kept (Sheet.bodyComponent).
    bodyComponent: Component {
        Column {
            spacing: Tokens.spacingMd

            SettingsGroup {
                SettingsRow {
                    title: qsTr("Status")
                    valueText: root.now ? (root.now.message !== "" ? qsTr("%1 — %2", "a printer's state — CUPS's message").arg(root.now.status).arg(root.now.message)
                        : root.now.status) : ""
                }
                SettingsRow {
                    visible: root.now !== null && root.now.location !== ""
                    title: qsTr("Location")
                    valueText: root.now ? root.now.location : ""
                }
                SettingsRow {
                    title: qsTr("Kind")
                    valueText: root.now ? root.now.kind : ""
                }
                SettingsRow {
                    title: qsTr("Queue")
                    valueText: root.now ? root.now.name : ""
                }
            }

            SettingsGroup {
                caption: qsTr("Waiting documents")
                footnote: root.testSent ? qsTr("The test page was sent to the printer.") : ""

                Repeater {
                    model: root.jobs

                    delegate: SettingsRow {
                        id: jobRow

                        required property var modelData

                        title: root.jobTitle(jobRow.modelData)
                        subtitle: jobRow.modelData.active ? qsTr("Printing") : qsTr("Waiting")

                        // Another person's document is theirs to cancel (cupsd refuses it here).
                        Button {
                            visible: jobRow.modelData.user === root.backend.userName
                            push: true
                            text: qsTr("Cancel Printing")
                            Accessible.name: qsTr("Cancel the printing of “%1”").arg(jobRow.title)
                            onClicked: root.cancelJob(jobRow.modelData.id)
                        }
                    }
                }

                EmptyListRow {
                    visible: root.jobs.length === 0
                    text: root.jobsAnswered ? qsTr("Nothing is waiting to be printed") : qsTr("Reading the queue…")
                }
            }

            ErrorNote {
                system: root.system
                tag: "printerjobs.act"
            }

            ErrorNote {
                system: root.system
                tag: "printers.test.act"
            }

            Flow {
                width: parent.width
                spacing: Tokens.spacingSm

                Button {
                    push: true
                    text: qsTr("Print Test Page")
                    onClicked: root.printTestPage()
                }

                Button {
                    push: true
                    visible: root.now !== null && root.now.needsResume === true
                    text: qsTr("Resume")
                    onClicked: {
                        root.close();
                        root.resumeRequested(root.printer.name);
                    }
                }

                Button {
                    push: true
                    text: qsTr("Remove Printer…")
                    onClicked: {
                        root.close();
                        root.removeRequested(root.now);
                    }
                }
            }
        }
    }
}
