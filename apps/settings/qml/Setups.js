.pragma library

// Pure logic of the Omarchy capabilities Settings shows and sets up (ADR-0045 OC-5 to OC-10): the exact commands, the parsers of
// their answers and the states the panes show. No I/O here: the panes read through the Backend (readText, readOnlyQuery,
// busQuery, hasCommand) and act through SystemService.
//   Root goes through Omarchy's floating terminal, as Omarchy's own menu does (OC-0.4), and only where no system service has a
//   polkit action of its own (OC-0.7): each id of TERMINAL is one exact argument vector of apps/settings/src/systemguard.cpp
//   isLaunch (tst_settingssetups.qml reads that file and checks every one). The pane's sheet (TerminalSetupSheet.qml) says
//   what will happen and why a terminal opens before anything starts.
//   Remote Login's switch, the disk password and the fingerprints are native (systembus.h ssh.enable, disk.passphrase,
//   fprint.*); Omarchy's terminal stays for their first install only.

const LAUNCHER = "omarchy-launch-floating-terminal-with-presentation";

// id -> the Omarchy command run alone in Omarchy's floating terminal (the argv of default/omarchy/omarchy-menu.jsonc where the
// menu has the action; hibernation and dictation's model have none there: Omarchy runs them at install or from its bar).
var TERMINAL = {
    "fingerprint-setup": "omarchy-setup-security-fingerprint",
    "fingerprint-remove": "omarchy-remove-security-fingerprint",
    "fido2-setup": "omarchy-setup-security-fido2",
    "fido2-remove": "omarchy-remove-security-fido2",
    "sshd-setup": "omarchy-setup-security-sshd",
    "drive-password": "omarchy-drive-password",
    "hibernation-setup": "omarchy-hibernation-setup",
    "hibernation-remove": "omarchy-hibernation-remove",
    "dictation-setup": "omarchy-voxtype-install",
    "dictation-remove": "omarchy-voxtype-remove",
    // VPN: NetworkManager's OpenVPN plug-in. Network > Firewall: ufw, which Omarchy installs and only root starts.
    "openvpn-setup": "omarchy-pkg-add networkmanager-openvpn",
    "firewall-on": "sudo ufw enable",
    // Sharing > Share the Connection: NetworkManager needs dnsmasq to give the devices their addresses (the firewall: sharedArgv).
    "hotspot-setup": "omarchy-pkg-add dnsmasq",
    // Displays > Turn the picture with the computer: what reads the sensor.
    "rotation-setup": "omarchy-pkg-add iio-sensor-proxy",
    // Displays > Wireless display: the program that speaks to the televisions, and the one it needs for AirPlay (ADR-0118). The first is
    // Grassfield's own package, by its name: pacman would take another repository's "cast-helper" before one that provides it.
    "wireless-setup": "omarchy-pkg-add grassfield-cast-helper",
    "airplay-setup": "omarchy-pkg-add doubletake",
    // Accessibility > Keyboard > On-screen keyboard.
    "osk-setup": "omarchy-pkg-add squeekboard",
    // Backups > Add a Place…: what reaches a shared folder, a WebDAV server or a cloud (ADR-0104 section 8).
    "rclone-setup": "omarchy-pkg-add rclone",
    // Windows > Compositor Extension: what builds it.
    "extension-tools": "omarchy-pkg-add cmake gcc make pkgconf hyprwayland-scanner lua wayland-protocols",
    // Updates > Firmware (audit 2, A11-41).
    "firmware": "omarchy-update-firmware",
    // Updates and Backups, while the computer runs from a snapshot (ADR-0105): Omarchy's restore of the system.
    "snapshot-restore": "omarchy-snapshot restore",
    // Keyboard > Input Sources: Omarchy's input methods (Grassfield.Ui InputMethods.METHODS; its command installs the engine, adds it to
    // fcitx5 and the fonts that go with it).
    "input-mozc": "omarchy-setup-input mozc",
    "input-pinyin": "omarchy-setup-input pinyin",
    "input-chewing": "omarchy-setup-input chewing",
    "input-cangjie5": "omarchy-setup-input cangjie5",
    "input-hangul": "omarchy-setup-input hangul"
};

