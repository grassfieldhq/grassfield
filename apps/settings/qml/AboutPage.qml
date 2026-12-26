pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Grassfield.Ui
import "SysInfo.js" as SysInfo
import "Displays.js" as Displays
import "General.js" as General

// General > About, the brand first (cahier des charges R-0.4, R-5.3.2; UI audit of 2026-12-09, 5.10, which retired the picture
// of a computer with its model name as the title): the Grassfield mark in the brand green and "Grassfield" in Fraunces at the
// page role, the version under them, the Grassfield artwork in the appearance's light; then the facts: the computer's name
// (editable: hostname1 through polkit, ADR-0030; not shown until hostname1 has named it), the computer's model, processor,
// graphics and memory; the components Grassfield runs on; the displays; the start-up disk; Licences… (LicencesSheet). Copy puts the
// facts of the page in the clipboard as text, for a request for help. Read once when the page opens; the name again after a change.
SettingsPage {
    id: root

    required property var backend
    required property var system

    // Licences…: Main.qml opens LicencesSheet.
    signal licencesRequested

    title: qsTr("About")
    heading: qsTr("Grassfield")
    headingDetail: qsTr("Version %1").arg(root.backend.appVersion)
    headingMark: "grassfield-logo"
    // The brand green of the appearance, whatever accent is chosen (ADR-0040 ID-11, IQ-B1 B), as the About window's mark.
    headingMarkColor: Appearance.dark ? Tokens.colorDark.accent : Tokens.colorLight.accent

    property var info: ({})
    property var host: null
    property var screens: []
    property var volume: null
    // The name sent to hostname1 has no answer yet (the polkit dialog may be up): held by the Backend, so a visit while it is
    // up shows it too and cannot send a second one.
    readonly property bool waiting: (root.backend.pendingActions ?? {})["host.act"] !== undefined

    // The installed versions from `pacman -Q`, as queries off the GUI thread (review of ce69dc6): {package: version, "" when it
    // is not installed} for each answer so far.
    property var versions: ({})
    readonly property var packages: ["hyprland", "quickshell", "quickshell-git"]

    function collect(): var {
        const osRelease = SysInfo.osReleaseText(path => root.backend.readText(path));
        return {
            omarchy: SysInfo.osReleaseValue(osRelease, "VERSION_ID") || SysInfo.osLabel(osRelease)
        };
    }

    // The first of `pkgs` installed; "" while pacman has not answered for all of them, "Unknown" when none is installed.
    function versionText(pkgs: var): string {
        let pending = false;
        for (const pkg of pkgs) {
            if (root.versions[pkg] === undefined)
                pending = true;
            else if (root.versions[pkg] !== "")
                return root.versions[pkg];
        }
        return pending ? "" : root.unknown;
    }

    // Processor, memory and graphics, as the About This Computer window shows them.
    readonly property AboutFacts facts: AboutFacts {
        backend: root.backend
    }

    // Decimal units, as disks are sold ("210.39 GB").
    function diskText(bytes: real): string {
        return Qt.locale().formattedDataSize(bytes, 2, Locale.DataSizeSIFormat);
    }

    // "27-inch (2560 × 1440)", or the resolution alone when the display gives no size.
    function displayText(s: var): string {
        const pixels = qsTr("%1 × %2").arg(s.pixelWidth).arg(s.pixelHeight);
        const inches = General.diagonalInches(s.physicalWidth, s.physicalHeight);
        return inches > 0 ? qsTr("%1-inch (%2)").arg(Qt.locale().toString(inches, "f", inches % 1 === 0 ? 0 : 1)).arg(pixels) : pixels;
    }

    // The page's facts, a line each ("Grassfield: 1.0.0"), what a request for help needs; never the computer's name.
    function factsText(): string {
        const rows = [[qsTr("Grassfield"), root.backend.appVersion], [qsTr("Omarchy"), root.info.omarchy || root.unknown], [qsTr("Hyprland"), root.versionText(["hyprland"])],
            [qsTr("Quickshell"), root.versionText(["quickshell", "quickshell-git"])], [qsTr("Qt"), root.backend.qtVersion], [qsTr("Computer"), General.modelName(root.host)],
            [qsTr("Processor"), root.facts.processor || root.unknown], [qsTr("Graphics card"), root.facts.graphics || root.unknown], [qsTr("Memory"), root.facts.memory || root.unknown]]
            .concat(root.screens.map(s => [qsTr("Display"), (s.model !== "" ? s.model : s.name) + ", " + root.displayText(s)]))
            .concat(root.volume !== null ? [[qsTr("Storage"), qsTr("%1 available of %2").arg(root.diskText(root.volume.available)).arg(root.diskText(root.volume.total))]] : []);
        return rows.filter(r => r[1] !== "").map(r => qsTr("%1: %2", "a fact about the computer: its value").arg(r[0]).arg(r[1])).join("\n") + "\n";
    }

    property bool copied: false

    function copyFacts(): void {
        clipboard.text = root.factsText();
        clipboard.selectAll();
        clipboard.copy();
        root.copied = true;
        copiedNote.restart();
    }

    // The clipboard's door in QML: a text nobody sees.
    TextEdit {
        id: clipboard
        visible: false
        textFormat: TextEdit.PlainText
    }

    Timer {
        id: copiedNote
        interval: Tokens.settingsCopiedNoteMs
        onTriggered: root.copied = false
    }

    // Create Diagnostic Report… (ADR-0053): "" | running | done | failed, and the file it wrote.
    property string reportState: ""
    property string reportFile: ""

    function createReport(): void {
        if (root.reportState === "running")
            return;
        if (root.system.act("diagnostic report", General.REPORT_ARGV, "report.act")) {
            root.reportFile = "";
            root.reportState = "running";
        }
    }

    function rename(text: string): void {
        const current = General.computerName(root.host);
        const wanted = text.trim();
        if (wanted === current || !General.validComputerName(wanted)) {
            nameField.text = current;
            return;
        }
        if (!root.system.act("computer name", General.hostSetName(wanted), "host.act"))
            nameField.text = current;
    }

    Component.onCompleted: {
        root.info = root.collect();
        for (const pkg of root.packages)
            root.backend.readOnlyQuery(["pacman", "-Q", pkg], "about.pacman." + pkg, Tokens.settingsAboutQueryTimeout, true);
        const displays = root.backend.readText(root.backend.displaysStateFile);
        root.screens = Displays.withModes(root.backend.screens(), displays.ok ? Displays.parseState(displays.text) : null);
        root.volume = General.startupVolume(root.backend.volumes());
        root.system.queryBus("host.state", "host.state");
    }

    Connections {
        target: root.backend

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "host.state") {
                root.host = ok ? General.parseHost(output) : null;
                if (!nameField.activeFocus)
                    nameField.text = General.computerName(root.host);
            } else if (tag === "host.act") {
                root.system.queryBus("host.state", "host.state");
            } else if (tag === "report.act") {
                const path = ok ? General.reportPath(output) : "";
                root.reportFile = path;
                root.reportState = path !== "" ? "done" : "failed";
                // Files shows it, selected in its folder (in the session's language: Backend.launch), when it is in the home.
                if (General.revealable(path, root.backend.homeDir))
                    root.system.launch("show the diagnostic report", General.revealArgv(path));
            } else if (tag.startsWith("about.pacman.")) {
                const answered = Object.assign({}, root.versions);
                answered[tag.slice("about.pacman.".length)] = ok ? SysInfo.pacmanVersion(output) : "";
                root.versions = answered;
            }
        }
    }

    readonly property string unknown: qsTr("Unknown")

    // The brand's picture (R-0.4): the Grassfield artwork in the appearance's light, a band as wide as the groups with the
    // picture's corner (docs/design-system.md section 6.1), where a picture of the computer stood.
    Item {
        id: artBand
        objectName: "aboutArtwork"
        width: parent.width
        height: Tokens.settingsAboutArtHeight
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            // The mask's edge is smoothed, not cut at a threshold (audit 2, A2b-16: steps in the corners at 1.5).
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
            maskSource: artMask
        }
        Accessible.ignored: true

        GrassfieldArtwork {
            anchors.fill: parent
            variant: WallpaperConfig.artworkVariantFor("grassfield", "automatic", Appearance.dark, "")
        }
    }

    Rectangle {
        id: artMask
        visible: false
        layer.enabled: true
        width: artBand.width
        height: artBand.height
        radius: Tokens.radiusArtwork
    }

    SettingsGroup {
        footnote: root.system.errors["host.act"] !== undefined ? qsTr("The name could not be changed: %1.").arg(root.system.errors["host.act"]) : ""

        // Not shown before hostname1 has named the computer (UI audit of 2026-12-09, 5.10: an empty Name row).
        SettingsRow {
            visible: root.host !== null
            title: qsTr("Name")
            subtitle: root.waiting ? qsTr("Waiting for permission…") : ""

            // The name reads as text and becomes a field while it is edited; Return or leaving it applies, Escape gives the
            // name back.
            TextField {
                id: nameField
                width: Math.min(Tokens.settingsGroupLabelWidth * 2, Math.max(Tokens.settingsGroupLabelWidth, contentWidth + leftPadding + rightPadding))
                horizontalAlignment: TextInput.AlignRight
                fieldColor: activeFocus ? (Appearance.dark ? Appearance.withAlpha(Appearance.colors.fill, Appearance.fillOpacity) : Appearance.colors.windowBackground) : "transparent"
                fieldBorder: activeFocus && !Appearance.dark
                // At rest the name lines up with the values of the other rows.
                leftPadding: activeFocus ? Tokens.spacingSm : 0
                rightPadding: activeFocus ? Tokens.spacingSm : 0
                maximumLength: 64
                enabled: root.host !== null && !root.waiting
                accessibleName: qsTr("Computer name")
                onAccepted: root.rename(text)
                onActiveFocusChanged: if (!activeFocus)
                    root.rename(text)
                Keys.onEscapePressed: {
                    text = General.computerName(root.host);
                    focus = false;
                }
            }
        }
        // The model hostname1 names (firmware placeholders dropped): a fact among the others, not a title.
        SettingsRow {
            visible: valueText !== ""
            title: qsTr("Computer")
            valueText: General.modelName(root.host)
        }
        SettingsRow {
            title: qsTr("Processor")
            valueText: root.facts.processor || root.unknown
        }
        SettingsRow {
            title: qsTr("Graphics card")
            valueText: root.facts.graphics || root.unknown
        }
        SettingsRow {
            title: qsTr("Memory")
            valueText: root.facts.memory || root.unknown
        }
    }

    SettingsGroup {
        caption: qsTr("Software")

        SettingsRow {
            title: qsTr("Omarchy")
            valueText: root.info.omarchy || root.unknown
        }
        SettingsRow {
            title: qsTr("Hyprland")
            valueText: root.versionText(["hyprland"])
        }
        SettingsRow {
            title: qsTr("Quickshell")
            valueText: root.versionText(["quickshell", "quickshell-git"])
        }
        SettingsRow {
            title: qsTr("Qt")
            valueText: root.backend.qtVersion
        }
    }

    SettingsGroup {
        caption: qsTr("Displays")
        visible: root.screens.length > 0

        Repeater {
            model: root.screens

            SettingsRow {
                required property var modelData
                title: modelData.model !== "" ? modelData.model : modelData.name
                symbol: "display"
                valueText: root.displayText(modelData)
            }
        }
    }

    SettingsGroup {
        caption: qsTr("Storage")
        visible: root.volume !== null

        SettingsRow {
            title: root.volume && root.volume.name !== "" ? root.volume.name : qsTr("Start-up Disk")
            symbol: "drive"
            valueText: root.volume ? qsTr("%1 available of %2").arg(root.diskText(root.volume.available)).arg(root.diskText(root.volume.total)) : ""
        }
    }

    SettingsGroup {
        SettingsRow {
            objectName: "copyRow"
            title: qsTr("About this computer")
            subtitle: root.copied ? qsTr("Copied: paste it where you ask for help.") : qsTr("The versions and the parts of this page, as text.")

            Button {
                push: true
                text: qsTr("Copy")
                Accessible.name: qsTr("Copy the facts about this computer")
                onClicked: root.copyFacts()
            }
        }

        SettingsRow {
            objectName: "licencesRow"
            title: qsTr("Licences")
            subtitle: qsTr("Grassfield’s own, and those of the typefaces, icons, pictures and software it uses.")
            navigation: true
            onClicked: root.licencesRequested()
        }
    }

    // At the end of About, the report a beta tester attaches (ADR-0053): one private file in the Downloads folder, shown in
    // Files; nothing is sent.
    SettingsGroup {
        visible: root.backend.reportTool === true || root.system.dev === true

        SettingsRow {
            title: qsTr("Diagnostic Report")
            subtitle: root.reportState === "running" ? qsTr("Creating the report…")
                : root.reportState === "done" ? qsTr("Saved as “%1”.").arg(General.reportName(root.reportFile))
                : root.reportState === "failed" ? qsTr("The report could not be created.")
                : qsTr("Saves a report about this computer to your Downloads folder. Nothing is sent: you decide whether to share it.")

            Button {
                push: true
                text: qsTr("Create Diagnostic Report…")
                enabled: root.reportState !== "running"
                onClicked: root.createReport()
            }
        }
    }

    DevNote {
        system: root.system
    }
}
