# ADR-0093: Grassfield Connect: phones and other computers

Status: **Proposed** · Date: 2026-12-26 · Decider: owner (questions at the end) · Number: 0093 (0078 to 0092 are taken on `main` or in
open pull requests) · Related: ADR-0008 and ADR-0052 (the bridge, its socket, In Progress), ADR-0034 (the clipboard history and
what it never records), ADR-0045 OC-13 (LocalSend), ADR-0074 (the In Progress capsule and its incoming call), ADR-0019 (run mode),
ADR-0030 (system changes through polkit), #185 (phones over USB in Files), cahier des charges § 6.7, § 10, R-4.8.1, R-7.3, R-8.4 ·
Spec: `docs/specs/connect.md` · Bench: `spikes/connect/`

**Security-sensitive (R12).** This ADR lets other devices reach the session over the network and opens the firewall. Every lot
below needs the dedicated security review before it ships.

## Context

The owner asked on 2026-12-26 for **Grassfield Connect**: the clipboard, files, notifications, calls and work sessions carried
between a Grassfield computer, phones and other computers, "as fluid as possible" and "with the widest compatibility".

The habit to keep: devices of one person that find each other, with nothing to type and no cable. The form is Grassfield's own.
Grassfield has nothing of this today but "Send with LocalSend…" in Files.

Widest compatibility rules out a protocol of our own: it would need an app on Android and another on iOS, published and
maintained, and would work with nothing else. The question is which existing protocols to speak, and who speaks them.

## Decision

### D1. Grassfield draws; proven engines talk

| Engine | Carries | Reaches | Needs on the other device |
|---|---|---|---|
| **KDE Connect** (`kdeconnectd`, `extra`, GPL) over the local network | clipboard, files, links, notifications and replies, battery, media, ring, SMS | Android, iPhone (reduced, D7), Linux, Windows, macOS | its free app, or another Linux desktop with it |
| **PipeWire's Telephony service** over Bluetooth (already installed) | calls: ring, answer, hang up, dial, the sound | any phone with hands-free Bluetooth, iPhone included | nothing |
| **The notification service iPhones offer over Bluetooth** (ANCS), through BlueZ | an iPhone's notifications, and their two actions | iPhone | nothing |
| **LocalSend** (ADR-0045 OC-13, unchanged) | one-off files | everything, without pairing | its free app |

KDE Connect describes itself as a UI-agnostic core with D-Bus interfaces, made for desktops to put their own interface on. We
use it as a separate program over D-Bus: no code linked or copied, so Grassfield stays MIT.

Rejected:
- **Our own implementation of the same protocol**: a TLS network service of ours to write, to review and to keep in step with
  the protocol (version 8 today; the desktop ignores anything older), all before the first gain.
- **Valent and GSConnect**: the same protocol, tied to GTK and to GNOME Shell.
- **Tether and BlueFerry** (2026; iPhone messages and notifications over Bluetooth): young. They prove that D7 is possible.
- **A cloud relay or an account**: against the project's position; nothing leaves the person's devices.

### D2. One small service of ours: `grassfield-connect`

`bridges/connect/`, C++/Qt 6 (QtCore, QtDBus, QtNetwork, as the menu bridge), a systemd user unit that runs **only while Connect
is on**: a computer that does not use it pays no process, no memory and no open port. It:
1. applies the policy of D3 before a device is paired, and again at each start;
2. merges the engines into one list of devices (a phone seen on Wi-Fi and Bluetooth is one device);
3. serves `org.grassfield.Connect1` to Settings and Files, and one JSON line per change on
   `$XDG_RUNTIME_DIR/grassfield/connect.sock` to the shell (which cannot call D-Bus, ADR-0052), validated on both sides.

It is not put in the menu bridge, against ADR-0052's precedent: this one handles text sent by other machines, needs the system bus,
and must be able to stop or crash without taking the menus away. Budget: 20 MB, no wake-up at rest.

### D3. Closed by default, opened by name

KDE Connect turns almost everything on for a paired device. Measured: once paired, a phone had the mouse, the keyboard and the
command list open, and received the whole clipboard at once. Grassfield writes its own choice per device **before** accepting:

| Permission (Settings › Connect › the device) | At pairing |
|---|---|
| Notifications, Battery, Media, Ring | on |
| Files and links | on, received in Downloads |
| Clipboard | **asked** in the pairing sheet |
| Calls | off until the phone is connected over Bluetooth |
| Send this computer's notifications to the device | off |
| Control the pointer and the keyboard; lock; volume; run commands | off, each behind its own switch and a sentence that says what it allows |