// Omarchy 4.5 renamed the two dictation commands (omarchy-install-dictation-voxtype, omarchy-remove-dictation-voxtype: the old
// names are gone there); 4.0.6 has only the old ones. launchArgv takes the new name only where it is installed, else the id's name
// in TERMINAL: both pairs are fixed names of systemguard.cpp's inTerminal list, never composed from anything else.
var TERMINAL_45 = {
    "dictation-setup": "omarchy-install-dictation-voxtype",
    "dictation-remove": "omarchy-remove-dictation-voxtype"
};

// Omarchy 4.6 renamed the security setups: setup and removal are one command with --disable for removal, and the fingerprint
// setup's terminal form is --terminal. Older trees have only the TERMINAL names. Each value is one exact argument to the
// launcher, and all are fixed strings of systemguard.cpp's inTerminal list.
var TERMINAL_46 = {
    "fingerprint-setup": "omarchy-security-fingerprint --terminal",
    "fingerprint-remove": "omarchy-security-fingerprint --disable",
    "fido2-setup": "omarchy-security-fido2",
    "fido2-remove": "omarchy-security-fido2 --disable",
    "sshd-setup": "omarchy-security-sshd"
};

// The program a command string names: the first space-separated word, for hasCommand, which takes a plain name.
function executable(command) {
    return String(command).split(" ")[0];
}

// Dictation's Language Model…: Omarchy's command opens its floating terminal itself (`voxtype setup model`, whose model picker
// is interactive); wrapped in the launcher it would open two terminals.
var MODEL = ["omarchy-voxtype-model"];

// The argument vector Settings launches for a setup id, null for anything else. has(name) says whether an Omarchy command is
// installed (Backend.hasCommand); without it the 4.0.6 name is used.
function launchArgv(id, has) {
    if (id === "dictation-model")
        return MODEL.slice();
    if (Object.prototype.hasOwnProperty.call(TERMINAL, id)) {
        if (has && Object.prototype.hasOwnProperty.call(TERMINAL_46, id) && has(executable(TERMINAL_46[id])))
            return [LAUNCHER, TERMINAL_46[id]];
        if (has && Object.prototype.hasOwnProperty.call(TERMINAL_45, id) && has(TERMINAL_45[id]))
            return [LAUNCHER, TERMINAL_45[id]];
        return [LAUNCHER, TERMINAL[id]];
    }
    return null;
}

// ---- The shared connection and the firewall (Sharing; ADR-0095) -----------------------------------------------------------------
// ufw refuses what the devices of a shared connection ask of this computer (an address, names) and what they send on, unless told. A rule
// names the card that shares, the interface that has the internet and the addresses NetworkManager gives (10.42.x.0), so nothing else comes
// through; it carries a comment of ours, by which the page finds it again in ufw's own file, readable by everyone.
const SHARED_NET = "10.42.0.0/16";
const SHARED_COMMENT = "grassfield-shared-connection";
const INTERFACE = /^[A-Za-z0-9_][A-Za-z0-9_.-]{0,14}$/;

// The commands that add the rules of `way` ({card, out}), or take them away. `out` "": only the two of the card.
function sharedRules(way, away) {
    const verb = away ? "delete allow" : "allow", mark = away ? "" : " comment " + SHARED_COMMENT;
    const rules = ["sudo ufw " + verb + " in on " + way.card + " proto udp to any port 67" + mark, "sudo ufw " + verb + " in on " + way.card + " from " + SHARED_NET + " to any port 53" + mark];
    if (way.out !== "")
        rules.push("sudo ufw route " + verb + " in on " + way.card + " out on " + way.out + " from " + SHARED_NET + mark);
    return rules;
}

// The argument vector that takes away the ways in `away`, then opens `way` (null: opens none); null when there is nothing to do or an
// interface has a name that is none (systemguard.cpp isSharedConnectionRules).
function sharedArgv(away, way) {
    const named = w => INTERFACE.test(w.card) && (w.out === "" || INTERFACE.test(w.out));
    if (!away.every(named) || (way !== null && (!named(way) || way.out === "" || way.out === way.card)))
        return null;
    const rules = away.reduce((all, w) => all.concat(sharedRules(w, true)), []).concat(way === null ? [] : sharedRules(way, false));
    return rules.length === 0 ? null : [LAUNCHER, rules.join(" && ")];
}

