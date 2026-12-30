# ADR-0103: Grassfield Connect: phones and other computers

Status: **Accepted** (owner, 2026-12-26: Q-131 to Q-139); lots C1 to C7 built, R12 review due · Date: 2026-12-26 · Decider: owner · Number: 0103 (0093 while
it was on its own branch) · Related: ADR-0008 and ADR-0052 (the bridge, its socket, In Progress), ADR-0034 (the clipboard history and
what it never records), ADR-0045 OC-13 (LocalSend), ADR-0074 (the In Progress capsule and its incoming call), ADR-0019 (run mode),
ADR-0030 (system changes through polkit), #185 (phones over USB in Files), cahier des charges § 6.7, § 6.16, § 10, R-4.8.1, R-7.3, R-8.4 ·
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
| **C2** | The clipboard through our filters; devices in Quick Settings; "Send to <device>" in Files; transfers in In Progress; a phone's notification under its own app's name, with a reply | the clipboard on Hyprland |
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

**Not verified** then: a real phone of any kind; Hyprland; Bluetooth; Wi-Fi speeds; the phones' side of D7, read in the projects' own documents and bug reports.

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

## Owner's decisions (26 December 2026)

The owner accepted the four recommendations (Q-131 to Q-134), then, with the lots C1 to C6 built, took the four decisions they left open (Q-135 to Q-138). The cahier has them (§ 6.16, R-6.16.1 to R-6.16.7, R-4.8.6).

| Decision | Question | Answer |
|---|---|---|
| Q-131 | The engine | KDE Connect and PipeWire under Grassfield's interface, not a protocol of our own |
| Q-132 | When | After the public 1.0, built meanwhile on its own branches: every lot reopens R12. In `main` since the owner's request of the same day, off by default (R-6.16.3); to be confirmed |
| Q-133 | Default | Off; installed when the person turns it on |
| Q-134 | The first phone | Android first; an iPhone's notifications without an app in C5 |
| Q-135 | The name of the messages' app | Messages, kept |
| Q-136 | The name of other makers' products | Written as it is, "iPhone" included, when the interface speaks of them (cahier R-4.8.6) |
| Q-137 | Answering from an iPhone | Yes: its SMS and iMessages, in the notification and in Messages; WhatsApp "if possible" (lot C7) |
| Q-138 | Decline and Answer in the capsule | Kept while a phone rings: the one exception to Q-51 |

The owner also asked for the answer to a message **in the notification itself** (R-6.16.7): "The reply in the bubble", below.

## Lot C1 as built

**D2.** `grassfield-connect` serves `org.grassfield.Connect1` to Settings only. The socket to the shell comes with C2, which needs
it, and the merge of two engines with C3. It holds no network socket (`RestrictAddressFamilies=AF_UNIX`): only the engine does.

**D1, how the engine is started.** By `grassfield-connect-engine.service`, bound to ours and started only when ours says it is ready, so
that the permissions are on the disk before the first packet. Its wrapper changes no file of KDE Connect; it gives it an environment:
- a `kdeconnect.notifyrc` that silences the engine's own pairing question, whose Accept button would skip the code;
- an `xdg-open` that opens nothing for the engine: a sender can ask for the file it sends to be opened, and is refused. A click in our
  notification opens it, and never a program, a script or a web page. This settles the point left "for the review" above.

The engine is started again, once, when it lists a device it does not serve (the fault met on the bench). A device that has just left
answers the same error, so the list is read again before concluding.

**D3, the permissions.** Five switches: notifications, files and links, media (on at pairing), volume, this computer's notifications (off).
Battery and Ring are always there. All the rest is closed **without a switch**: the clipboard until C2, calls until C3, and pointer,
keyboard, commands, lock and files browsing until a lot asks for them. All 31 plugins of the engine have their line in `Policy.cpp`; an
integration test compares it with the installed package, and a plugin nobody reviewed is written closed. A device paired outside
Grassfield gets the policy when the service sees it. Links of a paired device open in the browser, and the text it shares goes to the
clipboard: the engine does both by itself, and the switch for files and links covers them.

