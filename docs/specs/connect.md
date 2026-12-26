# Connect spec · platform-engineer, shell-engineer, apps-engineer · ADR-0093

**Lots C1 to C3 are built; C4 to C6 are the contract below.** Each lot updates this file. Rules: cahier § 6.14 (R-6.14.1 to R-6.14.7), decisions Q-73
to Q-76.

Naming: the feature is **Connect** (fr « Connect »), "Grassfield Connect" where the name stands alone. Internal: `bridges/connect/`,
`grassfield-connect`, `org.grassfield.Connect1`. A visible string names no protocol, and one engine only, KDE Connect: it is the app to install
on a phone and the package that turning Connect on installs. The words of other systems stay out (`tests/ci/ui_names.py`).

## Behaviour

| # | Requirement | Lot |
|---|---|---|
| CN-1 | **Off by default.** Off: no process, no socket, no open port. Settings › Connect says what it does and what turning it on changes, beside one switch. `grassfield-connect-set` is the same switch as a command | C1 built |
| CN-2 | Turning it on installs what is missing and opens the firewall to private networks, with one administrator password for both; a step that fails says so and can be tried again. Turning it off stops the service and closes the firewall, without a password; the paired devices are kept | C1 built |
| CN-3 | **Devices nearby** appear by themselves, with their name and the symbol of their kind (phone, tablet, laptop, desktop, television). None found: "Search Again", what to install on the device, and "Add Address…" for a network that keeps its devices apart, such as a VPN | C1 built |
| CN-4 | **Pairing**, asked from either side: a sheet with the device's name and the same 8-character code as on the other screen; Pair or Don't Pair, and Return never pairs; it closes when the device takes its question back or after its 30 s. The policy of ADR-0093 D3 is written before the answer is sent. The answer is only in that sheet, so never while the session is locked | C1 built |
| CN-5 | **A device's sheet**: connected or last seen, battery, Make It Ring, its permissions, Unpair… (asked first). What a device can't do is not offered as a switch: one line names it, "Its app does not offer: …" (R-6.14.6) | C1, C2 built |
| CN-6 | Received files go to Downloads, never over an existing file; a notification offers Open and Show in Folder. A program, a script or a web page has no Open | C1 built |
| CN-7 | **Clipboard**: a copy that passes ADR-0034's filters reaches the other devices, and theirs reaches this one. Never a secret, a protected app's copy, or anything while locked. Off for a device: neither way. **Off until the person says otherwise**: the pane asks once, right after a pairing ("Share the clipboard with “Pixel”?", Share or Not Now) | C2 built |
| CN-8 | **Quick Settings**: a Connect tile once a device is paired (its name and battery, or "2 devices"); its detail lists them with Ring, Send Clipboard and Send Files…, each only where the device allows it, and "Connect Settings…" last | C2 built |
| CN-9 | **Files**: Share › the paired devices that are reachable, then LocalSend. A folder is sent as a zip archive. (Dropping items on a device in Quick Settings was planned and is not built: the panel closes at the first press outside it, so it cannot be open during a drag) | C2 built |
| CN-10 | A transfer either way is an In Progress activity (ADR-0052) with its size, its device and Stop | C2 built |
| CN-11 | **A phone's notification** shows under its own app's name, with "on <device>". **It is answered in place** (R-6.14.7) when it came with a reply (`replyId`): a field in the notification, Return sends, Esc keeps the text, one reply per notification, text only; the engine carries it (`kdeconnect.notification.reply`, tried on the bench). Without a reply, no field. Dismissed here, dismissed there. Calm applies. Never sent back to where it came from. Not drawn: the buttons the phone's app put on it ("Mark as read"), which the engine does not give | C2 built |
| CN-12 | **Calls** of a phone connected in Bluetooth, any phone, without an app: an incoming call brings the In Progress capsule forward (Q-51) with the caller's name or number, Decline and Answer, for as long as it rings; during it, its popover has Hang Up, Mute, Keypad and the output. A second call is answered over the first, which waits (Resume). Calm lets it through when the person said so. What plays here pauses while one talks and goes on after | C3 built |
| CN-13 | The sound of a call goes to the computer only when it is answered here ("Move the Call Here" brings it later); the phone can take it back at any time, and it is then not asked again | C3 built |
| CN-17 | A paired phone that is **not** connected in Bluetooth only says who is calling, in a notification without a button (the permission "Say who is calling"); its name also names the number that rings in Bluetooth | C3 built |
| CN-14 | **Continue on <computer>** in the Window menu of an app that can say what it shows; the other computer offers it, and opens it on a click only | C4 |
| CN-15 | **Resume the Session of <computer>**: named desktops, their apps and documents, as a list with check boxes; what can't be opened here is said | C4 |
| CN-16 | An iPhone's notifications, without an app; its two actions as buttons under the phone's own words; no reply field (the phone offers none) | C5 |