// The ways our rules open now, from /etc/ufw/user.rules (its "### tuple ###" lines): [{card, out, whole}]. `whole`: the three rules are
// there. A card with no way out of its own left has out "".
function sharedWays(text) {
    const mark = SHARED_COMMENT.split("").map(c => c.charCodeAt(0).toString(16)).join("");
    const ports = {}, ways = [];
    for (const line of String(text).split("\n")) {
        const m = /^### tuple ### (route:)?allow (\S+) (\S+) \S+ \S+ \S+ in_([^\s!]+)(?:!out_(\S+))? comment=([0-9a-f]+)$/.exec(line);
        if (m === null || m[6] !== mark)
            continue;
        if (m[1] === undefined)
            ports[m[4]] = (ports[m[4]] || []).concat([m[3]]);
        else if (m[5] !== undefined)
            ways.push({card: m[4], out: m[5]});
    }
    for (const card in ports) {
        if (!ways.some(w => w.card === card))
            ways.push({card: card, out: ""});
    }
    return ways.map(w => ({card: w.card, out: w.out, whole: w.out !== "" && ["67", "53"].every(p => (ports[w.card] || []).indexOf(p) >= 0)}));
}

// The read-only queries (systemguard.cpp isReadOnlyQuery; Backend.readOnlyQuery holds them to that list in every session).
var QUERY = {
    fingerprintReader: ["omarchy-hw-fingerprint"],
    hibernation: ["omarchy-hibernation-available"],
    blockDevices: ["lsblk", "-J", "-o", "NAME,TYPE,FSTYPE,MOUNTPOINTS"],
    networkQr: ["omarchy-network-qr", "--meta"]
};

// Files read as text (read-only; never written by Settings).
var FILES = {
    // Omarchy's PAM edits (omarchy-setup-security-fingerprint, omarchy-setup-security-fido2).
    pamSudo: "/etc/pam.d/sudo",
    pamPolkit: "/etc/pam.d/polkit-1",
    pamLockFingerprint: "/etc/pam.d/omarchy-lock-fingerprint",
    // omarchy-setup-security-fido2's registration file: one per system, root's, readable by everyone (mode 644).
    fido2Keys: "/etc/fido2/fido2",
    // omarchy-setup-security-sshd writes it once a key is authorized (password logins off): Omarchy's setup has run.
    sshdHardening: "/etc/ssh/sshd_config.d/10-omarchy-hardening.conf",
    // The kernel can hibernate (omarchy-hibernation-available's and -setup's first test).
    imageSize: "/sys/power/image_size",
    // The sleep states the kernel offers; Omarchy 4.5's omarchy-hibernation-available (and 4.0.6's kernel) leave "disk" out of it
    // when a hibernate would be refused (lockdown, nohibernate, secretmem, a CXL device).
    sleepStates: "/sys/power/state",
    // ufw's own rules, root's, readable by everyone (mode 644 in Arch's package, which ufw keeps).
    ufwRules: "/etc/ufw/user.rules",
    // omarchy-hibernation-setup's marker, which -remove tests: the resume hook.
    resumeConf: "/etc/mkinitcpio.conf.d/omarchy_resume.conf"
};

// ---- Remote Login (OC-7) -------------------------------------------------------------------------------------------

// Remote Login reads On when the server starts with the computer (unit file "enabled") or runs now (started another way: by
// hand, "enabled-runtime", a link): the switch then turns it off (security review of ADR-0045, L-3).
function remoteLoginOn(sharing) {
    return sharing !== null && sharing !== undefined && (sharing.enabled || sharing.active);
}