**D5 and D6, the root helper.** `grassfield-connect-helper on | off`, two polkit actions told apart by that word:
- `on` asks for an administrator's password. It installs `kdeconnect` through the Store's own helper (same rules: never a partial upgrade,
  the same lock), then writes twelve rules in ufw: two port ranges for six private and link-local networks, never "from anywhere".
- `off` asks for **no password**: Connect can always be closed. It takes out the rules that carry our comment and nothing else, also when ufw
  is off or KDE Connect is gone, since a rule left there would open again with the firewall. A rule the person wrote is not taken over.

No file of ours says "the firewall is open": `grassfield-connect-set` reads ufw's own rules. With another firewall Connect works, and
the pane names the ports to open. KDE Connect's autostart entry stays out of the Grassfield session through a drop-in on the unit systemd makes
from it; the Omarchy session keeps it.

**Limits.** Files take their name in Downloads from the engine, which never writes over one. Text shared by a phone shows the engine's own
notice, under its name, until C2 draws a phone's notifications. An application that asks for KDE Connect on the bus while Connect is off can
start its daemon: the firewall is closed then, and ours takes its place when it starts.

### Evidence for C1

- With the real engine (26.12.0) and the pretend phone, `tests/integration/connect_engine.sh`, 26 checks: the policy of an older
  pairing is written before the engine starts; the phone's question gives one notification, ours, with no Accept; nothing is paired until
  the pane answers; the plugins loaded are exactly the open ones; the sender's "open it" is refused; a switch closes at once and stays
  closed after a restart.
- With the real ufw, polkit, pkexec and pacman in a container, `tests/integration/connect_helper.sh`, 16 checks: the password of `on`, none for
  `off`, the twelve rules, the person's own rule kept.
- **Not verified**: a real phone; Hyprland; the rules loaded in a running kernel (a container may not); Bluetooth; an update of KDE Connect.

## Lot C2 as built

**D2, the socket.** `connect/1`, one JSON object a line, in the runtime folder (docs/specs/connect.md). The shell is told that it can connect by a file
beside the socket, so that a session without Connect pays nothing. The activities of a transfer use the words of ADR-0052 over this socket:
the public bus interface `org.grassfield.Ongoing1` ties an activity to an application's scope, which a service has not.

**D4, the clipboard.** Off until the person answers a question put **once, right after the pairing**: a clipboard carries passwords and private text, so no
default of ours turns it on, and a switch deep in a sheet would leave the feature unknown. `grassfield-clipboard-helper --announce`, a process of its own,
says that a copy was made; the shell judges it with ADR-0034's filters; the service then asks the engine to send. The engine's plugin is loaded only while
the session is unlocked, and a shell that is not there counts as locked.

**The reply.** The service, not the engine, shows a phone's notifications: the engine shows them all under "KDE Connect", with the app's name as the title.
The field belongs to Grassfield's notifications and serves any application of this computer that offers an answer. The buttons a phone's app
puts on its notification are not shown: the engine keeps them to itself (nothing on its bus lists them).

**Files.** Files talks to `org.grassfield.Connect1` and never starts it. A folder is packed as a zip archive by `bsdtar`, which `pacman` already brings.
**Not built: dropping items on a device in Quick Settings.** The panel closes at the first press outside it, so it cannot be open while something is
dragged. "Send Files…" in the panel and Share in Files do the same work.

**Transfers.** The bench of ADR's first draft saw no progress because Arch's `kdeconnectd` does not report any: its sources name KDE's job library
(`KIOWidgets`), whose mere presence makes jobs known, and Arch links without a library no symbol of which is used. Our wrapper brings the library in
through the loader (`ld.so --preload`), for the engine alone and not for the browser it may start. Without `/usr/bin/ld.so` the engine starts as before and
no transfer shows. The service then answers as `org.kde.kuiserver`, to the engine only. A package update that links the library again changes nothing.