## Parts

| Part | What it is |
|---|---|
| `/usr/bin/grassfield-connect` (`bridges/connect/`) | The service: writes what each device may do, follows the engine on the session bus, sends the notifications, serves `org.grassfield.Connect1`. QtCore, QtDBus, QtNetwork; no network socket. Serves `connect/1` to the shell and KDE's transfer views (`org.kde.kuiserver`) to the engine |
| `grassfield-connect.service` | Its user unit, enabled for one account by `grassfield-connect-set on` and never by the package; the Grassfield session only; ready once every known device has its policy |
| `grassfield-connect-engine.service`, `grassfield-connect-engine` | KDE Connect's daemon, started after ours and gone with it, with `packaging/connect/kdeconnect.notifyrc` and `packaging/connect/xdg-open` in its environment (ADR-0093, lot C1) and KDE's job library loaded beside it, without which Arch's build reports no transfer (lot C2) |
| `app-org.kde.kdeconnect.daemon@autostart.service.d/10-grassfield.conf` | Keeps the package's own autostart entry out of the Grassfield session; the Omarchy session is not changed |
| `grassfield-connect-set [on \| off]` | The person's command, run by Settings too. Without a word it prints `on` or `off`, then `open`, `closed`, `none` (no firewall), `other` (not ufw) or `missing` (no engine). Exit codes in its header |
| `grassfield-connect-helper on \| off` | The root program of the actions `org.grassfield.connect.turn-on` (an administrator's password) and `.turn-off` (none). Installs through `grassfield-store-helper`, writes and removes the ufw rules marked `grassfield-connect` |

| `grassfield-clipboard-helper --announce` | Says that something was copied and what kind, never what (`docs/specs/clipboard.md`); run by the shell only while a device that may have the clipboard is connected |
| `shell/services/Connect.qml`, `ConnectLogic.js` | The shell's end of `connect/1`: the devices for Quick Settings, a copy that passed the filters, the lock, the activities handed to `MenuBridge` |
| `apps/files/src/connectdevices.cpp` | Files' end, over `org.grassfield.Connect1`; it never starts the service |

Ports: UDP 1716 and TCP 1716 to 1764, from 10/8, 172.16/12, 192.168/16, 169.254/16, fc00::/7 and fe80::/10.

### `org.grassfield.Connect1`

`/org/grassfield/Connect1`, described in `bridges/connect/dbus/org.grassfield.Connect1.xml` (a test compares it with the object). `State` answers one
JSON document, version 1: `engine`, `name`, `addresses` and `devices`, each with `id`, `name`, `kind`, `pairing` (`none`, `asked`, `asking`, `paired`),
`reachable`, `code`, `failure` (`refused`, `timeout`), `battery`, `charging`, `lastSeen`, `canRing`, `usable` and `allowed`. `Changed` says to read it
again, at most every 100 ms. The other methods act: `Refresh`, `RequestPairing`, `AnswerPairing`, `Unpair`, `SetPermission`, `Ring`, `AddAddress`,
`RemoveAddress`; an error is `.Error.Unknown`, `.Invalid` or `.Failed`.

`phones` lists the phones connected in Bluetooth that let this computer take their calls: `address`, `name` and `calls` (shown here or not, on until the
person says no; kept as `withoutCalls` in `connect.json`). `SetCalls(address, on)` changes it.

`SendFiles(id, paths)` takes absolute paths of files and folders that can be read, 500 at most, or refuses them all.

### `connect/1`, the socket to the shell

`$XDG_RUNTIME_DIR/grassfield/connect.sock` (0600, one shell at a time), one JSON object a line, 4 KiB at most. Beside it the file `connect-ready` exists
while the service listens: the shell watches that file and never polls.

| From the shell | |
|---|---|
| `hello` (`v`: `connect/1`) | first |
| `lock` (`locked`) | the session was locked or unlocked. Until it says "unlocked", and as soon as the shell leaves, the session counts as locked |
| `changed` | the clipboard changed and may not leave: what was waiting is dropped |
| `copied` (`pid`) | a copy that passed ADR-0034's filters: it goes to the devices that may have it, unless the engine itself made it |
| `ring`, `send-clipboard`, `choose-files` (`seq`, `device`) | answered by `answer` (`seq`, `error`: empty, or a sentence for the person). `choose-files` opens the desktop's file chooser (the portal) |
| `ongoing-action` (`id`, `action`) | the Stop of a transfer; of a call: `answer`, `decline`, `hang-up`, `resume`, `move-here`, `tone-0` to `tone-9`, `tone-star`, `tone-hash` |

| From the service | |
|---|---|
| `state` | the paired devices: `id`, `name`, `kind`, `reachable`, `battery` (−1 unknown), `charging`, `can` (`ring`, `clipboard`, `files`) |
| `ongoing`, `ongoing-end` | an activity in the words of `org.grassfield.Ongoing1` (ADR-0052), twice a second at most. A call adds `phase` (`ringing`, `dialing`, `active`, `held`), `here` (its sound is on this computer) and `phone` (its Bluetooth address), and a change of these leaves at once |

### Permissions

| `SetPermission` | Words in the sheet | At pairing |
|---|---|---|
| `notifications` | Show its notifications here | on |
| `calls` | Say who is calling (its name or its number) | on |
| `files` | Send files and links here (links open in the browser, text goes to the clipboard) | on |
| `media` | Control what is playing, both ways | on |
| `clipboard` | Share the clipboard, both ways | asked in a sheet right after the pairing, off without an answer |
| `volume` | Change this computer's volume | off |
| `mirror` | Receive this computer's notifications | off |

Battery and Make It Ring need none. The calls of a phone connected in Bluetooth are not a permission of a paired device (that phone may not be paired in Connect,
nor have its app): they have their own switch, below. Every other plugin of the engine is closed, without a switch (`bridges/connect/src/Policy.cpp`). A device
paired again starts from this table.

`clipboard` is kept in `~/.config/grassfield/connect.json` (0600), not only in the engine's files: the engine's plugin is loaded while the session is
unlocked **and** the permission is on, so its own file says "closed" at each lock.

### The pane

Settings › Connect (`docs/specs/settings.md`): `apps/settings/qml/ConnectPage.qml` and its sheets. In a dev session it reads a canned state,
`GRASSFIELD_CONNECT_FIXTURE` (a file: `{"way": "on open", "state": {…}}`, ADR-0019), and changes nothing.

### Notifications

"“Pixel” wants to connect", with Open Connect as its click and no Accept: the code has to be compared. "Received from “Pixel”", one for the files
that arrive together. Their texts are the device's, escaped and cut. A click starts its program in a unit of its own.

**A phone's own** come under their app's name, "on “Pixel”" beside it, with their picture (CN-11). The service reads what the engine holds and sends the
notification; the engine's own copy is silenced (`kdeconnect.notifyrc`). At most 64 at a time. An answer is at most 4,000 characters; it is sent when
Return is pressed, and the notification goes. What the app posts again within 3 s, with the answer in it, comes without a sound. The field, its keys and its
states are the notification's (`docs/specs/notifications.md`), for any application that offers a reply, not for Connect alone.

### The clipboard

A copy is announced to the shell without its content, judged by the same filters as the history's (`x-kde-passwordManagerHint`, nspasteboard.org types,
a protected application at the front, the lock), and only then does the service tell the engine "send". The engine never sends by itself
(`autoShare=false`, `sendPassword=false`). A copy that came from a device does not go out again. While the session is locked the plugin is unloaded: nothing
leaves and nothing arrives. What arrived is in the clipboard as any copy, and in Search's history when it is on.