A device is paired with the same 8-character code on both screens, in a Grassfield sheet. While the session is locked: no pairing,
no clipboard, and notifications follow the lock screen's rule.

### D4. The clipboard goes through our filters, not theirs

KDE Connect sends a copied **password** by default (measured: `sendPassword` is true), and its own filter only reads one hint. ADR-0034
already defines what is secret: four hints, and the password managers of `protected-classes.txt`. So the engine's automatic
sharing is turned off, and `grassfield-clipboard-helper` tells `grassfield-connect` when a copy passed those filters; only then is
the engine asked to send. Receiving is unchanged. Known limit: the engine takes no text from us, only "send what is there now", so
a second copy made in the instant between the check and the call would be sent instead. Closing it needs a small change upstream
(`sendClipboard` with a text); we propose it there.

### D5. The firewall is opened on purpose, and closed again

Omarchy refuses every incoming connection but LocalSend's and Docker's DNS (`ufw default deny incoming`, `install/config/firewall.sh`). Turning Connect
on asks for the administrator's password once and allows UDP 1716 and TCP 1716 to 1764 **from private networks only**, under
the comment `grassfield-connect`; turning it off removes them. A root helper with two fixed words, `on` and `off`, and no other
input. Without it, the pane says that devices will not find this computer.

### D6. Installed when it is turned on

`kdeconnect` is an **optional** dependency. Its package starts `kdeconnectd` at login in every session that honours XDG autostart
(`/etc/xdg/autostart/org.kde.kdeconnect.daemon.desktop`), Omarchy's included: as a hard dependency it would open a network service
in the Omarchy session of people who never asked for it (cahier § 10: nothing is changed in Omarchy). "Turn On Connect" installs it,
says that the Omarchy session will start it too, and leaves its start to our unit in the Grassfield session.

### D7. What each phone can really do

Said in the pane, per device, rather than discovered by the person:

| | Android | iPhone |
|---|---|---|
| Notifications here, reply | yes | over Bluetooth, without an app (lot 5); no free reply |
| Calls here, with the sound | yes, Bluetooth | yes, Bluetooth |
| Computer → phone clipboard | yes | while its app is open |
| Phone → computer clipboard | one tap (Android 10 and later forbid reading it in the background) | while its app is open |
| Files both ways | yes | while its app is open; LocalSend otherwise |
| Messages | SMS | not planned |

### D8. A work session is resumed, not teleported

Between two Grassfield computers. A running program cannot move from one computer to another; what can move is **what was open**: the
named desktops, the applications on each, the documents of Grassfield's own apps, the page of a browser when it says it. "Continue
on <computer>" sends one window's document or page; "Resume the session of <computer>" shows the list, and the person chooses.