**An old phone app**: the engine refuses it and only writes so in its journal. Settings cannot say it, except by "no device found" and its advice.

### Evidence for C2

- With the real engine (26.12.0) and the pretend phone, `tests/integration/connect_carry.sh`, 24 checks: the clipboard both ways and nothing once off or
  locked; a message with its answer, the answer received by the phone, dismissals both ways; a file of 32 MB and a folder sent, one received; the activity of a
  transfer and its Stop.
- The shell's real services and Quick Settings over a pretend service (`tests/shell/connect_link.sh`); the field in the real banners and the real Feed
  (`tests/shell/notif_reply`).
- **Not verified**: a real phone, so no answer to WhatsApp, Messenger or an SMS has been tried; Hyprland, so the keyboard's way into a banner
  (`hyprland_focus_grab_v1`) is read in its sources, not seen; the clipboard helper under Hyprland's data control (it ran under sway's).

### The reply in the bubble (R-6.16.7, for C2)

Tried end to end on the bench: the real engine, the pretend phone, and a small Quickshell notification server that says it accepts inline
replies. The notification arrived with a reply field and its app's own name; the text typed came back to the phone as
`kdeconnect.notification.reply`.

- **Android**: any notification whose app offers a reply field on the phone can be answered here. KDE Connect has no list of apps, so WhatsApp,
  Messenger and SMS apps are covered by that same rule; none of them was tried on a real phone. Text only, one reply per
  notification; a new conversation cannot be started this way. KDE's bug reports mention replies to SMS that fail on some phones.
- **iPhone**: no free text. The service it offers over Bluetooth (ANCS) has one positive and one negative action per notification.
- Where no reply is possible, no field shows (CN-11).

## Lot C3 as built

**D5, the calls.** PipeWire's native backend registers the hands-free role by default and serves `org.pipewire.Telephony` on the session bus: no setting of WirePlumber is
changed and no second Bluetooth program runs. Calls therefore work with an iPhone as with an Android phone, and without KDE Connect on it; the group "Calls" of the
pane lists the phones by their Bluetooth name, apart from the paired devices.

**The link of the calls is asked for by this computer** (corrected on 2026-12-29, before 1.0). Lot C3 relied on the phone, or on `bluetoothd`, to open it. `bluetoothd` does so only when the phone comes over the usual Bluetooth; since
lot C5 an iPhone comes over the low-energy one, for its notifications, and its calls never came: the person could answer in the notification and not speak. `CallLink` asks for that profile alone (`Device1.ConnectProfile`), as a car does.
Rejected: `Device1.Connect`, which brings the phone's music here too; a setting of `bluetoothd` or WirePlumber, which are the system's and change every phone and headset. The times and the exceptions are in `docs/specs/connect.md`, "Calls".
Who closes the link is told apart with the reasons that `bluetoothd` gives (`Device1.Disconnected`, `Bearer.BREDR1.Disconnected`), and music asked for by the person from music that came along with the state of the usual link
(`Bearer.BREDR1.Connected`): only the second goes back to the phone. An older `bluetoothd` does not have them: an iPhone then counts as there over the low-energy link, any other phone over the usual one.
**Tried** in a virtual machine with rc18's packages, `bluetoothd` 5.88, BlueZ's own virtual controller and a pretend iPhone (Bumble) that has the notification service and the Hands-Free Profile: rc18 shows the notification and no call; with
the correction the link opens 1.5 s after the phone comes, the call shows in the bar, and once answered a 1000 Hz tone said into the microphone is heard on the phone and the phone's 440 Hz tone on the speakers. The same when Answer is pressed in the
notification before the link could open: the voice came 7 s after the click, once the phone could be reached. A phone that does not negotiate the voice's codec (before the Hands-Free Profile 1.6 of 2011) can only bring the
sound itself: PipeWire 1.6.12 opens the voice link it is asked for and then drops it (`hfp_hf_transport_activate` keeps nothing of `sco_do_connect`), so "Move Here" says that the sound stayed there. **Not verified**: a
real phone; which apps an Android phone gives to its hands-free equipment; and what a phone does with a call answered by hand, or with its earphones on, now that this computer is one more hands-free set beside it.