"Send Clipboard" in Quick Settings sends what is there now, on a click, after the same filters.

### Transfers

The engine reports its transfers to `org.kde.kuiserver`, KDE's name for "who shows progress". The service takes that name when nobody has it, answers the engine
only, and shows each transfer longer than half a second in In Progress: "Sending to “Pixel”", "2 files, 12.4 MB of 80 MB", Stop. Any other KDE application is
told to draw its own window, as without us. A folder being packed is an activity of its own, "Packing “Holiday”", with Stop.

### Calls

The sound and the calls come over Bluetooth, by the Hands-Free Profile, and PipeWire already speaks it: it offers this computer as a hands-free set without a
setting of ours (seen with PipeWire 1.6.12 and WirePlumber 0.5.21) and serves the calls on the session bus as `org.pipewire.Telephony`. `grassfield-connect` follows
that service (`Telephony.cpp`), decides (`Calls.cpp`) and shows each call as an activity. Nothing of it needs KDE Connect on the phone.

- **The sound** is refused (`RejectSCO`) from the moment a phone is seen until a call is answered or moved here, and again when its last call ends. A phone answered by hand
  keeps its sound. Answered here, the phone has 1.5 s to bring it, then it is asked once; a refusal is said ("The sound of the call stayed on the phone").
- **The name** is the phone's own word when PipeWire has it, else the one the paired phone announced for the same number (its last nine digits) in the last two minutes, else the
  number, else "Unknown Number". The phone itself is named by BlueZ (`BluetoothNames.cpp`).
