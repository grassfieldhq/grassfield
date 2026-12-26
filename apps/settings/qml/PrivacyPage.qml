pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui
import "Privacy.js" as Privacy
import "Setups.js" as Setups

// Privacy & Security (docs/audits/settings-parity-2026-10-26.md § Privacy & Security): the categories, each with how many
// applications hold it, in one form ("No apps", "1 app", "3 apps"). A row opens the category's sub-pane (open, Main.qml:
// PrivacyCategoryPage). Grassfield's categories are those the xdg-desktop-portal permission store keeps (ADR-0030): location, the
// camera, screenshots at any time, the wallpaper, running in the background, and the screens chosen once for screen sharing and
// remote desktop. A category no app can ask for on this system is not shown (audit 2, A2b-33). The store answers only the requests
// made to the portals: the footnote says whom it does not limit (apps that are not sandboxed). Then Disk Encryption
// (ADR-0045 OC-8, below). Not built: app categories, Full Disk Access and the rest of
// the security section.
SettingsPage {
    id: root

    required property var backend
    required property var system

    // Opens a sub-pane by its section id (Main.qml).
    signal open(string id)
    // Disk Encryption's Change Password…: Main.qml opens DiskPasswordSheet, or the terminal sheet (TerminalSetupSheet).
    signal diskPasswordRequested
    signal setupRequested(string id)

    title: qsTr("Privacy & Security")
    // What the pane holds, under its heading (the one pane header form; UI audit of 2026-12-09, 5.10).
    headingDetail: qsTr("Choose which apps may use your location and your camera, capture or share your screen, or stay open in the background.")

    // lsblk's answer (Setups.rootEncryption) and UDisks2's (disk.state: null when it did not answer).
    property var encryption: ({known: false, encrypted: false, device: ""})
    property var disk: null

    function readDisk(): void {
        root.backend.readOnlyQuery(Setups.QUERY.blockDevices, "privacy.disk");
        root.system.queryBus("disk.state", "privacy.udisks");
    }

    Component.onCompleted: root.readDisk()

    Connections {
        target: root.backend

        function onFinished(tag: string, ok: bool, output: string): void {
            if (tag === "privacy.disk")
                root.encryption = ok ? Setups.rootEncryption(output) : {known: false, encrypted: false, device: ""};
            else if (tag === "privacy.udisks")
                root.disk = ok ? Setups.parseDisk(output) : null;
        }
    }

    // "No apps", "1 app", "3 apps"; nothing until the store has answered.
    function countText(key: string): string {
        if (!grants.loaded || grants.error !== "")
            return "";
        const n = Privacy.count(grants.state, key);
        return n === 0 ? qsTr("No apps") : n === 1 ? qsTr("1 app") : qsTr("%n apps", "", n);
    }

    PrivacyState {
        id: grants
        backend: root.backend
        system: root.system
    }


    SettingsGroup {
        footnote: grants.error !== "" ? qsTr("The permissions cannot be read: %1.").arg(grants.error) : qsTr("Isolated apps (Flatpak, Snap) must ask before they do any of this. The other apps do not have to ask: these settings do not limit them.")

        Repeater {
            model: [{key: "location", section: "privacy-location", text: qsTr("Location Services"), glyph: "location"},
                {key: "camera", section: "privacy-camera", text: qsTr("Camera"), glyph: "camera"},
                {key: "screenshot", section: "privacy-screenshots", text: qsTr("Screenshots"), glyph: "capture-screen"},
                {key: "screencast", section: "privacy-screen-sharing", text: qsTr("Screen Sharing"), glyph: "screen-share"},
                {key: "remoteDesktop", section: "privacy-remote-desktop", text: qsTr("Remote Desktop"), glyph: "remote-desktop"},
                {key: "wallpaper", section: "privacy-wallpaper", text: qsTr("Wallpaper Changes"), glyph: "paintbrush"},
                {key: "background", section: "privacy-background", text: qsTr("Background Apps"), glyph: "background"}]
                .filter(c => !Privacy.portalMissing(grants.state, c.key))

            SettingsRow {
                id: category
                navigation: true
                required property var modelData
                title: category.modelData.text
                valueText: root.countText(category.modelData.key)
                symbol: category.modelData.glyph
                onClicked: root.open(category.modelData.section)
            }
        }
    }

    // Disk Encryption (ADR-0045 OC-8), in the Security section: whether the root file
    // system lies on a LUKS device (lsblk, read-only), and Change Password…: UDisks2's own password change in a sheet
    // (DiskPasswordSheet.qml) when UDisks2 found that device, else Omarchy's omarchy-drive-password in its terminal behind a
    // sheet that says why. Encryption cannot be turned on in place: the line says so, with no button.
    SettingsGroup {
        visible: root.encryption.known
        caption: qsTr("Security")

        SettingsRow {
            title: qsTr("Disk Encryption")
            symbol: "lock"
            subtitle: root.encryption.encrypted
                ? (root.encryption.device !== "" ? qsTr("On for the start-up disk (%1). Its password is asked when the computer starts.").arg(root.encryption.device)
                    : qsTr("On for the start-up disk. Its password is asked when the computer starts."))
                : qsTr("Off. The start-up disk is not encrypted, and encryption cannot be turned on in place: it is chosen when the system is installed.")

            Button {
                visible: root.encryption.encrypted
                push: true
                text: qsTr("Change Password…")
                Accessible.name: qsTr("Change the disk password")
                onClicked: Setups.passwordRoute(root.disk) === "native" ? root.diskPasswordRequested() : root.setupRequested("drive-password")
            }
        }
    }
}