// `sharing.state` (systembus.h sharingState): {installed, enabled (unit file state "enabled"), active}; null when not that.
function parseSharing(text) {
    let j;
    try {
        j = JSON.parse(String(text));
    } catch (e) {
        return null;
    }
    if (j === null || typeof j !== "object" || typeof j.installed !== "boolean" || typeof j.unitFileState !== "string")
        return null;
    return {installed: j.installed, enabled: j.unitFileState === "enabled", active: j.active === true};
}

// What the switch does: "native" (systemd turns sshd on and off), or "terminal" (Omarchy's first setup: it installs OpenSSH,
// opens the firewall's SSH port and authorizes a key; without it, Omarchy's firewall denies incoming connections and no key
// may log in), or "" while the state is not known. Turning off is always native once the service is there.
function remoteLoginRoute(sharing, hardened, on) {
    if (sharing === null || sharing === undefined)
        return "";
    if (!sharing.installed)
        return "terminal";
    if (!on)
        return "native";
    return hardened ? "native" : "terminal";
}

// "ssh alex@alexs-laptop": the command another computer types (Omarchy's own words at the end of its setup:
// `ssh $USER@$(hostname)`). "" without a user or a host name; a name with a space or a control character is not shown.
function sshCommand(user, host) {
    const u = String(user || "");
    const h = String(host || "");
    if (u === "" || h === "" || /[\s\x00-\x1f\x7f]/.test(u + h))
        return "";
    return "ssh " + u + "@" + h;
}

// ---- Disk Encryption (OC-8) ----------------------------------------------------------------------------------------

// lsblk -J -o NAME,TYPE,FSTYPE,MOUNTPOINTS: whether the root file system lies on a LUKS device. {known, encrypted, device}:
// known false when the text is not lsblk's JSON or no device holds "/". The LUKS device is the nearest parent (or the
// device itself) whose FSTYPE is crypto_LUKS; `device` is its name ("nvme0n1p2").
function rootEncryption(text) {
    const none = {known: false, encrypted: false, device: ""};
    let j;
    try {
        j = JSON.parse(String(text));
    } catch (e) {
        return none;
    }
    if (j === null || typeof j !== "object" || !Array.isArray(j.blockdevices))
        return none;
    let found = null;
    const walk = (nodes, chain, depth) => {
        if (!Array.isArray(nodes) || depth > 16 || found !== null)
            return;
        for (const n of nodes) {
            if (n === null || typeof n !== "object")
                continue;
            const here = chain.concat([n]);
            const mounts = Array.isArray(n.mountpoints) ? n.mountpoints : [n.mountpoint];
            if (mounts.indexOf("/") >= 0) {
                found = here;
                return;
            }
            walk(n.children, here, depth + 1);
        }
    };
    walk(j.blockdevices, [], 0);
    if (found === null)
        return none;
    for (let i = found.length - 1; i >= 0; i--) {
        if (found[i].fstype === "crypto_LUKS")
            return {known: true, encrypted: true, device: typeof found[i].name === "string" ? found[i].name : ""};
    }
    return {known: true, encrypted: false, device: ""};
}

// `disk.state` (systembus.h diskState): {encrypted, device}; null when not that (UDisks2 did not answer: the page then offers
// Omarchy's terminal for the password).
function parseDisk(text) {
    let j;
    try {
        j = JSON.parse(String(text));
    } catch (e) {
        return null;
    }
    if (j === null || typeof j !== "object" || typeof j.encrypted !== "boolean")
        return null;
    return {encrypted: j.encrypted, device: typeof j.device === "string" ? j.device : ""};
}

// Change Password… opens the native sheet when UDisks2 found the root file system's LUKS device, else Omarchy's terminal.
function passwordRoute(disk) {
    return disk !== null && disk !== undefined && disk.encrypted ? "native" : "terminal";
}

// The sheet's rule: the button acts once the current password is typed and the new one twice the same, at most 512
// characters each (cryptsetup's limit for a typed passphrase; systembus.cpp refuses anything else).
function passwordsReady(current, next, verify) {
    const c = String(current || ""), n = String(next || ""), v = String(verify || "");
    return c !== "" && n !== "" && n === v && c.length <= 512 && n.length <= 512 && c.indexOf("\u0000") < 0 && n.indexOf("\u0000") < 0;
}