- **What plays** pauses over MPRIS when one talks, wherever the sound is, and only what was paused by the call starts again, 0.7 s after the last one ends. The phone's own
  player, as the engine shows it, is left alone.
- **In the menu bar** (`docs/specs/menubar.md`): Decline and Answer in the capsule; in the popover Mute (this computer's microphone towards the call, never the microphone
  of other apps), Keypad (also the keyboard's digits, `*` and `#`) and Sound (the output list), only while the sound is here. `shell/overlay/CallControls.qml`,
  `shell/services/Audio.qml` (`muteCall`).
- **Not drawn**: placing a call, contacts, voicemail, conferences. While the session is locked a call shows as "In Progress", without a button (ADR-0052 D4).

## Fluidity

| What | Target | Where it stands |
|---|---|---|
| A copy reaches the other computer | 150 ms at most on a home network | 41 to 47 ms on the bench |
| A known device is back after wake or a network change | 5 s at most | the engine is asked at once; not measured with a device |
| An incoming call shows here | 1 s at most after the phone rings | not measured |
| At rest | no wake-up from Connect; P1 and P2 pass with it on | on the bench, the engine alone: see ADR-0093 |

A paired device that goes away stays in place, "Not Connected" with the time it was last seen: nothing jumps (P-7), also while the engine
restarts. After a wake or a network change (logind, NetworkManager), `grassfield-connect` asks the engine to look again; it does not poll.

## States, each in light, dark, French and at 1366 × 768

C3 adds: a call that rings, that one makes on the phone, that goes on here or on the phone, that waits; the keypad; muted; no phone in Bluetooth, one, several. C1 draws: off · not installed · being set up · on, no device · nearby, not paired · asking · asked by a device · refused, no answer, gone · paired and
connected · paired, not connected · firewall closed · another firewall · KDE Connect removed · the service stopped. C2 adds: the clipboard question · Quick Settings with one device, several, none
connected, none paired (no tile) · a reply being written, sent, refused · a transfer in progress, stopped, failed. **Not drawn**: an old phone app the engine
refuses; it writes it to its journal and does not say so on the bus.

## Security (R12)

- What arrives (names, codes, file names) is another machine's text: validated and bounded in `grassfield-connect`, again in Settings
  (`connectbus.cpp`, `Connect.js`), shown as plain text, with no markup and no link. At most 32 devices that are not paired are listed.
- The list of the engine's plugins is pinned by a test: a new one is written closed, and the test fails until someone reviews it.
- The root helper takes `on` or `off` and nothing else, from an active local session; its package, ports and networks are constants.
- A sender's request to open its file is refused; a link it sends does open in the browser, by the engine, while files and links are allowed.
- **A shell that is not there is a locked session**: no copy leaves or arrives until the shell says "unlocked".
- The socket is 0600 in a 0700 folder; each line is checked whole, and the 33rd bad one ends the connection. The transfer server answers the engine's bus
  name only.
- A path to send is absolute, exists, and is a file or a folder, not a socket or a device; packing runs `bsdtar` without a shell, on paths that cannot read as options, in the
  service's own unit (`MemoryMax=256M`).
- A caller's name and number are the phone's text: cut to 64 characters, shown as plain text, kept in memory for two minutes or the length of the call and never written, not even in the journal.
- For the review: a call can be answered, and its microphone opened, by a click only: no line from a device, and nothing on a bus of ours, does it. Any program of the
  session can do the same through PipeWire's own service, with or without Connect.
- For the review: `off` without a password; the engine runs without systemd hardening, since a browser it starts would inherit it.

## Tests

- `tests/unit/connect/tst_connect.cpp`: the policy, the engine's files, the devices, the pairing, the notifications, over a fake engine on a private bus; the socket, the clipboard's rule, a phone's notifications and the answer, the transfers, the sending.
- `tests/shell/connect_link.sh`: the shell's real services and Quick Settings over a pretend service and a pretend clipboard helper;
  `tests/shell/clipboard_helper.sh` (section 11): the announce mode; `tests/shell/notif_reply`, `tests/unit/tst_connect.qml`, `tst_notifhistory.qml`.
- `tests/unit/files/tst_connectdevices.cpp`, `tests/unit/tst_filesshare.qml`, `tst_filesbrowser.qml`: Files.
- `tests/integration/connect_carry.sh`: the real engine and a pretend phone; the clipboard, the answer, files both ways, Stop, the lock.
- `tests/integration/connect_calls.sh`: the installed PipeWire and WirePlumber, and a pretend phone that speaks the Hands-Free Profile
  (`tests/fixtures/fake-bluez-phone.py`): ringing, answering, the keypad, a second call, hanging up, declining, answering on the phone, the switch. No radio, so no sound.
- `tests/shell/menubar_call.sh`: the real menu bar and popover with a call, over the service's own lines; `tests/unit/tst_ongoing.qml`.
- `tests/integration/connect_engine.sh`: the real engine and a pretend phone, on a private bus and network; SKIPs without KDE Connect.
- `tests/shell/connect_set.sh`: the command and the helper with stand-ins; `tests/integration/connect_helper.sh` (bare command): the real ufw, polkit,
  pkexec and pacman in a throwaway container.
- `tests/unit/settings/tst_connectbus.cpp`, `tests/unit/tst_connectpage.qml`, `tests/visual/connect-pane.sh` (nested captures): the pane.
- Development runs never touch the owner's devices: with `GRASSFIELD_DEV=1` the service refuses the default session bus (ADR-0019).
- **By the owner, before it ships**: an Android phone through Omarchy's firewall, a second Grassfield computer, sleep and wake, a change of Wi-Fi; an answer to
  WhatsApp, Messenger and an SMS; the clipboard both ways; the field's keyboard focus on Hyprland; **a call on an Android phone and on an iPhone**, answered here and on the
  phone, with its sound, its echo, Mute, a headset, a second call, and music playing.
