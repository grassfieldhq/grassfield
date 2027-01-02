import QtQuick
import Grassfield.Ui
import "Dictation.js" as Dictation
import "Setups.js" as Setups

// The sheet before a setup that only Omarchy's terminal can do (ADR-0045 OC-0.4, OC-0.7: installing a package, editing the
// system's sign-in rules, the FIDO2 key's registration, the hibernation swap file and start-up files): what Omarchy's command
// will do, and why a Terminal window opens, so the person knows what happens before giving the password. Open
// Terminal starts the exact command (Setups.launchArgv, systemguard.cpp isLaunch) through SystemService, so never in a dev
// session; the pane reads its state again when Settings is active again (the terminal closed).
Sheet {
    id: root

    required property var system
    required property var backend
    property string setupId: ""
    // For the shared connection's way through the firewall: {away: the ways to take away, way: the one to open or null, source: the name of
    // the connection that has the internet} (Setups.js sharedArgv).
    property var shared: null

    // The setup started (the pane may say that it waits for the terminal).
    signal launched(string setupId)

    // The session's language when it is not English (KeyboardPage.qml): Voxtype lists the models that understand English only beside the others.
    readonly property string spoken: Dictation.spoken(root.backend.entryLanguage || Qt.uiLanguage || Qt.locale().name)
    readonly property string inputText: qsTr("Omarchy installs the input method in a Terminal window and asks for your password there. Then Ctrl+Space changes from your keyboard to it and back, and the menu bar shows which one is in use.")

    readonly property var texts: ({
            "fingerprint-setup": {title: qsTr("Set Up Fingerprint"),
                message: qsTr("Omarchy installs the fingerprint reader’s driver, enrols your right index finger and turns fingerprint on for the lock screen, administrator prompts and sudo. It runs in a Terminal window because it installs software and changes how this computer checks who you are; it asks for your password there.")},
            "fingerprint-remove": {title: qsTr("Remove Fingerprint Setup"),
                message: qsTr("Omarchy turns fingerprint off for the lock screen, administrator prompts and sudo, and removes the reader’s driver. It runs in a Terminal window and asks for your password there.")},
            "fido2-setup": {title: qsTr("Set Up Security Key"),
                message: qsTr("Omarchy installs the security key tools, registers the key you plug in and touch, and turns it on for administrator prompts and sudo. It runs in a Terminal window because it installs software and changes how this computer checks who you are; it asks for your password there.")},
            "fido2-remove": {title: qsTr("Remove Security Key"),
                message: qsTr("Omarchy turns the security key off for administrator prompts and sudo, deletes its registration and removes the security key tools. It runs in a Terminal window and asks for your password there.")},
            "sshd-setup": {title: qsTr("Set Up Remote Login"),
                message: qsTr("Omarchy installs the SSH server if needed and starts it, opens the firewall’s SSH port, adds your public key (from GitHub or pasted) and turns password logins off. It runs in a Terminal window because it asks for your key there. Afterwards the switch turns Remote Login on and off here.")},
            "drive-password": {title: qsTr("Change Disk Password"),
                message: qsTr("The disk service does not answer, so Omarchy changes the start-up disk’s password in a Terminal window: it asks for the new password twice, then for the current one.")},
            "hibernation-setup": {title: qsTr("Set Up Hibernation"),
                message: qsTr("Omarchy makes a swap file as large as the memory on the start-up disk, adds it to the start-up settings and rebuilds the start-up files. It runs in a Terminal window, asks before it starts and offers to restart at the end.")},
            "hibernation-remove": {title: qsTr("Remove Hibernation"),
                message: qsTr("Omarchy removes the swap file and the hibernation settings, then rebuilds the start-up files. It runs in a Terminal window and asks before it starts.")},
            "dictation-setup": {title: qsTr("Set Up Dictation"),
                message: qsTr("Omarchy installs Voxtype and its speech model, about 150 MB, in a Terminal window. Speech is recognised on this computer: nothing is sent elsewhere.")},
            "dictation-model": {title: qsTr("Choose a Speech Model"),
                message: qsTr("Voxtype lists its speech models in a Terminal window: larger ones recognise more and are slower. The one you choose is downloaded and used from then on.")
                    + (root.spoken !== "" ? " " + qsTr("For %1, choose one whose name does not end in “.en”, such as base or small.", "%1: a language's own name")
                        .arg(Qt.locale(root.spoken).nativeLanguageName || root.spoken) : "")},
            "dictation-remove": {title: qsTr("Remove Dictation"),
                message: qsTr("Omarchy stops Voxtype and removes it with its speech models and settings, in a Terminal window.")},
            "openvpn-setup": {title: qsTr("Install OpenVPN"),
                message: qsTr("OpenVPN files need one more piece of software. Omarchy installs it in a Terminal window and asks for your password there. Then add the file again here.")},
            "input-mozc": {title: qsTr("Write in Japanese"), message: root.inputText},
            "input-pinyin": {title: qsTr("Write in Chinese"), message: root.inputText},
            "input-chewing": {title: qsTr("Write in Chinese"), message: root.inputText},
            "input-cangjie5": {title: qsTr("Write in Chinese"), message: root.inputText},
            "input-hangul": {title: qsTr("Write in Korean"), message: root.inputText},
            "hotspot-setup": {title: qsTr("Share the Connection"),
                message: qsTr("Sharing needs one more piece of software, the one that gives the other devices their addresses. Omarchy installs it in a Terminal window and asks for your password there. Then turn sharing on here.")},
            "hotspot-firewall": {title: qsTr("Let the Devices Through the Firewall"),
                message: qsTr("The firewall then lets through what comes in by the Wi-Fi card that shares (%1) and goes out by “%2” (%3): to the internet, and to the devices of that network. It also lets them ask this computer for an address and for names. Every other way stays refused. It stays so after you stop sharing, until you take it away here. A Terminal window opens and asks for your password.")
                    .arg(root.shared?.way?.card ?? "").arg(root.shared?.source ?? "").arg(root.shared?.way?.out ?? "")},
            "hotspot-firewall-off": {title: qsTr("Close the Way Through the Firewall"),
                message: qsTr("The firewall then refuses again what the shared connection was let through. Sharing still works, but the devices that join have no internet while the firewall is on. A Terminal window opens and asks for your password.")},
            "rotation-setup": {title: qsTr("Turn the Picture with the Computer"),
                message: qsTr("One more piece of software reads the sensor that knows how the computer is held. Omarchy installs it in a Terminal window and asks for your password there. Then turn the setting on here.")},
            "wireless-setup": {title: qsTr("Show the Picture on a Television"),
                message: qsTr("One more piece of software, grassfield-cast-helper, sends this computer’s picture to the televisions that speak Google Cast. Omarchy installs it in a Terminal window and asks for your password there. Then connect a wireless display here.")},
            "airplay-setup": {title: qsTr("Televisions without Google Cast"),
                message: qsTr("One more piece of software, doubletake, is needed for some of the televisions and boxes that do not speak Google Cast. Omarchy installs it in a Terminal window and asks for your password there.")},
            "osk-setup": {title: qsTr("Install the On-Screen Keyboard"),
                message: qsTr("Omarchy installs Squeekboard, a free keyboard for the screen, in a Terminal window and asks for your password there. Then turn it on here.")},
            "rclone-setup": {title: qsTr("Install rclone"),
                message: qsTr("Shared folders, WebDAV servers and clouds need one more piece of software, rclone. Omarchy installs it in a Terminal window and asks for your password there. Then add the place here.")},
            "extension-tools": {title: qsTr("Install the Tools"),
                message: qsTr("The window extension is built on this computer, with tools that are not installed. Omarchy installs them in a Terminal window and asks for your password there. Then press Repair here.")},
            "firmware": {title: qsTr("Update the Firmware"),
                message: qsTr("Omarchy looks for the updates that the makers of this computer’s parts offer, and asks before it installs them, in a Terminal window. Keep the computer plugged in and do not turn it off meanwhile. Some updates end with a restart.")},
            "snapshot-restore": {title: qsTr("Restore This System"),
                message: qsTr("Omarchy puts the system and its apps back for good to the snapshot this computer runs from; what was installed or updated since is lost. Your documents do not change. It runs in a Terminal window, which asks before it starts, and for your password.")},
            "firewall-on": {title: qsTr("Turn the Firewall On"),
                message: qsTr("The firewall then refuses the connections that other devices start; yours still work. Only an administrator can turn it on, so a Terminal window opens and asks for your password.")}
        })

    // The Omarchy command (or Omarchy's launcher) that is not installed, "" when all are (ADR-0045 OC-0.3: looked for when the
    // sheet opens; the sheet then says what is missing and starts nothing).
    property string missing: ""

    title: root.texts[root.setupId] ? root.texts[root.setupId].title : ""
    message: root.missing !== "" ? qsTr("This needs Omarchy’s “%1”, which is not installed on this computer.").arg(root.missing)
        : root.texts[root.setupId] ? root.texts[root.setupId].message : ""
    confirmText: qsTr("Open Terminal")
    confirmEnabled: root.missing === ""

    function argvFor(id: string): var {
        return root.shared !== null ? Setups.sharedArgv(root.shared.away, root.shared.way) : Setups.launchArgv(id, c => root.backend.hasCommand(c));
    }

    function openForShared(id: string, shared: var): void {
        root.shared = shared;
        root.present(id);
    }

    function openFor(id: string): void {
        root.shared = null;
        root.present(id);
    }

    function present(id: string): void {
        const argv = root.argvFor(id);
        if (argv === null || root.texts[id] === undefined)
            return;
        root.setupId = id;
        const absent = argv.find(c => !root.backend.hasCommand(Setups.executable(c)));
        root.missing = absent === undefined ? "" : Setups.executable(absent);
        root.open();
    }

    onAccepted: {
        const argv = root.argvFor(root.setupId);
        if (argv !== null && root.system.launch(root.setupId, argv))
            root.launched(root.setupId);
    }
}