**The sound stays on the phone until someone answers here.** By default PipeWire takes any call's sound as soon as the phone offers it, so a phone in a pocket answered by hand would
be heard on the desk. `RejectSCO` is set for each phone as it arrives. `grassfield-connect` stopped or absent, PipeWire goes back to its own rule.

**Buttons in the capsule.** ADR-0074 P1 says that the capsule has none (Q-51.3). CN-12, accepted with Q-131, asks for Answer and Decline there: a call does not wait for a
second click. The exception is a ringing phone call and nothing else. The owner kept them (Q-138).

**The name in the bar** (added on 2026-12-29, asked by the owner). ADR-0074 leaves an item its symbol and its time. A phone's call has the caller's name between them for as long as it lasts: who one is talking to is
what the bar is looked at for, and a call made on the phone has no capsule to say it.

**What the engine adds** is the caller's name (its telephony plugin, open at pairing under "Say who is calling"), which many phones do not send over Bluetooth, and, for a
phone that is not connected in Bluetooth, a notification that somebody calls.

**A call's name comes from the phone's contacts** (added on 2026-12-29, before 1.0). The engine names the calls that come on a phone that has its app, an iPhone's notification names those it receives, and nothing named a call made on the phone, nor
any call of a phone without the app: PipeWire reads a number, and nothing else, of what the Hands-Free Profile says. `PhoneBooks` reads the contacts once each time the link of the calls opens, through `obexd`, which lot C7 brought for an
iPhone's messages: no new dependency, and one reading for both. Considered: asking the phone for the one number that calls (`Search`), which tells less but takes a session of one to several seconds while it rings, and which an iPhone is not
known to answer; keeping the contacts on the disk, which names the first call sooner and leaves other people's names on this computer: refused. No switch of ours: the phone asks its owner, and the switch of its calls stops both. `obexd` runs
for the reading alone. **Not verified**: a real phone, so neither how it asks its owner nor whether an iPhone shows its switch to a computer added before this.

**A defect found on the way**, older than this lot: at 1.25 a capsule clamped to the bar's right inset changed its size while it was coming, since a popup learns its scale only once
shown, and sway drew nothing. It now takes the bar's scale. Whether Hyprland drew it is not known.

### Evidence for C3

- `tests/integration/connect_calls.sh`, 23 checks: PipeWire 1.6.12 and WirePlumber 0.5.21 as installed, against a pretend phone that speaks the Hands-Free Profile.
- `tests/unit/connect/tst_connect.cpp`: the sound that comes late, is refused or is taken back, several phones, the names, the music, with plain and ASan/UBSan builds.
- `tests/shell/menubar_call.sh`: the real bar, capsule and popover.
- **Not verified**: a real phone; the sound itself, its echo and its delay (there is no Bluetooth in the kernel of the machine that built this); the mute of a real call's stream;
  a click on the capsule's buttons under Hyprland.

## Lot C4 as built

**D8, the session.** Better than planned: not a file that the service recognises, but an address (`grassfield-connect:`…) that the engine carries as a shared link. A file would have stayed in Downloads of
a computer that does not know what it is; the address leaves nothing, since the engine opens web pages only. 53 KB were carried unchanged.

**The mark of a Grassfield computer.** The engine tells the other side which plugins it has, and offers no other way to say "I am Grassfield". A plugin with a description and no code
(`grassfield_connect.so`, 15 KB) adds our word to that list; `QT_PLUGIN_PATH` of the engine's unit names its folder. It is never loaded. **On the network**, the word is seen by the devices the engine
speaks to, paired or not: they learn that this is a Grassfield computer, as its name often says already.