KDE Connect has no free channel, and its headers are not packaged for a plugin. But it carries files: a session is a small document
sent like any other, which `grassfield-connect` recognises when it arrives (the engine's `shareReceived` signal) and offers. No
second port, no second pairing, and nothing opens without a click.

## Lots

Each is one or more pull requests, with its security review. The first gives value alone.

| Lot | Content | To prove first |
|---|---|---|
| **C1** | `grassfield-connect`, the policy, the firewall helper, Settings › Connect (turn on, pair, permissions). Gives notifications, files, battery and media | a real Android phone through Omarchy's firewall |
| **C2** | The clipboard through our filters; devices in Quick Settings; "Send to <device>" in Files and by dropping on a device; transfers in In Progress; a phone's notification under its own app's name, with a reply | the clipboard on Hyprland |
| **C3** | Calls: the capsule at an incoming call, answer, decline, hang up, the sound on the computer | the Telephony service with a real phone; the sound's quality |
| **C4** | Continue and resume between Grassfield computers | which apps can say what they show |
| **C5** | An iPhone's notifications without an app | a spike with BlueZ and a real iPhone |
| **C6** | A phone's files over Wi-Fi in Files (next to #185); SMS; one mouse and keyboard for two computers | that Hyprland's portal offers input capture |

## Evidence (2026-12-26)

`spikes/connect/` in containers: Arch, kdeconnect 26.12.0, sway 1.12 headless, no GPU, a virtual network.

- **Without Plasma**: the daemon runs, is found by mDNS within the few seconds we waited, and pairs over D-Bus with the same code
  on both sides.
- **Clipboard**: 41 to 47 ms from the copy to the other computer (6 copies), the protocol carries pictures and files too (not tried).
- **Passwords**: a copy with the password manager's hint reached the other computer with the defaults. It did not with
  `sendPassword=false`, nor did any copy with `autoShare=false`; `sendClipboard` still sent the current one, and receiving still worked.
- **Policy before pairing**: 14 capabilities closed on an unpaired device were still closed after pairing.
- **Files**: 300 MB in 3.5 s, encrypted, same SHA-256. No foreign window showed during a 600 MB transfer: no progress either,
  so ours must be drawn.
- **A pretend phone**: battery, a notification (sent as "KDE Connect", the app's name as its title) and an incoming call arrived.
- **Cost**: 20 packages, 11.4 MiB to download, over what `grassfield-desktop` installs. 69 MB resident, 37 MB proportional; no CPU
  tick and no context switch of any of its threads in 45 s at rest. P2 has to be measured with it on.
- **Two starts at once**: when both daemons started in the same second, one kept the other in its list without its D-Bus object until
  it was restarted. `grassfield-connect` must check that a listed device answers, and restart the engine once if not.
- **A received file can open by itself**: a paired device may ask for it (`open`), and the engine does it. For the review.
- **Calls**: PipeWire 1.6.12 serves `org.pipewire.Telephony` on the session bus by default (source, `telephony.c`; API since 1.4.0):
  `Dial`, `Answer`, `Hangup`, `SendTones`. KDE Connect alone can only show a call and mute its ring.

**Not verified**: a real phone of any kind; Hyprland; the firewall rules; Bluetooth; Wi-Fi speeds; how to keep the package's
autostart entry out of the Grassfield session (D6); the phones' side of D7, read in the projects' own documents and bug reports.

Sources: [KDE Connect 26.12.0](https://invent.kde.org/network/kdeconnect-kde/-/tree/v26.12.0) ·
[its iOS README](https://github.com/KDE/kdeconnect-ios) (no notifications, no background) ·
[KDE bug 436329](https://bugs.kde.org/show_bug.cgi?id=436329) (Android's clipboard) ·
[PipeWire Telephony](https://gitlab.freedesktop.org/pipewire/pipewire/-/blob/1.6.12/spa/plugins/bluez5/README-Telephony.md) ·
[ANCS](https://developer.apple.com/library/archive/documentation/CoreBluetooth/Reference/AppleNotificationCenterServiceSpecification/Specification/Specification.html) ·
[Tether](https://itsfoss.com/news/tether-apple-continuity-on-linux/) · [BlueFerry](https://linuxiac.com/?p=217319) · Omarchy 4.6.3's package.

## Consequences

- A new directory (`bridges/connect/`), a user unit, a bus name, a root helper with its polkit action, an optional package.
- KDE Connect's name shows in one place: the app to install on the phone, as LocalSend's does.
- We depend on another project's defaults: a test pins the list of its capabilities, so that a new one is closed until reviewed.
- Memory: about 60 MB more while Connect is on, nothing while it is off.

## Questions for the owner (decision numbers: the next free ones, Q-73 and after)

1. **The engine.** (a) KDE Connect and PipeWire under Grassfield's interface (recommended); (b) our own implementation.
2. **When.** (a) After the public 1.0, built meanwhile on its branches: every lot reopens R12, and 1.0 waits only for D1b and D1c
   (recommended); (b) C1 and C2 in the 1.0.
3. **Default.** (a) Off, installed when turned on (recommended); (b) installed with the desktop.
4. **The first phone.** (a) Android first, then the iPhone in C5 (recommended: most of the gain, least risk); (b) the iPhone first.

## Text proposed for the cahier (added when question 1 is answered)

> ### 6.14 Connect
> - **R-6.14.1** Grassfield Connect relie l'ordinateur aux téléphones et aux autres ordinateurs de la personne : presse-papiers,
>   fichiers, notifications, appels, reprise d'une session de travail. Sans compte, sans nuage : rien ne quitte ses appareils.
> - **R-6.14.2** Il parle des protocoles ouverts que les autres systèmes connaissent déjà ; Grassfield dessine toute l'interface.
> - **R-6.14.3** Il est désactivé par défaut. Désactivé, il ne coûte ni processus, ni mémoire, ni port ouvert.
> - **R-6.14.4** Chaque appareil a ses permissions. Ce qui agit sur l'ordinateur (pointeur, clavier, commandes) est fermé
>   jusqu'à ce que la personne l'ouvre.
> - **R-6.14.5** Un mot de passe copié ne part jamais vers un autre appareil.
> - **R-6.14.6** L'interface dit ce qu'un appareil ne sait pas faire, au lieu de le laisser découvrir.