// The keyboard layout the start-up disk's password is typed with (security review of ADR-0045, L-2): the console's, from
// /etc/vconsole.conf, whose KEYMAP Omarchy's initramfs loads before it asks for the password (systemd writes XKBLAYOUT beside
// it, the same layout under its XKB name). {keymap, layout, variant}: keymap as written ("fr-latin9"; "" when absent), layout and
// variant XKBLAYOUT's and XKBVARIANT's first, else KEYMAP's name up to its first "-" ("fr-latin9" -> "fr"), else "us".
function startupLayout(vconsoleText) {
    const value = key => {
        for (const line of String(vconsoleText || "").split("\n")) {
            const m = /^\s*([A-Za-z_]+)\s*=\s*"?([^"#\s]*)"?/.exec(line);
            if (m && m[1] === key)
                return m[2];
        }
        return "";
    };
    const keymap = value("KEYMAP");
    const xkb = value("XKBLAYOUT").split(",")[0];
    const variant = value("XKBVARIANT").split(",")[0];
    const fromKeymap = keymap.split("-")[0];
    const name = s => /^[a-z]{2,8}$/.test(s);
    if (name(xkb))
        return {keymap: keymap, layout: xkb, variant: /^[A-Za-z0-9_-]{1,40}$/.test(variant) ? variant : ""};
    return {keymap: keymap, layout: name(fromKeymap) ? fromKeymap : "us", variant: ""};
}

// Whether the input source in use (`current`: the first of Settings > Keyboard's sources, {layout, variant}) types otherwise
// than the start-up layout: a password chosen with it may not be typeable when the computer starts.
function layoutDiffers(startup, current) {
    if (!startup || !current)
        return false;
    return current.layout !== startup.layout || (current.variant || "") !== (startup.variant || "");
}

// ---- Hibernation (OC-9) --------------------------------------------------------------------------------------------

// "unsupported" (the kernel cannot hibernate, or Omarchy's setup is not there), "off", "on" (Omarchy's
// omarchy-hibernation-available said yes) or "incomplete" (Omarchy's resume hook is there, but the swap is too small or
// missing: available said no).
// sleepStates is the text of /sys/power/state, or null/undefined when it cannot be read (then it says nothing); a readable list
// without "disk" means the kernel refuses to hibernate whatever Omarchy sets up (Omarchy 4.5's available says no then too).
function hibernationState(imageSizeExists, setupInstalled, resumeConfText, available, sleepStates) {
    if (!imageSizeExists || !setupInstalled)
        return "unsupported";
    if (typeof sleepStates === "string" && sleepStates.trim() !== "" && sleepStates.trim().split(/\s+/).indexOf("disk") < 0)
        return "unsupported";
    if (available === true)
        return "on";
    return /^HOOKS\+=\(resume\)$/m.test(String(resumeConfText || "")) ? "incomplete" : "off";
}

// ---- Fingerprint & Security Key (OC-6) -----------------------------------------------------------------------------

// A PAM file's active lines that load `module` (comments dropped).
function pamUses(text, module) {
    return String(text || "").split("\n").some(line => {
        const l = line.replace(/#.*$/, "").trim();
        return l !== "" && l.split(/\s+/).indexOf(module) >= 0;
    });
}

// Where Omarchy's setups turned each one on, read from the files they edit: {lock, admin, sudo}. The fingerprint is used by
// the lock screen through Omarchy's PAM service omarchy-lock-fingerprint (`lockFingerprint`: that file exists), by
// administrator prompts (polkit-1) and by sudo; the security key by administrator prompts and sudo only.
function fingerprintUse(sudoText, polkitText, lockFingerprint) {
    return {lock: lockFingerprint === true, admin: pamUses(polkitText, "pam_fprintd.so"), sudo: pamUses(sudoText, "pam_fprintd.so")};
}

function securityKeyUse(sudoText, polkitText) {
    return {lock: false, admin: pamUses(polkitText, "pam_u2f.so"), sudo: pamUses(sudoText, "pam_u2f.so")};
}

function anyUse(use) {
    return use.lock || use.admin || use.sudo;
}