**Who can say what they show** (the lot's first question): Files and Preview, by a small read-only interface of ours; and any app with a media player, by MPRIS, which gives a film or a video's page. The browsers
of Arch do not say the page of a tab outside of that, and nothing was built to read it from their files. Everything else resumes as its application, without a document.

**What a session needs**: the other computer on, awake and unlocked, at that moment. No copy of a session is kept for later on either side; a server would be needed for that, and Connect has none.

**A named desktop is matched by its name**, the only thing two computers share; the compositor's numbers never leave.

**Two crashes found on the way**, of lots C2 and C3: a transfer that ended as it was about to show, and a call's sound that came as it was about to be asked for, each let a timer fire once more for
something gone, and `grassfield-connect` stopped (its unit starts it again). Seen once on a loaded machine; both have a test that failed before the fix, and every timer is now retired in one way
(`bridges/connect/src/Timers.h`).

### Evidence for C4

- Two real engines and two real services in two containers on one private network: paired, an offer shown after 75 ms, the document open at its page 450 ms after the click, a session refused,
  then allowed, listed and resumed. By hand, not in the suite.
- `tests/integration/connect_session.sh`, 20 checks: the real engine 26.12.0 against a pretend Grassfield computer.
- `tests/unit/connect/tst_connect.cpp` (the protocol, both ends, plain and ASan/UBSan), `tests/shell/connect_resume.sh`, `tests/unit/tst_resume.qml`.
- **Not verified**: two real computers; the move of a real window to its desktop under Hyprland (the shell's own silent move is used); the page of a real browser.

## Lot C5 as built

**The phone comes to the computer, not the other way.** The computer announces over Bluetooth that it looks for the notification service; an iPhone lists such a device in its Bluetooth settings, connects
to it by itself and offers the choice "Share System Notifications" in its details. So no scan, no connection asked from here, and nothing to change in bluetoothd: the experimental
interfaces that BlueFerry turns on are for connecting from the computer, which we do not do.

**A private channel, never a signal.** The usual way to follow a value in BlueZ sends each piece in a signal of the system bus: the text of every notification of the phone, to every account of the
computer. BlueZ has another way, a socket for the caller alone (`AcquireNotify`), which is the only one used. A bench listens to the whole bus and finds nothing.

**What the service does not say is not guessed.** A phone gives two actions with their words and no meaning; so they are buttons with those words, and closing a notification here does not "clear" it there. It
does not say either that its owner has not allowed it yet: the pane says "nothing received yet", and the channels are opened again from time to time, since a subscription made before that choice stays silent.

**Named in the interface since Q-136.** The lot was built with "a phone other than an Android phone". The pane and its sheet now say "iPhone", and call the choice on it by the name it has there, "Share System Notifications".

**A reply, one day.** The service has none. BlueFerry shows that an iPhone also gives its messages over Bluetooth's message profile (MAP), where a text can be sent back: SMS and iMessage only, not
WhatsApp or Messenger, through one more program (`obexd`). Not built, and not promised: a decision to take on its own.

### Evidence for C5

- `tests/unit/connect/tst_alerts.cpp` (the bytes against 3,000 damaged answers; adding, silence, buttons, coming back, a mute phone, forty at once), plain and under ASan/UBSan.
- `tests/integration/connect_alerts.sh`, 27 checks: the real service, a pretend BlueZ and phone, a listener on the bus.
- Found by them: a phone that left within ten seconds of its arrival lost its notifications here. Fixed before it was committed.
- The interfaces used were read in BlueZ 5.88's own manual (`org.bluez.LEAdvertisement`, `LEAdvertisingManager`, `GattCharacteristic`).
- **Not verified: the spike this lot asked for.** There was no iPhone and no Bluetooth radio here. What the phone does (its list, its choice, the delay, its silence before it) is taken from its maker's
  specification, BlueFerry's documentation and one published account. Some Realtek adapters are reported not to work. The lot is not finished until an iPhone was added once.

Sources for C5: ANCS and BlueFerry above; the manual pages of BlueZ 5.88.

## Lot C6 as built

**An app for the messages, not a panel.** An SMS conversation is read, searched and written at length: a window, with a place in the Dock while it is open. It is a small app (`apps/messages`), listed in Apps and Search only while
Connect is on, so a computer without Connect has nothing more than before. It has no network and stores nothing. Considered: a page of Quick Settings (too small, and closed by the first click elsewhere); the notifications
alone, which already answer an SMS (CN-11) but cannot begin a conversation or show one of last week.

**A phone's files are the engine's mount.** The alternative, KDE's own `kdeconnect:` worker, only points to the same mount, and would show its own words. Files treats a phone as a volume: closed until it is asked, then opened and
ejected. `sshfs` is a **new dependency** of `grassfield-desktop`, 90 KB, whose libraries are already there. It is not installed with the engine when Connect is turned on, since the root helper installs applications only and widening it
would add to what R12 has to review.

**The engine mounts badly on Arch, and we mend it from outside.** It takes a mount away with `fusermount`, which Arch does not have (`fusermount3` only): the folder of a phone that left stayed there and answered nothing. The engine's own
PATH now has a `fusermount`, and an `sshfs` that checks what the phone names before it goes in a command.

**Two portals, one of them ours.** To drive this computer the engine speaks to the RemoteDesktop portal, for which Hyprland has no backend. `grassfield-connect-input` is one, for the engine alone; the person's answer is the switch in Settings, not
a question at each connection. To take the pointer away it speaks to InputCapture, which Hyprland's portal has since 1.5.0 (the spike this lot asked for).

**Three defects of KDE Connect 26.12.0** would have made the shared pointer impossible here, and none can be waited for: the barrier it computes is never sent (a type it does not declare to Qt's D-Bus); the pointer it gives back is refused by
the portal, which wants the number of the capture; a session that was refused, closed or lost is never asked for again. Each has a small answer of ours that becomes idle when the engine is mended: a type declared by a preloaded library, a call said
again with its number, a session that stays open behind a gate. To be reported upstream.

**Never at the lock screen, in either direction**: a device does not type a password here, and a password typed here does not go to a device. The four permissions of this lot and their defaults are in `docs/specs/connect.md`; what acts on this computer is closed until
the person opens it (R-6.16.4).

**The way back does not depend on the other computer.** Super+Shift+Esc is a binding that Hyprland answers during a capture (`allow_input_capture`) with its own dispatcher.

**Not built**: KDE Connect's presentation remote, its commands, its "lock this device" and the keyboard of the computer on a phone (`kdeconnect_remotekeyboard`): closed, without a switch. Dragging a file across the edge: the protocol has nothing for it.

### Evidence for C6

- `tests/integration/connect_phone.sh`, 37 checks: the real engine and a pretend phone with messages, contacts and a server for files.
- `tests/integration/connect_input.sh`, 28 checks: the real engine, a compositor without a screen, the real xdg-desktop-portal, a pretend capture portal that refuses what the real one refuses: moving, clicking, typing in two layouts, the pointer that leaves and
  comes back, the lock both ways.
- `tests/unit/connect/tst_shared.cpp`, `tst_connect.cpp` (81 cases with the lots before), `tests/unit/messages` and `tests/unit/tst_messages.qml`; plain and under ASan/UBSan for the C++.
- The names used in Hyprland's configuration were read in the stubs and headers of 0.56.2, and the InputCapture portal's rules in xdg-desktop-portal-hyprland 1.5.0.
- **Not verified**: a real phone, so no SMS sent and no file read from one; a mount (the machine that built this has no FUSE: the command and the state are checked, not the files behind them); the pointer on Hyprland itself, whose input needs a display; two real
  computers; items put in the Trash on a phone.

## Lot C7 as built

Asked for by Q-137: answer an iPhone's messages from here, "WhatsApp too if possible".

**Its messages come as they come to a car.** The notifications of an iPhone (C5) carry two buttons and never a text. What takes a text is the way a car uses: Bluetooth's message and phone book profiles, over classic Bluetooth. BlueZ has them
in one more program, `obexd` (`bluez-obex`, 0.6 MB, with `libical`), a **new dependency** of `grassfield-desktop`, for the same reason as `sshfs`. It runs only while an iPhone whose messages are allowed is connected (8 MB measured here), in a unit of ours that loads
two of its nine parts: BlueZ's own unit also offers files to every paired device.

**The computer says that it is a car kit.** An iPhone gives its messages to hands-free equipment only. The class is a setting of the kernel that `bluetoothd` overwrites with the computer's kind and that root alone can change. Considered: a line in
`/etc/bluetooth/main.conf` (`Class` is overwritten by the same plugin, and it would stay for good); `btmgmt` (it wants a terminal, and answers without waiting); a small root program of ours, chosen: 200 lines without a library, two words, two polkit actions, and it puts back what
was there. The side effect, another symbol for this computer on other devices, is said in the pane.

**The order of a pairing changed.** C5 announced the search for notifications from the start. An iPhone that answers it pairs with Bluetooth Low Energy alone, and has no messages and no calls to give to that pairing. So the computer is found as equipment first, and speaks of notifications once the
iPhone is paired and there. An iPhone added with C5 may have to be added again.

**A field only when it is certain who reads the answer.** The notification has a name; the message has a number. They are joined by the words, the time and the contacts, and a doubt gives no field. A group is the limit of the profile: it names the writer, not the group, so an answer
would leave the group; there is no field, and the conversation in Messages goes to that person alone.

**WhatsApp and Messenger: the makers' own pages.** Three ways were looked at. An unofficial client can get its user's account banned, and would hold a session of the account on this computer: refused. The iPhone's notifications have no text to give. The third is WhatsApp's own web page, which opens on a
conversation by its number: a button, built. Messenger's page is opened without a conversation, since nothing here knows which.

**A later choice, for the owner.** From iOS 26.5, a framework for accessories (Accessory Notifications) forwards notifications to a companion app and lets it answer some of them. It needs an app of Grassfield's on the iPhone, published in the App Store, and is offered in the European Union only, to one accessory at a time: a watch would lose
its own notifications. Nothing of it was built.

### Evidence for C7

- `tests/unit/connect/tst_iphone.cpp` and the lots before, plain and under ASan/UBSan; `tests/integration/connect_alerts.sh`, 47 checks, the real service with a pretend BlueZ, `obexd` and iPhone; `tests/unit/messages`, `tst_messages.qml`, `tst_connectpage.qml`.
- The real `obexd` 5.88 was started with the options of our unit: its two parts load, the seven others are ignored, and it answers on its bus. It could not reach a radio.
- Found by the tests: an answer was said "not confirmed" as soon as it was handed over. Fixed before it was committed.
- The kernel's packets were read in BlueZ 5.88's headers and `doc/mgmt-protocol.rst`, `obexd`'s objects in its source and manual.
- **Not verified**: an iPhone, so nothing of what it does: its two switches and their delay, the class it wants, the pairing in the new order, an SMS or an iMessage that leaves, what it says of an e-mail address or a group. It is taken from its maker's
  support pages, two accounts of BlueZ with an iPhone, and one published tool. `grassfield-connect-class` ran against a pretend kernel (`tests/shell/connect_class.sh`), never on an adapter; the units were never run by systemd in a session. WhatsApp's page was not opened with an account. The lot is not finished until an iPhone's message was answered once.

### Read again, line by line

The seven lots were read again as a whole once built, against the sources of BlueZ, KDE Connect, KIO and ufw. Thirteen defects were found, and each has a test that failed first. The ones that matter to these decisions:

- **An iPhone's messages would not have come at all.** The folders of its messages were asked for by a path; the profile opens `telecom/msg` first, then takes a name. The pretend `obexd` accepted what the code asked, so 102 cases passed. The pretend services now
  refuse what the real ones refuse (a path for a folder, a folder that is not there, the kind of an adapter that is off). Nothing but an iPhone will prove the rest.
- **The computer's kind was lost with Bluetooth off**: an adapter that is off answers "nothing", which was remembered as its kind and put back later. It is now left alone, and asked again when it is on.
- **Two senders could be one.** "BANK24" and another word with the same digits shared a conversation, and an answer could have gone to the wrong one. Digits count only in what has the form of a phone number.
- **A draft written for one phone could be shown for another**, and a message that failed out of sight was dropped. Both stay where they were written; a failure says so.
- **A microphone muted during a call opened by itself** when Connect stopped in the middle of it. It stays muted until that call ends.
- **The firewall was said "open" with one rule of the twelve**, and a person's own rule with a comment was replaced by ours, then removed by `off`. Both are for the review (R12), as is `grassfield-connect-class`.

### The lock, the pairing and what is told (27 December 2026)

After the security review of the whole. The details are in `docs/specs/connect.md`.

- **Files and links follow the lock** like the clipboard: their plugin is loaded only at an unlocked session, and a transfer under way stops when it locks. The switch stays on at pairing (D3), and Grassfield's own file keeps it.
- **A pairing asked from here has two answers**, the other device's then ours: the codes are compared on both sides, and nothing is open before.
- **A password sheet closes the pointer and the keyboard**, both ways, like the lock.
- **The engine's own files are closed when the service stops**, since the engine can be started without it, and the package's removal takes our rules out of ufw.
- **A page is shown with its address's host, an app alone with its name**: a window's title is the page's or the app's to choose.

### A phone is added from a guide

The pane said to install KDE Connect and left the rest to the person. Owner decision Q-139: a guide in three drawn steps, whose first one is a QR code (CN-24, R-6.16.8).

- **An app of ours was weighed and is not decided** (decided since, for Android: Q-174, ADR-0113). It would show Grassfield's name on the phone and could pair by its own code, for one more program to write, sign, publish in two stores and keep safe, and an iPhone would let it do no more. Real phones are tried first.
- **The code opens a store's page, and cannot pair.** KDE Connect registers no address for that (its sources, read on 2026-12-26). The code says nothing of this computer.
- **The codes are written down, not made.** `qrencode` is Omarchy's and may not be there; three addresses that never change do not need it, nor a library. A test reads them back with a reader of its own, so a wrong module cannot ship.
- **Three stores, side by side.** An Android phone has Google Play or not, and an iPhone only the App Store; the computer cannot know which phone is in front of it. The makers' names are written, their badges are not used (Q-136, R-4.8.6).
- **Not verified**: a phone's camera before a real screen, the stores' pages opened by a phone, the app's own words. The codes were read off captures of the pane by a program (OpenCV), in light, in dark and at 1.25.

Sources for C7: [Bluetooth profiles of iOS](https://support.apple.com/en-us/HT204387) · ANCS above · [Accessory Notifications](https://developer.apple.com/documentation/accessorynotifications) ·
[a chat by its number](https://faq.whatsapp.com/5913398998672934) and [unofficial apps](https://faq.whatsapp.com/1217634902127718) (WhatsApp) · [BlueFerry](https://blueferry.weirdware.io/docs/en/user/pairing/) ·
[an accessory that iOS does not show](https://dev.to/harrisonsec/the-bluetooth-accessory-ios-would-not-show-512e) · BlueZ 5.88's source and manual pages.
