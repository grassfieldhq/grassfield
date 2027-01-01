# Connect spec · platform-engineer, shell-engineer, apps-engineer · ADR-0103

**Lots C1 to C7 are built**, in `main` since the owner's request of 2026-12-26 (Q-132, to be confirmed), off by default. Each change
updates this file. Rules: cahier § 6.16 (R-6.16.1 to R-6.16.8), decisions Q-131 to Q-139.

Naming: the feature is **Connect** (fr « Connect »), "Grassfield Connect" where the name stands alone. Internal: `bridges/connect/`,
`grassfield-connect`, `org.grassfield.Connect1`. A visible string names no protocol, and one engine only, KDE Connect: it is the app to install
on a phone and the package that turning Connect on installs. A phone and a service are called by their real names, iPhone, Android, WhatsApp (R-4.8.6);
the names that other systems give to such features stay out (`tests/ci/ui_names.py`).

## Behaviour

| # | Requirement | Lot |
|---|---|---|
| CN-1 | **Off by default.** Off: no process, no socket, no open port. Settings › Connect says what it does and what turning it on changes, beside one switch: what is installed and opened, or, when neither has to be, that the devices of the network then see this computer and its name and that the paired devices are kept. `grassfield-connect-set` is the same switch as a command | C1 built |
| CN-2 | Turning it on installs what is missing and opens the firewall to private networks, with one administrator password for both; a step that fails says so and can be tried again, and a password request that the person closed says nothing. Turning it off stops the service and closes the firewall, without a password; the paired devices are kept | C1 built |
| CN-3 | **Devices nearby** appear by themselves, with their name and the symbol of their kind (phone, tablet, laptop, desktop, television). None found: "Search Again", what to install on the device, and "Add Address…" for a network that keeps its devices apart, such as a VPN. Two devices of the same name are told apart by the end of their identifier, "Pixel 9 (3f9a)", wherever a name is shown (Settings, Quick Settings, Files, Messages, notifications); a paired one is only so marked beside another paired one, never because of a stranger that takes its name | C1 built |
| CN-4 | **Pairing**, asked from either side: a sheet with the device's name and the same 8-character code as on the other screen; Pair or Don't Pair, and Return never pairs; it stays from the question to its end, then closes, or says that the device did not accept, did not answer in time or left, with Try Again. **Both people compare**: asked from here, the other device accepts first, then the person answers here, and until then the device may do nothing, also when it asks at the same moment. Another code during the question holds Pair again. The policy of ADR-0103 D3 is written before the answer is sent. One notice at a time, and three devices that wait at most: one more is refused. The answer is only in that sheet, so never while the session is locked | C1 built |
| CN-5 | **A device's sheet**: connected or last seen, battery, Make It Ring, its permissions, Unpair… (asked first). What is asked in the sheet and fails is said in it. What a device can't do is not offered as a switch: one line names it, "Its app does not offer: …" (R-6.16.6) | C1, C2 built |
| CN-6 | Received files go to Downloads, never over an existing file; a notification offers Open and Show in Folder. A program, a script or a web page has no Open. Only while this computer is unlocked | C1 built |
| CN-7 | **Clipboard**: a copy that passes ADR-0034's filters reaches the other devices, and theirs reaches this one. Never a secret, a protected app's copy, or anything while locked. Off for a device: neither way. **Off until the person says otherwise**: the pane asks once, right after a pairing ("Share the clipboard with “Pixel”?", Share or Not Now), in the words of its switch: a phone's or a tablet's own copies are sent from its app, and what is held back is what a password manager marks as secret: the sheet says that any other password goes too. The question comes by itself, so nothing answers it for the time of a double click | C2 built |
| CN-8 | **Quick Settings**: a Connect tile once a device is paired (its name and battery, or "2 devices"); its detail lists them with Ring, Send Clipboard, Send Files…, Open Its Messages and Open Its Files, each only where the device allows it, and "Connect Settings…" last | C2, C6 built |
| CN-9 | **Files**: Share › the paired devices that are reachable, then LocalSend. A folder is sent as a zip archive. (Dropping items on a device in Quick Settings was planned and is not built: the panel closes at the first press outside it, so it cannot be open during a drag) | C2 built |
| CN-10 | A transfer either way is an In Progress activity (ADR-0052) with its size, its device and Stop. A sending too short to be shown under way shows as finished when the engine reported it whole, else as not confirmed. One that breaks says so in a notification, unless the person stopped it | C2 built |
| CN-11 | **A phone's notification** shows under its own app's name, with "on <device>". **It is answered in place** (R-6.16.7) when it came with a reply (`replyId`): a field in the notification, Return sends, Esc keeps the text, one reply per notification, text only; the engine carries it (`kdeconnect.notification.reply`, tried on the bench). Without a reply, no field. Dismissed here, dismissed there. Calm applies. Never sent back to where it came from. Not drawn: the buttons the phone's app put on it ("Mark as read"), which the engine does not give | C2 built |
| CN-12 | **Calls** of a phone paired in Bluetooth, any phone, without an app, those of WhatsApp, Telegram and others included when the phone gives them to its hands-free equipment (an iPhone does): this computer opens the link of its calls itself as soon as the phone is near, and leaves it closed when the person closed it. An incoming call brings the In Progress capsule forward (Q-51) with the caller's name, or number when nobody knows it, Decline and Answer, for as long as it rings; during it, the bar says who it is with and since when, and its popover has Hang Up, Mute, Keypad and the output. A second call is answered over the first, which waits (Resume). Calm lets it through when the person said so. What plays here pauses while one talks and goes on after | C3 built |
| CN-13 | The sound of a call goes to the computer only when it is answered here ("Move the Call Here" brings it later); the phone can take it back at any time, and it is then not asked again | C3 built |
| CN-17 | A paired phone that is **not** connected in Bluetooth only says who is calling, in a notification without a button (the permission "Say who is calling"); its name also names the number that rings in Bluetooth | C3 built |
| CN-14 | **Continue on <computer>** in the Window menu of an app that can say what it shows; the other computer offers it, and opens it on a click only | C4 built |
| CN-15 | **Resume the Session of <computer>**: named desktops, their apps and documents, as a list with check boxes; what can't be opened here is said | C4 built |
| CN-16 | **An iPhone's notifications, without an app**, over Bluetooth: under their app's name with "on <phone>", up to two buttons under the phone's own words; what it does not let an app answer has no reply field (its messages do: CN-22). Gone there, gone here; closed here, it stays there. Off until the person adds the phone with "Add iPhone…" | C5 built |
| CN-18 | **A phone's files in Files**: a place of the sidebar for each phone that lets its files be read, opened by a click as a volume is, then one for each other storage of it (a card), and Eject. Nothing is mounted before that click. They are read and written over the network; the phone's app says which folders it shows | C6 built |
| CN-19 | **Messages**: the SMS of an Android phone, read and answered in an app of their own (`docs/specs/messages.md`), with the names of the phone's contacts. Off until the person says so. The phone keeps the messages: a message sent is confirmed when the phone gives it back; one read here stays unread there, since the protocol has no word for it | C6 built |
| CN-20 | **One mouse and one keyboard.** Between two Grassfield computers: the pointer pushed past the edge of the screen where the other one stands goes there, with the keyboard, and comes back by the edge at which it arrived, or with Super+Shift+Esc. A phone's app moves the pointer and types here, as a trackpad and a keyboard. Two switches, both off: what a device may do here, and what this mouse does there. Never while this computer is locked or asks for a password | C6 built |
| CN-21 | **An iPhone's messages**, SMS and iMessage, in Messages, over Bluetooth and without an app: read, answered, begun, with the names of its contacts. A switch of its own in Settings › Connect, off; the iPhone's owner allows it there too, and what to do on it is said until it is done. **Said, not hidden** (R-6.16.6): a group is read but not answered from here, and what the iPhone does not give (pictures, a group's other people, older messages) stays on it | C7 built |
| CN-22 | **An iPhone's message is answered in its notification** (R-6.16.7), when it is certain who wrote it: the notification has a name and words only, so the message is looked for among the iPhone's own. Found, one person: a field. A group, two that could be it, or none: no field | C7 built |
| CN-23 | **WhatsApp and Messenger on an iPhone**: the iPhone gives no way to write in their place, so their notification has no field but a button, "Reply in WhatsApp Web" or "Reply in Messenger", which opens the maker's own page; WhatsApp's on the conversation itself when the contacts name one number for that person, with its country | C7 built |
| CN-24 | **A phone is added from a guide**: Add Phone… shows three drawn steps, the first one a QR code that opens KDE Connect in Google Play, F-Droid or the App Store; the phone shows under them as soon as it is found, with Pair…, and stays there for the last step, with What It May Do… once it is paired (its sheet, where its messages are allowed). When none has come after 30 s, the guide says what may keep it away. Add iPhone… has its three steps drawn too, and each guide leads to the other | after C7, built |
| CN-25 | **A page goes on on another device** (R-6.16.9, ADR-0110): "Continue on “Pixel 9”" in the Window menu of any browser, one row for each device that may have files, and Super+Ctrl+B. The browser gives the address by its own keys, on the command only; a page that the browser says is private stays here, and that is said. On a phone it opens in its default browser. The other way is the phone's own "share", which opens the page in the browser chosen here | built |
| CN-26 | **A call is placed from here** (R-6.16.10, ADR-0111), with a phone whose calls come here: a name or a number in Search, the Call button of a conversation in Messages, or the keypad of Phone (R-6.16.11, ADR-0112, `docs/specs/phone.md`). The call shows in the menu bar as soon as the phone says it has begun, and its sound comes here. Return calls nobody unless it was asked for by its word ("call ewa") or chosen. Digits only, never a code; never while locked; one call at a time | C3 built |

## Parts

| Part | What it is |
|---|---|
| `/usr/bin/grassfield-connect` (`bridges/connect/`) | The service: writes what each device may do, follows the engine on the session bus, sends the notifications, serves `org.grassfield.Connect1`. QtCore, QtDBus, QtNetwork; no network socket. Serves `connect/1` to the shell and KDE's transfer views (`org.kde.kuiserver`) to the engine |
| `grassfield-connect.service` | Its user unit, enabled for one account by `grassfield-connect-set on` and never by the package; the Grassfield session only; ready once every known device has its policy |
| `grassfield-connect-engine.service`, `grassfield-connect-engine` | KDE Connect's daemon, started after ours and gone with it, with `packaging/connect/kdeconnect.notifyrc` and `packaging/connect/xdg-open` in its environment (ADR-0103, lot C1) and KDE's job library loaded beside it, without which Arch's build reports no transfer (lot C2) |
| `app-org.kde.kdeconnect.daemon@autostart.service.d/10-grassfield.conf` | Keeps the package's own autostart entry out of the Grassfield session; the Omarchy session is not changed |
| `grassfield-connect-set [on \| off]` | The person's command, run by Settings too. Without a word it prints `on` or `off`, then `open`, `closed`, `none` (no firewall), `other` (not ufw) or `missing` (no engine). `open`: all the IPv4 rules are there, discovery (UDP) and transfers (TCP), Connect's or the person's own; with some of them only it is `closed`, and can be opened again. Exit codes in its header |
| `grassfield-connect-helper on \| off` | The root program of the actions `org.grassfield.connect.turn-on` (an administrator's password) and `.turn-off` (none). Installs through `grassfield-store-helper`, writes and removes the ufw rules marked `grassfield-connect` |

| `grassfield-connect-messages.service` | BlueZ's `obexd` (package `bluez-obex`), only while an iPhone whose messages are allowed is connected, and while the contacts of a phone whose calls come here are read; gone with Connect. Two of its parts are loaded, the transport and the notices of new messages: it offers nothing of this computer, where BlueZ's own unit would offer its files. The person's own `obexd` is used when it runs already |
| `grassfield-connect-class.service`, `grassfield-connect-class hands-free \| computer` (`bridges/connect/class/`) | Makes this computer's Bluetooth say that it is hands-free equipment, and puts back what it was. Root, by two polkit actions without a password; see "An iPhone's messages" |
| `grassfield-clipboard-helper --announce` | Says that something was copied and what kind, never what (`docs/specs/clipboard.md`); run by the shell only while a device that may have the clipboard is connected |
| `shell/services/Connect.qml`, `ConnectLogic.js` | The shell's end of `connect/1`: the devices for Quick Settings, a copy that passed the filters, the lock, the activities handed to `MenuBridge` |
| `bridges/connect/marker/`, in `/usr/lib/grassfield/connect/plugins/kdeconnect/` | A plugin for the engine with a description and no code: two Grassfield computers know each other by it (see "Between two Grassfield computers"); a second one says that they may share a pointer |
| `grassfield-connect-input receive \| return` (`bridges/connect/input/`) | Run by the service while a device may move the pointer here, or this pointer may leave: see "One mouse and one keyboard" |
| `engine-types.so`, `packaging/connect/sshfs`, `packaging/connect/fusermount` | Beside the engine, for it alone: a type it forgets to declare on the bus, and the two commands with which it shows a phone's files |
| `packaging/xdg/xdg-desktop-portal/portals/grassfield-connect.portal` | The RemoteDesktop portal of the Grassfield session, answered by `grassfield-connect-input` for the engine and refused to anyone else |
| `apps/messages/` | Grassfield Messages (`docs/specs/messages.md`) |
| `apps/phone/` | Grassfield Phone (`docs/specs/phone.md`) |
| `shell/services/SessionResume.qml`, `ResumeLogic.js`, `shell/overlay/ResumePanel.qml` | The shell's part of Continue on and Resume Its Session: what is open here, the list of what is open there, opening each thing on its desktop |
| `apps/shownwindows.h` | In Files and Preview: what each window shows, on `org.grassfield.Shown1` |
| `apps/files/src/connectdevices.cpp` | Files' end, over `org.grassfield.Connect1`; it never starts the service |

Ports: UDP 1716 and TCP 1716 to 1764, from 10/8, 172.16/12, 192.168/16, 169.254/16, fc00::/7 and fe80::/10.

### `org.grassfield.Connect1`

`/org/grassfield/Connect1`, described in `bridges/connect/dbus/org.grassfield.Connect1.xml` (a test compares it with the object). `State` answers one
JSON document, version 1: `engine`, `name`, `addresses` and `devices`, each with `id`, `name`, `kind`, `pairing` (`none`, `asked`, `asking`, `paired`,
or `confirming`: asked from here, accepted there, waiting for `AnswerPairing`, which carries the code that the person compared: a yes to another one is `Unknown`, and a device that asks is read again right before the yes goes out; a no while our own question is on its way calls it off, and a no that crosses the device's yes unpairs it), `reachable`, `code`, `failure` (`refused`, `timeout`), `battery`, `charging`, `lastSeen`, `canRing`, `usable` and `allowed`. `Changed` says to read it
again, at most every 100 ms. `RequestPairing` answers once what became of the question was read from the engine: the next `State` has it, or the
refusal. The other methods act: `Refresh`, `RequestPairing`, `AnswerPairing`, `Unpair`, `SetPermission`, `Ring`, `AddAddress`,
`RemoveAddress`; an error is `.Error.Unknown`, `.Invalid` or `.Failed`.
The list of devices, the name and the addresses that the engine does not answer for are asked again, 2 s after each failure and five times at most; until the addresses were
read, `AddAddress` and `RemoveAddress` answer `Failed`, because the engine takes the list whole.

`phones` lists the phones paired in Bluetooth that have calls to give, near or not, and neither the computers that offer the same profile nor a blocked phone: `address`, `name`, `calls` (shown here or
not, on until the person says no; kept as `withoutCalls` in `connect.json`), and `link`, that of its calls: `away` (the phone is), `opening`, `closed` (the phone is there and its calls do not come: it refused, somebody closed it, or PipeWire does not serve them) and
`open` (they can come), and `names` (false when the phone gave no contact: its calls show numbers). `SetCalls(address, on)` changes `calls`.

`alerts` is what CN-16 needs: `available` and `name` (this computer's Bluetooth can be found, under that name), `inviting`, and `phones`, the paired phones
that have the service or were added: `address`, `name`, `on` (kept as `alerts` in `connect.json`) and `state` (`away`; `waiting`: connected, nothing heard yet;
`live`). `SetAlerts(address, on)` changes one. `InvitePhone(on)` shows this computer to the phones around, for five minutes at most. Each also has `connected`, `messages`
(kept as `texts` in `connect.json`, changed by `SetTexts`) and `messagesState` (`away`, `waiting`, `refused`: not allowed on the phone, or no longer; `ready`). Its address stands for a
device in `Conversations`, `Conversation`, `People`, `Answer` and `WriteTo`. A device and a phone of `alerts` have `caller`, the Bluetooth address of the phone that places
their calls: itself, or the one of the same name, or the only one this computer knows; empty for none now, for two of the same name and for one whose calls stay on it. `Call(phone, number)` places one with it (CN-26). `Callees(words)` gives the five people at most whom Search would offer for these words, and none while the session is locked. A conversation says `answers`: whether it can be answered from here.

A device also has `edge` (`left`, `right`, `above`, `below`, or empty), changed by `SetEdge`, and `files`: `state` (`closed`, `opening`, `open`) and `folders`
(`name`, `path`). `OpenFiles(id)` answers with the first folder once it can be read, within 15 s; `CloseFiles(id)` takes them away.

`Conversations`, `Conversation`, `People`, `Answer`, `WriteTo`, `Call` and `MessageFile` are what Messages asks (José asks the first two when the person lets him look through their messages, `docs/specs/jose.md` section 9); `MessagesChanged(device, thread)` says to ask again. Their
JSON is in the XML file. They answer `off` or `.Unknown` for a device that is not paired or not allowed.

`SendFiles(id, paths)` takes absolute paths of files and folders that can be read, 500 at most, or refuses them all.

### `connect/1`, the socket to the shell

`$XDG_RUNTIME_DIR/grassfield/connect.sock` (0600, one shell at a time), one JSON object a line, 256 KiB at most. Beside it the file `connect-ready` exists
while the service listens: the shell watches that file and never polls for a service that is off. A link that is lost while that file is there (the
service was killed and is back, or it turned a restarted shell away because it still held the one before) is tried again after 2 s, then twice as
long each time, a minute at most; a `state` brings 2 s back. What the shell asked with a `seq` and that has no answer after 30 s is answered
`failed` by the shell itself (nobody, for `people`), as when the service goes away, and an answer that comes later is ignored: the service answers
by itself within 12 s (stability audit ST-C12; `shell/services/ConnectLogic.js`, `tests/shell/connect_link.sh`).

| From the shell | |
|---|---|
| `hello` (`v`: `connect/1`) | first |
| `lock` (`locked`, `authorizing`) | the session was locked or unlocked, or a password is asked for (`authorizing`, false when it is not said). Until it says "unlocked", and as soon as the shell leaves, the session counts as locked |
| `changed` | the clipboard changed and may not leave: what was waiting is dropped |
| `copied` (`pid`) | a copy that passed ADR-0034's filters: it goes to the devices that may have it, unless the engine itself made it |
| `ring`, `send-clipboard`, `choose-files` (`seq`, `device`) | answered by `answer` (`seq`, `error`: empty, or a sentence for the person). `choose-files` opens the desktop's file chooser (the portal) |
| `send-files` (`seq`, `device`, `paths`) | the files held in the menu bar (`docs/specs/menubar.md`) go to the device, folders packed as the chooser's: 1 to 64 absolute paths, else the line is refused whole. Answered by `answer` |
| `continue` (`seq`, `device`, `window`: `app`, `name`, `title`, `pid`, `url`) | offers what this window shows to another Grassfield computer |
| `page` (`seq`, `device`, `url`) | the page `url` for the browser of that device: http or https, 4,096 characters at most, without a password in it. Answered by `answer`, with `address` for what is not one |
| `people` (`seq`, `words`) | who can be called: `people` comes back (`seq`, `people`: [`name`, `number`, `phone`], five at most), empty while locked |
| `call` (`seq`, `phone`: its Bluetooth address, `number`) | places a call; `answer`: empty, or `unknown`, `busy`, `failed`. The service tells the person why |
| `contacts` (`seq`, `words`) | who can be written to: `contacts` comes back. A contact goes with the words when each of them begins one of its words, in any order and without its accents, or when they are three digits or more of its number |
| `write` (`seq`, `device`: an identifier of the engine or an iPhone's Bluetooth address, `number`, `text`) | the phone sends this message (ADR-0127 D-8), by the way of `WriteTo`; `answer`: empty once an iPhone took it, `given` once it is on its way to an Android phone, which does not say what became of it, or `unknown` (not connected any more), `invalid`, `failed` (nothing was sent), `unconfirmed` (the phone did not say that it took it: it may have been sent). Refused while locked. The shell sends it for the press of a button and for nothing else |
| `ask-session` (`seq`, `device`) | asks what is open there: `session` comes, then `answer`; or `answer` alone with `closed`, `busy`, `silent` or `unknown` |
| `take` (`device`, `id`, `items`) | the items of that session to open here, by their number: an `open` comes for each |
| `windows` (`id`, `desktops`: `name`, `windows`) | the answer to the service's `windows` |
| `ongoing-action` (`id`, `action`) | the Stop of a transfer; of a call: `answer`, `decline`, `hang-up`, `resume`, `move-here`, `tone-0` to `tone-9`, `tone-star`, `tone-hash` |

| From the service | |
|---|---|
| `state` | the paired devices: `id`, `name`, `kind`, `reachable`, `battery` (−1 unknown), `charging`, `can` (`ring`, `clipboard`, `files`, `session`, `messages`, `browse`); and `callers` (`phone`, `name`, `contacts`: how many people it told of), the phones a call can be placed with now |
| `people` (`seq`, `people`) | who can be called, for the words of that number |
| `contacts` (`seq`, `phones`, `more`, `people`: [`name`, `number`, `device`, `phone`]) | who can be written to, five at most, by the phones that give their messages and are connected, over all of them those that have the words whole first; `phones`: how many there are, 0 while locked; `phone`: its name; `more`: others go with the words |
| `windows` (`id`) | another computer that may ask, asks what is open here |
| `session` (`device`, `id`, `desktops`: `name`, `items`: `app`, `name`, `title`, `kind`, `host`, `size`, `standing`) | what is open there. `kind`: `app`, `file`, `folder`, `url` (`host`: where that page is). `standing`: `here`, `copy` (the document comes to Downloads), `absent` |
| `open` (`device`, `id`, `item`, `kind`, `app`, `path`, `url`, `page`, `safe`) | something to open now, that the person chose; `id` is empty and `item` −1 for an offer |
| `ongoing`, `ongoing-end` | an activity in the words of `org.grassfield.Ongoing1` (ADR-0052), twice a second at most. A call adds `phase` (`ringing`, `dialing`, `active`, `held`), `here` (its sound is on this computer) and `phone` (its Bluetooth address), and a change of these leaves at once |

### Permissions

| `SetPermission` | Words in the sheet | At pairing |
|---|---|---|
| | **This computer may** | |
| `messages` | Read and send its text messages (with the names of its contacts) | off |
| `browse` | Open its files (the phone asks its owner too) | on |
| `input` | Use this mouse and keyboard on it (another Grassfield computer only), with where it stands | off |
| | **This device may** | |
| `notifications` | Show its notifications here | on |
| `calls` | Say who is calling (its name or its number) | on |
| `files` | Send files and links here (links open in the browser, text goes to the clipboard), and receive ours, while this computer is unlocked | on |
| `media` | Control what is playing, both ways | on |
| `clipboard` | Share the clipboard, both ways | asked in a sheet right after the pairing, off without an answer |
| `session` | Ask what is open here (another Grassfield computer only) | off |
| `volume` | Change this computer's volume | off |
| `mirror` | Receive this computer's notifications | off |
| `control` | Move the pointer and type here | off |

Battery and Make It Ring need none. The calls of a phone connected in Bluetooth are not a permission of a paired device (that phone may not be paired in Connect,
nor have its app): they have their own switch, below. Every other plugin of the engine is closed, without a switch (`bridges/connect/src/Policy.cpp`). A device
paired again starts from this table.

`files`, `clipboard`, `session`, `control` and `input` are kept in `~/.config/grassfield/connect.json` (0600), not only in the engine's files: the engine's plugin is loaded while
the session is unlocked **and** the permission is on, so its own file says "closed" at each lock, and again when the service starts and stops. `control` and `input` also close while a password is asked for
(`SessionState.authorizing`). A device that KDE Connect paired by itself starts with `files` as its own file has it, and with the others off.

At the lock the engine drops the plugin of `files` with what it was receiving or sending: a transfer under way stops there, and has to be sent again after the unlock. A folder that was still being packed
leaves after the unlock.

`unconfirmed`, in the same file, lists the devices asked from here that have no answer yet. One that left before its answer and then asks by itself is announced like any other, with everything closed until the person's yes. The code is in memory only: when the service starts again before the answer there is nothing left to compare, and it unpairs the
device.

The sheet shows the switches in these two groups, and only those the device can use. The edge starts on the right, or on the next one that no other device has.

### The pane

Settings › Connect (`docs/specs/settings.md`): `apps/settings/qml/ConnectPage.qml` and its sheets. In a dev session it reads a canned state,
`GRASSFIELD_CONNECT_FIXTURE` (a file: `{"way": "on open", "state": {…}}`, ADR-0019), and changes nothing.

**Adding a phone** (CN-24, owner decision Q-139; `ConnectAppSheet.qml`, `ConnectSteps.qml`, `ConnectPicture.qml`, Grassfield.Ui's `QrCode`, `ConnectApp.js`): opening the guide looks for devices once, as Search Again does. Only phones and tablets show in it; one that was paired before
it opened does not, one paired meanwhile does. Add Phone… is off while the firewall is closed (the pane says so above it): no phone would show. The code to compare opens above it, then the clipboard's question or the phone's sheet, and the keyboard comes back to it.

- **The codes** are written in `ConnectApp.js`: the three addresses never change with the person or the computer, so nothing makes a code here and nothing is asked of the network. A code holds the store's address and nothing else, neither this computer's name nor its
  address on the network: KDE Connect has no address that pairs a device. `tests/unit/tst_connectapp.qml` reads each one back, module by module. When a store moves the app, the address and its code change together (the file says how they are made).
- **What it says of the app** is what KDE's own pages say: open it on the same network, choose the computer, compare the code. The words of its buttons are not quoted: they were not checked on a phone.
- **On an iPhone** the app carries files and the clipboard while it is open; the rest comes over Bluetooth, without it (below).
- **The pictures** are Grassfield's (design-system 12.20): a phone of no maker, symbols and lines, no word and no maker's screen.

### Notifications

"“Pixel” wants to pair", with Open Connect as its click and no Accept: the code has to be compared. "Received from “Pixel”", one for the files
that arrive together. "The files were not sent to “Pixel”" and "Not everything arrived from “Pixel”", for a transfer that broke (below). Their texts are the device's, escaped and cut. A notice whose title names who wrote on the phone
carries the phone's name as the phone's own notifications do (`x-kde-origin-name`): the history keeps the app, the phone's name and the time of it. A click starts its program in a unit of its own.

**A phone's own** come under their app's name, "on “Pixel”" beside it, with their picture (CN-11). The service reads what the engine holds and sends the
notification; the engine's own copy is silenced (`kdeconnect.notifyrc`). At most 64 at a time. An answer is at most 4,000 characters; it is sent when
Return is pressed, and the notification goes. What the app posts again within 3 s, with the answer in it, comes without a sound. The field, its keys and its
states are the notification's (`docs/specs/notifications.md`), for any application that offers a reply, not for Connect alone.

### The notifications of an iPhone

An iPhone offers its notifications to a computer it is paired with over Bluetooth Low Energy (ANCS: ADR-0103, Sources). **It comes to us**: the computer says over
Bluetooth that it is looking for that service (`Advertisement`, BlueZ's `LEAdvertisement1` with `SolicitUUIDs`), and the phone connects by itself, then and each time it
comes back in reach. `Bluetooth` follows BlueZ, read only; `AlertSession` is one phone while it is connected; `AlertProtocol` is the bytes; `PhoneAlerts` makes
the notifications. No scan is started, and pairing stays where it is: the phone or Settings › Bluetooth asks, the shell's pairing sheet shows the code.

**It is paired as a car kit is, first** (lot C7): while the sheet is open this computer can be found by any phone (`Discoverable`) and says that it is hands-free equipment; the iPhone lists it and
pairs over both kinds of Bluetooth at once. The search for its notifications is only said once a paired iPhone is there. Said before, the iPhone pairs with that part alone, and its messages and its calls need
a second pairing.

| When | What this computer says over Bluetooth |
|---|---|
| No phone was added, or every added phone is heard | nothing |
| The sheet of Add iPhone… is open (five minutes at most) | its Bluetooth name and that it is hands-free equipment, visible to all; then, once an iPhone is paired and there, the service it looks for |
| The messages of an added iPhone are allowed | that it is hands-free equipment, to who is connected or asks its address |
| An added phone is away, or silent | the service it looks for, without a name and not visible to all |

- **Adding**: while the sheet is open, a paired phone that comes with the service and did not have it before is added. A phone that is not paired never is, nor one that was
  there already and is off: its switch is in the pane.
- **The phone's owner decides last**, in the phone's Bluetooth settings, and the phone does not say that it waits for that: it stays silent ("Connected – nothing received yet"). The
  channels are opened again after 4 s, then less and less often up to every 10 min; while the sheet is open, every 16 s at most.
- **What is shown**: a new notification; one that was there before is shown only if it is newer than the last visit, so never at the first connection. Silent there, silent
  here. The app's name is asked once for each app and visit. Changed there, changed here, unless it was closed here.
- **A call that the phone notifies** is one call here, in the menu bar (CN-12): its notification waits 1.2 s for it, and goes when the call shows. Its name is the call's name, since a phone
  seldom gives it with the call. If the link of the calls is not there, the notification shows with Answer and Decline, the link is asked for at once, and Answer brings the sound here
  too; with this phone's calls switched off, the phone alone answers. A sound that does not come within 12 s is said ("The sound of the call stayed on the phone"), with what to do: a phone that was added without its calls has to be added again.
- **Buttons**: at most two, with the phone's own words, because what they do is the app's to know (except for a call: Answer and Decline, since the sound comes here with them); nothing is sent to the phone but what a click asks for. That is why closing one
  here does nothing there. What failed is said.
- **Coming back**: the phone numbers its notifications anew at each visit. The same one (app, date, title, text) keeps its place; what the phone does not tell again within 10 s
  is closed.
- One question at a time, 5 s for an answer, 256 notifications waiting at most (the new ones first), 64 shown.

### The clipboard

A copy is announced to the shell without its content, judged by the same filters as the history's (`x-kde-passwordManagerHint`, nspasteboard.org types,
a protected application at the front, the lock), and only then does the service tell the engine "send". The engine never sends by itself
(`autoShare=false`, `sendPassword=false`). A copy that came from a device does not go out again. While the session is locked the plugin is unloaded: nothing
leaves and nothing arrives. What arrived is in the clipboard as any copy, and in Search's history when it is on. The copy that an emoji's insertion gives back is
never sent, and the last copy of an application that was closed does not go out a second time by itself (`docs/specs/clipboard.md`).

"Send Clipboard" in Quick Settings sends what is there now, on a click, after the same filters.

### Transfers

The engine reports its transfers to `org.kde.kuiserver`, KDE's name for "who shows progress". The service takes that name when nobody has it, answers the engine
only, and shows a transfer in In Progress once the engine has reported it for a second: "Sending to “Pixel”", "2 files, 12.4 MB of 80 MB", Stop. Any other KDE application is
told to draw its own window, as without us.

- **A short sending** shows as finished, for the usual time of that moment (ADR-0074), when it ended within that second and the engine reported it whole. The engine says nothing at all of what lasts less than half a second, whether it arrived
  or the device refused it at once: the service waits a second after the engine took the files, then shows it for three seconds, "Its arrival is not confirmed", never as finished. It shows nothing when the device left meanwhile or when the
  engine reported a transfer. What arrives has its notification instead.
- **A transfer that breaks** is told a second after its end: "The files were not sent to “Pixel”" or "Not everything arrived from “Pixel”", and why ("It is not connected any more.", "This computer was locked before the end.", "The transfer stopped
  before the end. Try again."). Broken: the engine gave an error, or a sending ended short of its size; what arrives counts as cut short of its size only at the lock. Nothing is said when Stop was pressed here, when the device was unpaired or its permission taken
  away, or for a document asked for by "Resume the Session", which has its own sentence. A sending that fails within half a second is not told by the engine, so not by us.

A folder being packed is an activity of its own, "Packing “Holiday”", with Stop. Its archive is removed
once nothing is being sent, one minute after the engine was given it at the earliest, since the engine does not say when it begins one; at once when the engine refuses it.

### Calls

The sound and the calls come over Bluetooth, by the Hands-Free Profile, and PipeWire already speaks it: it offers this computer as a hands-free set without a
setting of ours (seen with PipeWire 1.6.12 and WirePlumber 0.5.21) and serves the calls on the session bus as `org.pipewire.Telephony`. `grassfield-connect` follows
that service (`Telephony.cpp`), decides (`Calls.cpp`) and shows each call as an activity. Nothing of it needs KDE Connect on the phone.

- **The link** (`CallLink.cpp`). PipeWire serves the calls of a phone whose hands-free link is open, and opens none; `bluetoothd` opens it by itself only when the phone comes over the usual Bluetooth. An iPhone
  that is near comes over the low-energy one, for its notifications: it then rang here with Answer and Decline, and neither the call nor its voice could come (found on 2026-12-29). So the service asks
  `bluetoothd` for that link (`ConnectProfile`, the calls' and no other), for the phones of `phones` whose switch is on:
  - 1.5 s after the phone is there; 6 s when it came over the usual link, which opens this one by itself most often;
  - at once when the phone notifies a call, or says over the network that it rings (under the name it has in Bluetooth), when Answer is pressed, and when its switch is turned on;
  - for a phone that does not come by itself (an Android phone): 4 s after Bluetooth is on, when the computer wakes, and when any phone says over the network that it rings, at most once every 30 s. An iPhone that
    is away is left alone: `bluetoothd` would be busy with that call when it comes;
  - after a failure, again after 8 s (1.5 s when it rings or was answered: somebody waits), then twice as long each time up to 10 min, for as long as the phone is there. A link that lasted a minute starts that over; so does one that was lost by distance (`bluetoothd` says why a link ended).
- **Whoever closes it is heard.** A phone that was disconnected here, or whose link was closed on the phone, is left alone until it rings, comes back, or its switch is turned on; one that was disconnected here,
  until it comes over the usual Bluetooth. Bluetooth or PipeWire that starts again forgets it. Switching its calls off closes the link that this service opened.
- **Music** that comes within 20 s of our request goes back to the phone, if the phone was away or there over the low-energy link alone when we asked: nobody had asked for it. In every other case it is not touched.
- **The sound** is refused (`RejectSCO`) from the moment a phone is seen until a call is answered or moved here, and again when its last call ends. A phone answered by hand
  keeps its sound. Answered here, the phone has 1.5 s to bring it, then it is asked once; a refusal is said ("The sound of the call stayed on the phone").
  The phone can be in a call when we open the link, and send its sound before it is told not to: the link is then closed, which gives the sound back.
- **The name** is the one the phone announced for that number (its last nine digits) in the last two minutes, over the network or, for a call that rings, in its own notification; else the one of the phone's contacts; else PipeWire's, else the number, else "Unknown
  Number". A notification gives its name to the call it announced and to no other: it is forgotten when the notification leaves, when the phone leaves, and after two minutes. (Two calls that ring at
  once on one phone, of which the link brings one only, cannot be told apart.) The phone itself is named by BlueZ (`Bluetooth.cpp`).
- **The phone's contacts** (`PhoneBooks`), since the Hands-Free Profile carries a number, the only thing PipeWire 1.6 reads of who calls: read over Bluetooth (the Phone Book Access Profile, `obexd`) when the link of its
  calls opens, in one file of names, numbers and e-mail addresses, without pictures. They name the calls that come and those made on the phone. **The phone's owner decides, on the phone**: Android asks when it is paired, or in a notification the first time; an
  iPhone has the switch of its contacts beside this computer's name, which it shows to a computer added with Add iPhone…. An Android phone is asked once each time its link opens, an iPhone three times, 30 s apart; either once
  more when a number that nobody knows calls, so a permission given meanwhile names the call that rings. A phone that gives nobody counts as one that refuses. Settings › Connect says when they do not come, and where to allow them, whatever the
  reason: the phone does not tell it. A number is found by its last nine digits, then, from seven digits on, by the end that it shares with one person's number and with nobody else's. An iPhone's notification names the calls it receives without them.
  Kept in memory only, shared with its messages, dropped when the phone leaves or its calls are switched off.
- **What plays** pauses over MPRIS when one talks, wherever the sound is, and only what was paused by the call starts again, 0.7 s after the last one ends. The phone's own
  player, as the engine shows it, is left alone.
- **In the menu bar** (`docs/specs/menubar.md`): Decline and Answer in the capsule; in the popover Mute (this computer's microphone towards the call, never the microphone
  of other apps), Keypad (also the keyboard's digits, `*` and `#`) and Sound (the output list), only while the sound is here. `shell/overlay/ongoing/CallControls.qml`,
  `shell/services/Audio.qml` (`muteCall`). A microphone that was muted stays so until its call ends, also when Connect goes away in the middle of it and the sound goes on; the next
  call does not start muted. (A restart of the shell itself during a call forgets it: the microphone is then open, and shown so.)
- **A call from here** (CN-26, ADR-0111). `Calls::place` checks the number (`dialable`: 3 to 17 digits, "+" first, or two that begin with 1; no `*`, no `#`; "(0)" after a country's code is not dialled, and two
  numbers around a "/" are none), the phone (allowed here, its link open) and that no call goes on with any phone, lets the sound in and has the phone dial (PipeWire's `Dial`). The call then shows as those made on the phone do, with its name, and its sound is awaited as when one is answered here. Refused, not there within 12 s (`kPlacedMs`), or the phone gone before, it is said and the next sound
  is refused again; a phone that has not answered yet is not asked for another number, and the same number asked twice is one call. Somebody who calls before it leaves rings as usual, and their sound does not come unasked. `Calls::callees` finds people by the beginning of the words of their name, accents and capitals apart, or by three digits
  of a number. What it looks in is prepared at the first words and goes with the phone's contacts.
  *Search* (`shell/search/Callees.qml`, `Callees.js`): a group "Calls", after the Settings pages. The rows carry `ordered: false` unless the query begins with a verb ("call", "dial", "appeler", "appelle", "appelez", "téléphoner", "téléphone à"), so Return runs
  none; with one of these words the first is the best result, unless an app or a document begins with the whole query. A number that is asked for comes before the people whose number only holds its digits, and the row of
  somebody who is gone leaves its place to nobody: Return does nothing then. A number without such a word needs eight digits, and is no date. *Messages*: the Call button of the window's bar and of the File menu.
- **Known limit**: PipeWire (1.6.12) waits for the phone's answer to each of its commands. One that is lost leaves the call shown, and no other can be placed, until the link is closed and opened again (Settings › Bluetooth).
  Seen once, with the pretend phone of the test machine under heavy load.
- **Not drawn**: a list of contacts, a dial pad before a call, voicemail, conferences, the calls of another app (WhatsApp, Telegram) begun from here: the Hands-Free Profile has no word for them. While the session is locked a call shows as "In Progress", without a button (ADR-0052 D4).

### Between two Grassfield computers

**They know each other** by a word of ours in the engine's own list of what a device takes and sends, `grassfield.connect.1`: the engine reads it from the
description of a plugin without code, which it never loads (`EnabledByDefault: false`, and the policy writes it closed). A phone, or a computer with KDE Connect alone,
has none: neither row nor switch shows for it.

**They speak** by addresses: the engine's "share a link" carries `grassfield-connect:` and a small JSON document (`Peer.cpp`: 32 desktops, 200 items, 512 KiB). It is
no page of the web, so an engine writes no file for it and opens nothing, and the service alone reads it. No second port, no second pairing. `offer`, `got`, `fetch`, `ask`,
`session`, `no` (`closed`, `busy`, `gone`). An answer is waited for 6 s.

**Continue on “Studio”** (CN-14) stands in the Window menu, before the app's windows, when the app in front can say what it shows, one row a computer: Files (its folder), Preview (its document and page), and any app whose player
says an address over MPRIS. A browser's page goes by the way of CN-25 (below). The other computer shows "Continue “Report.pdf” from “Atelier”" with Open. Nothing
is copied before that click; the same document in the same place there (path from the home folder, size, time) opens without a copy. When it cannot be done, a notice says why.

**Resume Its Session…** (CN-15), in Connect's detail of Quick Settings: a panel with what is open there by desktop, a check box for each thing, all that opens ticked. A line under each says what becomes of
it: "Copied here, 2.4 MB", "This folder isn’t on this computer", "Not installed on this computer" (these two cannot be ticked); a page of the web says where it is ("example.org · Web Browser"), whatever its title. An app without a
document is told by its name alone, without its window's title. Up and Down move, Space ticks, Return opens, Esc closes. A window of an app that
has no name to give (no desktop entry could be found by it) is not told. Refused there, the panel says where to allow it. **That computer must be on and awake, with its session unlocked**: it is asked at that moment, and nothing of its session is kept anywhere else.

**Each thing goes to its desktop**: a named desktop to the one of that name here, or to a new one of that name; what is on a desktop without a name to the desktop shown, then to new ones. The window is looked for
by its app for 30 s; one that opens nothing new (a page in a browser that runs already) moves nothing, and a window that was there before, or came while a
document was still on its way, is not moved for it. A window's size and place, unsaved changes and what is inside an app other than ours do not come.

**What another computer may make this one do**: nothing without a click here. An app starts only if it is installed, by its id; a page opens with the browser chosen here; a document opens with
Preview when it was in Preview, else with the app chosen here for its type, never with one that the other computer names; one that may be a program is shown in Files. While
the session is locked nothing opens: it waits for the unlock.

`org.grassfield.Shown1` (session bus, `org.grassfield.Shown.p<pid>`, `/org/grassfield/Shown`): `Windows() → s`, a JSON list of `{title, url, page, key}`. Read-only, asked for and never watched, and there only while Connect runs. A window that
means nothing elsewhere (the Trash, a search, a server) says an empty address; a Glance is not a document that is open.

### A page, from the browser in front

`shell/services/ContinuePage.qml`, CN-25, ADR-0110. No browser says which page it shows, so it is asked as a person would ask it.

- **Where.** "Continue on “Pixel 9”" in the Window menu of a browser (an app whose desktop entry has the category `WebBrowser`), a row for each paired device in reach that may
  have files. Super+Ctrl+B sends the page to the device the last one went to in this session; before that, to the only device, or to the only phone. Otherwise, and when the last one is away, it says
  "Choose a device in the Window menu": a page never goes to another device than the one meant. A web app in a window of its own is no browser: it has no address to give.
- **How.** Once the window has the keyboard (2 s at most), the clipboard's helper is started for this reading (`grassfield-clipboard-helper --address`, docs/specs/clipboard.md "A page's address"). The window then gets Ctrl+L and Ctrl+Insert
  (copy, as Ctrl+C is; a terminal in a page, which keeps Ctrl+L, would stop what runs in it at Ctrl+C), sent to it alone and by the letters' places on the keyboard (`ResumeLogic.keysRequest`), then, once the address is read or refused, the keys that give the page its keyboard back, and its field too (`ResumeLogic.leaveAddress`): Ctrl+F6 for Chromium and the browsers made from it, Ctrl+F then Esc for Firefox and those made from it (a find bar left open closes), Esc for the others. Esc alone only closes the suggestions of the first two when they are open, and a second one would go to the page when they are not. The clipboard holds again what it held.
  A row of the menu waits for its menu to be gone. A browser hands each key to its page first, so a busy page leaves the address unselected when the copy is asked for, and nothing is copied: that key alone is sent again after 0.5, 1.3, 2.5 and 4.2 s while no copy comes
  and the window still has the keyboard (`ResumeLogic.COPY_AGAIN_MS`), and "No page address here" is said after 6 s. The other copies that a busy browser then makes are waited for, 0.8 s at most after each, before the clipboard is given back; after that, what is copied is the person's and stays.
- **Where it goes.** A phone, or a computer with KDE Connect alone: the engine's "share a link" (`Engine::sharePage`), which its default browser opens. Another Grassfield computer: the notice of CN-14, "Continue “A recipe” from “Atelier”" with Open.
- **What is said**, on the on-screen display with the phone's symbol: "Sent to “Pixel 9”" once the engine took it; "A private page stays here"; "No page address here" (a page of the browser itself, a file, a word typed in the address
  field, a page that keeps Ctrl+L for itself); "No web page in front" and "No device to continue on" for the key; "The page was not sent" when the window did not come back in time or something else was copied at that moment. When the engine refuses it, a notice names the device and why.
- **What is not known here**: whether the page opened. KDE Connect on Android opens it at once when it is in front, else its notification is to be tapped; on an iPhone it must be open.
- **Never**: a page nobody asked to send, a page of a private window marked as one (Chromium, Firefox and Sanaga mark its copies as a password, and they are not read; a browser that does not cannot be told apart, ADR-0110), an address in the journal, in a file or in a notice. Nothing goes while the session is locked.
- **From the phone**: Share › KDE Connect › this computer, in the phone's browser. The engine opens the page in the browser chosen here, while the session is unlocked and files are allowed.

### A phone's files

The engine mounts them with `sshfs` in the session's runtime folder, on the phone's own server and with a password it gives for this once. Files opens the place when the system's table of
mounts has it, not when the engine says that it began. The phone names its storages; a path outside of the mount is left out. They stay open while the
session is locked, as a USB stick does, and go with Eject, with the permission, when the phone leaves (within 15 s), and when the session ends.

A phone answers in one to ten seconds the first time. After that Files says what to do on it: "“Pixel” didn’t open its files. On it, open KDE Connect, choose this computer, and allow access to the files; then try again." Copies go over Wi-Fi: Files shows their
progress as for a server.

### Messages

`grassfield-connect` asks the phone for its conversations when Messages does, and keeps them in memory while the phone is there. A picture, a film or a sound that is opened is written in the session's
runtime folder, and any other file is refused. The engine writes the phone's contacts as vCards in the person's data folder (`~/.local/share/kpeoplevcard/kdeconnect-<device>/`): they are removed
as soon as the permission is off or the device is unpaired. A number to write to has 2 to 20 digits; what separates them is taken out, and anything else refuses it.

### An iPhone's messages

An iPhone gives them over classic Bluetooth, as to a car: the Message Access Profile for the messages, the Phone Book Access Profile for the names. `obexd` speaks both; `TextSession` is one iPhone while it is
connected, `TextProtocol` the bytes, `PhoneTexts` the conversations, the answers and the search. An SMS and an iMessage look the same there, and the iPhone chooses how an answer leaves.

- **The kind of device.** An iPhone offers its messages only to a computer whose Bluetooth class is hands-free equipment, and shows the switch for them after that. BlueZ gives that class no setting, and root alone may change
  it: hence `grassfield-connect-class`. It is set while Add iPhone… is open and while an iPhone's messages are allowed, again each time it is lost (a restart of BlueZ, Bluetooth off and on), and put back after. Three tries when it does not
  take; they are counted anew once it held for a minute, or after Bluetooth was off. An adapter that is off has no kind to read: it is left alone, never remembered as such, and keeps its place in the memory. **The person sees
  it**: another device lists this computer with a car's or a headset's symbol meanwhile. The pane says so.
- **Allowed twice**: here (`texts`), and on the iPhone: its Bluetooth settings, the "i" beside this computer, one switch for the messages and one for the contacts. They can take minutes to appear. An iPhone that was paired
  before this lot, or while this computer said "computer", may not show them: it forgets this computer and is added again. The iPhone does not say why it refuses: "refused" stands for all of it, and it is asked
  again after 5 s, then less and less often up to every 2 min, and at once when somebody looks.
- **Its folders**: the messages are in `telecom/msg`, which is opened first; inside, a folder is asked for by its name alone (`inbox`, `sent`, `outbox`).
- **Who it is.** Two addresses are one person when both have the form of a phone number and end by the same nine digits, or when they are the same text. A sender with letters, an e-mail address or a name such as "BANK24", is never compared by its digits.
- **What is read**: the last 500 messages received and as many sent, their first 255 characters, the rest once a conversation is opened. New ones as the iPhone tells them; every 15 s too while Messages is open, since it does
  not always. In memory only, dropped when the iPhone leaves.
- **One conversation a person.** The iPhone gives who wrote and nothing of a group: a group's message shows under its writer, and an answer to it goes **to that person alone**. In a notification the group's name is there, so there is no field.
- **An answer** is "Sent" when the iPhone says that it took it whole. "Your reply to … was not sent" when it refuses; "may not have been sent" when it does not say, and it is not sent again by itself. The messages answered are marked
  read on the iPhone; reading here alone marks nothing.
- **In the notification** (CN-22): a notification of the iPhone's messages without a group's name waits for its message, 1.5 s at most, then shows without a field; the field comes, without a sound, if the message is found
  within 8 s. The match is the words, the time (within 2 min) and the name, against the contact, its nickname or the number; one message answers for one notification.
- **WhatsApp and Messenger** (CN-23): the iPhone's notifications carry two buttons and no text. WhatsApp's page takes a number (`web.whatsapp.com/send?phone=`), so it opens on the right conversation if the contacts have that very
  name once, with one number that begins by its country; a group, two numbers or a local number open the page alone. In a window of its own where Omarchy has one for it, else in the browser. WhatsApp's own client asks to be linked to the
  phone once. Nothing is typed or read in these pages by Grassfield.

### One mouse and one keyboard

**From here** (`input`): the engine asks Hyprland's InputCapture portal for a barrier along the edge. When the pointer meets it, what the mouse and the keyboard do goes to the other
computer, and the pointer stands still here. It comes back by the edge at which it arrived there, or with Super+Shift+Esc, which Hyprland itself answers whatever became of the other computer.

**To here** (`control`): the engine asks the RemoteDesktop portal for a pointer and a keyboard. Hyprland offers none, so `grassfield-connect-input receive` answers that portal for the engine
alone, and makes a virtual pointer and virtual keyboards in the compositor. What was typed there is typed here whatever the two layouts are: a character is looked for in the layout of this computer, and goes
through a second keyboard made for it when it is not there. That keyboard holds 46 characters; when one more is needed it is made again with all that the text at hand wants. Shortcuts go by their keys.

**Three defects of KDE Connect 26.12.0** are worked around, each with something that does nothing once it is mended: the edge it never sends, for want of a type (`engine-types.so`); the pointer it gives back in a way
that the portal refuses (`grassfield-connect-input return` says it again as asked); a session of the portal that it asks for once and never again (ours stays open, and is closed by a gate).

**What it does not do**: a key held there does not repeat here and none stays pressed, so it is no way to play; the right and the middle button only click; the first movement is lost while
the session opens; the pointer that arrives is not stopped by a far edge; nothing is dragged from one screen to the other. A locked computer is not driven, so it is unlocked with its own keyboard.

## Fluidity

| What | Target | Where it stands |
|---|---|---|
| A copy reaches the other computer | 150 ms at most on a home network | 41 to 47 ms on the bench |
| A known device is back after wake or a network change | 5 s at most | the engine is asked at once; not measured with a device |
| Continue on: the offer shows on the other computer | 1 s at most | 75 ms on the bench, two engines on one machine |
| A small document opens there after the click | 1 s at most | 450 ms on the bench |
| An incoming call shows here | 1 s at most after the phone rings | not measured |
| The field of an iPhone's message | 1.5 s at most after its notification comes, or without it | on the bench; not measured with a phone |
| A phone's files open | 3 s at most on a home network | not measured |
| The pointer crosses to the other computer | 100 ms at most | not measured on Hyprland |
| At rest | no wake-up from Connect; P1 and P2 pass with it on | on the bench, the engine alone: see ADR-0103 |

A paired device that goes away stays in place, "Not Connected" with the time it was last seen: nothing jumps (P-7), also while the engine
restarts. After a wake or a network change (logind, NetworkManager), `grassfield-connect` asks the engine to look again; it does not poll.

What keeps the service itself going (stability audit 2026-12-30):
- An engine that lists a device it does not serve, or whose way to the pointer ended, is started again: at once the first three times, then
  after 5 s, twice as long each time, every 5 minutes at the slowest, and never for the last time (`Engine::restartDelayMs`; ST-B10: after three
  it was left as it was for the session). The count starts again after 30 minutes without such a start.
- A service whose thread stops going round is ended and started again by its unit (`WatchdogSec=60`, `Restart=on-failure`; ST-B03). It says
  "alive" from its event loop every 20 s (`apps/watchdog.h`), so 40 s without a turn end it; its longest known wait there is a blocking call
  to the bus daemon itself, 25 s at most.
- What the engine, BlueZ, `obexd`, oFono or the portal answers is read only when it has the type that is expected (`DBusCast.h`): QtDBus
  reads an answer as the type it is told without looking, and one of another type ended the service (ST-B02). Such an answer counts as
  an empty one. The pointer's return reads a `Released` or `Activated` signal only once its sender is the portal's owner (ST-B06).

## States, each in light, dark, French and at 1366 × 768

The guide adds: each of the three stores · waiting for a phone · a phone found, asking, just paired. C7 adds: an iPhone's messages asked, refused, read, away · a conversation that is not answered from here · a notification with a field, with a button to a page, an answer not sent, not confirmed. C6 adds: a phone's place closed, opening, open, with a card, not opened · Messages: Connect off, no phone, away, not given, not allowed, asked, no conversation chosen, a thread, a message on its way, not
confirmed, not sent, a new message · the edge of a device, shown while its switch is on. C5 adds: no phone added · this computer shows itself, no longer shows itself · a phone that is live, silent, away, switched off · no Bluetooth. C4 adds: Continue on with one computer, several, none; the panel that waits, not shared, no answer, nothing open, its list; an app or a folder that is not here. C3 adds: a phone whose calls cannot come, because it is away; a call whose sound stayed on the phone · a call that rings, that one makes on the phone, that goes on here or on the phone, that waits; the keypad; muted; no phone in Bluetooth, one, several. C1 draws: off · not installed · being set up · on, no device · nearby, not paired · asking · asked by a device · refused, no answer, gone · paired and
connected · paired, not connected · firewall closed · another firewall · KDE Connect removed · the service stopped. C2 adds: the clipboard question · Quick Settings with one device, several, none
connected, none paired (no tile) · a reply being written, sent, refused · a transfer in progress, stopped, failed. **Not drawn**: an old phone app the engine
refuses; it writes it to its journal and does not say so on the bus.

## Security (R12)

- What arrives (names, codes, file names) is another machine's text: validated and bounded in `grassfield-connect`, again in Settings
  (`connectbus.cpp`, `Connect.js`), shown as plain text, with no markup and no link. At most 32 devices that are not paired are listed.
- The list of the engine's plugins is pinned by a test: a new one is written closed, and the test fails until someone reviews it.
- The root helper takes `on` or `off` and nothing else, from an active local session; its package, ports and networks are constants.
- A sender's request to open its file is refused; a link it sends does open (`http` and `https` in the browser, `mailto` in the mail app; no other kind), by the engine, while files and links are allowed and the session is unlocked.
- A notice about a received file is shown only for a regular file that has just been written in the folder where the engine puts them (Downloads, or `incoming_path` of KDE Connect's own settings), read by its real path. A device that names a file of yours that changed there in the last minute has it
  announced as received from it: a wrong sender, nothing more (accepted).
- **Pair takes the place of Cancel** in the sheet when the other device accepts, at a moment that device chooses: for the time of a double click no click and no key answers.
- **A shell that is not there is a locked session**: no copy, no file and no link leaves or arrives, and nothing is told of what is open here, until the shell says "unlocked".
- **While a password is asked for** (polkit, the secrets, the screen that locks) no device moves the pointer or types here, and this mouse and keyboard stay here: the shell says it beside the lock.
- A device asked from here gets nothing before the person has said here that the two codes match: every plugin is written closed first, and "Don't Pair" unpairs it.
- What is open only at an unlocked session is written closed in the engine's files when the service stops, since KDE Connect can be started without it. Removing the package closes the firewall too (`pre_remove`).
- The socket is 0600 in a 0700 folder; each line is checked whole, and the 33rd bad one ends the connection. The transfer server answers the engine's bus
  name only.
- A path to send is absolute, exists, and is a file or a folder, not a socket or a device; packing runs `bsdtar` without a shell, on paths that cannot read as options, in the
  service's own unit (`MemoryMax=256M`).
- A caller's name and number are the phone's text: cut to 64 characters, shown as plain text, kept in memory for two minutes or the length of the call and never written, not even in the journal.
- For the review: a call can be answered, and its microphone opened, by a click only: no line from a device, and nothing on a bus of ours, does it. Any program of the
  session can do the same through PipeWire's own service, with or without Connect.
- For the review (C4): what a computer may learn is behind `session`, off at pairing: titles of windows, names of desktops and documents, addresses of pages that play, paths from the home folder, never
  absolute ones. Only a document it was told of can be fetched, for 12 hours, and not once the switch is off; a document offered by Continue on can be fetched under `files`.
- For the review (C4): any program of the session can ask `org.grassfield.Shown1` what Files and Preview show, while Connect runs. It could already read their windows' titles, and the files.
- **A phone's notifications never cross the system bus**, which every account of the computer can read: BlueZ gives them by a private channel (`AcquireNotify`), and its
  usual subscription, whose values are signals, is never used. A bench listens to the whole bus and finds no text.
- What the phone sends is bounded (8 KiB for an answer) and read field by field; the parser is run on 3,000 damaged answers under ASan. Texts are shown as plain text, never written to disk by the service.
- For the review (C5): while an added phone is away, this computer can be recognised over Bluetooth by the service it looks for, without its name; its address is the adapter's
  own unless BlueZ is set to change it (`Privacy` in `/etc/bluetooth/main.conf`). Switching the phone off ends it.
- For the review (C5): any program of the session can speak with BlueZ, and read the same notifications, with or without Connect, once the phone is paired.
- For the review (C6): **a device that may control this computer can do what the person at the keyboard can.** The switch is off at pairing, one a device, closed by the lock, and says so; the program that moves the pointer runs only while a
  device has it, and answers the engine's process only (its bus name's owner, asked at each call). Any other application that asks for the RemoteDesktop portal is refused, as before.
  This bounds sandboxed applications and other uses of the portal, not a program of the person's own session: one could call the backend directly in the engine's name while the switch is on, but Hyprland already lets it
  create the same virtual pointer and keyboard without asking.
- For the review (C6): with `input` on, what is typed after the pointer crossed goes to the other computer, encrypted, never at the lock screen. The bus monitor that brings the pointer back hears one method of one interface.
- For the review (C6): **sshfs trusts the phone it reaches**: the engine gives no key of the phone's server, so who answers at the paired phone's address is not proved (the password it gave, for one use, is). Our `sshfs`
  checks the user, the port and the folder that the phone names, and lets it run nothing and act as nobody else (`noexec`, `nosuid`, `nodev`). To be settled upstream.
- For the review (C6): the phone's contacts are on this computer's disk while `messages` is on, in the engine's own format, readable by the account's programs. No message is.
- For the review (C6): any program of the session can ask `org.grassfield.Connect1` for the messages of an allowed phone, or send one, as it can already speak with the engine. The app has no privilege of its own.
- For the review (C7): **`grassfield-connect-class` is a root program** that anybody at this computer can start without a password (`org.grassfield.connect.hands-free`, `.computer`; never from afar). It takes one of two words, reads and
  writes the class of each adapter through the kernel's management socket, and remembers the old one in `/run/grassfield-connect-class` (0600, never through a link). It has no other effect; `bluetoothd` already lets the same person rename, show and
  switch off the adapter. Its reading of the kernel's answers is tested on cut and foreign packets.
- For the review (C7): **the words of an iPhone's messages cross the session bus**, in the signals of `obexd`: any program of the session can read them there, as it could ask `obexd` itself. They never cross the system bus. An iPhone allowed for messages
  is open to every program of the session while it is connected; the switch here stops `obexd` and with it that way in.
- For the review (C7): what an iPhone sends is bounded (1,000 messages, 256 KiB for one, 32 MiB for its contacts, 1 MiB for each), read as text, and shown as plain text. Two kinds of files exist for a moment in `$XDG_RUNTIME_DIR/grassfield/iphone` (0700): one that goes out, one that comes in; each is removed once
  used, and all of them when the service starts and stops. A number to write to is digits, or an address; a name of a company is refused. The journal has no name, number or word.
- For the review: **contacts for the calls** come from a paired phone whose calls are allowed here and whose owner allowed them there. Read as those of an iPhone's messages (32 MiB, 5,000 people, 10 numbers each), through a file in
  `$XDG_RUNTIME_DIR/grassfield/contacts` (0700) that goes once it is read, when the reading is given up, and when `obexd` or this service ends; they do not cross the bus, and no log has a name or a number. Any program of the session could ask `obexd` for them by itself, with or without Connect.
- For the review (C7): while Add iPhone… is open this computer can be found and answers a pairing, as with Settings › Bluetooth; the shell's pairing sheet still asks (`shell/security/` and the prompter are unchanged).
- For the review (C7): WhatsApp's and Messenger's addresses are constants; the only thing added is up to 20 digits of a contact's number, which WhatsApp's page then learns, on a click.
- For the review: **the firewall's rules** are the ones of `grassfield-connect-helper`, for private networks only. A rule that the person already has for the same thing is left as it is, with their comment: ufw would put ours in its place, and `off`
  would then take it out. When ufw refuses one of them, those that this run added are taken out again. `off` removes the rules that carry our comment and no other.
- For the review: `off` without a password; the engine runs without systemd hardening, since a browser it starts would inherit it.

## Tests

- `tests/unit/connect/tst_connect.cpp`: the policy, the engine's files, the devices, the pairing, the notifications, over a fake engine on a private bus; the socket, the clipboard's rule, a phone's notifications and the answer, the transfers, the sending.
- `tests/shell/connect_link.sh`: the shell's real services and Quick Settings over a pretend service and a pretend clipboard helper;
  `tests/shell/clipboard_helper.sh` (section 11): the announce mode; `tests/shell/notif_reply`, `tests/unit/tst_connect.qml`, `tst_notifhistory.qml`.
- `tests/unit/files/tst_connectdevices.cpp`, `tests/unit/tst_filesshare.qml`, `tst_filesbrowser.qml`: Files.
- `tests/unit/tst_connectapp.qml`: the three QR codes read back to their addresses, the card that draws them, the pictures; `tst_connectpage.qml`: the guide's steps, stores and phones; `tst_sheetbuttons.qml`: the keyboard in a sheet.
- `tests/integration/connect_carry.sh`: the real engine and a pretend phone; the clipboard, the answer, files sent, Stop, the lock.
- `tests/integration/connect_calls.sh`: the installed PipeWire and WirePlumber, and a pretend phone that speaks the Hands-Free Profile
  (`tests/fixtures/fake-bluez-phone.py`): ringing, answering, the keypad, a second call, hanging up, declining, answering on the phone, the switch, and the link: asked for by the service, refused, lost, back. No radio, so no sound.
- `tests/unit/connect/tst_calllink.cpp`: the link of the calls, on a private bus with a pretend `bluetoothd`, iPhone and PipeWire: when it is asked for and when it is not, the notification that becomes the call, Answer before the link is there, the
  sound that does not come, the music.
- `tests/unit/connect/tst_alerts.cpp`: the bytes, then a pretend BlueZ and phone on a private bus: adding, silence, buttons, leaving and coming back, a mute phone, forty at once.
- `tests/unit/connect/tst_iphone.cpp`: the bytes of a message, a letter and a contact; a pretend `obexd` and iPhone: refused then allowed, new messages, the whole text, answers, the search behind a field, groups, WhatsApp's address, the units
  and the class, what stays on the disk; the packets of `grassfield-connect-class`.
- `tests/integration/connect_alerts.sh`: the real service, with a pretend BlueZ, `obexd` and phone (`tests/fixtures/fake-bluez-alerts.py`), a listener on the system bus and a restart; messages read and answered in their notification.
- `tests/shell/menubar_call.sh`: the real menu bar and popover with a call, over the service's own lines; `tests/unit/tst_ongoing.qml`.
- `tests/integration/connect_session.sh`: the real engine and a pretend Grassfield computer: the plugin that is listed and never loaded, Continue on both ways, a click, the switch, resuming.
- `tests/shell/connect_resume.sh`: the shell's real SessionResume and panel: what is told, the list and its keys, what opens, on which desktop, the lock; `tests/unit/tst_resume.qml`, `tst_appmenumodel.qml`.
- `tests/unit/connect/tst_shared.cpp`: the layouts and what is typed, the portal and who may ask, the input's socket, the pointer that is brought back.
- `tests/integration/connect_phone.sh`: the real engine and a pretend phone with messages, contacts and files; the mount's command, the permission that closes, what is left on the disk.
- `tests/integration/connect_input.sh`: the real engine, a compositor without a screen and a pretend capture portal: a phone that moves the pointer and types, in two layouts; the pointer that leaves and comes back; the lock.
- `tests/unit/messages/`, `tests/unit/tst_messages.qml`: the app.
- `tests/integration/connect_engine.sh`: the real engine and a pretend phone, on a private bus and network, a file and a page of the web that it sends, the lock, a pairing from either side; SKIPs without KDE Connect.
- `tests/shell/connect_set.sh`: the command and the helper with stand-ins; `tests/integration/connect_helper.sh` (bare command): the real ufw, polkit,
  pkexec and pacman in a throwaway container.
- `tests/shell/connect_class.sh`: `grassfield-connect-class` against a pretend kernel: every adapter, one that is off, what it remembers and puts back, one that refuses, a damaged memory, a link in its place.
- `tests/unit/settings/tst_connectbus.cpp`, `tests/unit/tst_connectpage.qml`, `tests/visual/connect-pane.sh` (nested captures): the pane.
- Development runs never touch the owner's devices: with `GRASSFIELD_DEV=1` the service refuses the default session bus (ADR-0019).
- **By the owner, before it ships**: an Android phone through Omarchy's firewall, a second Grassfield computer, sleep and wake, a change of Wi-Fi; an answer to
  WhatsApp, Messenger and an SMS; the clipboard both ways; the field's keyboard focus on Hyprland; **a call on an Android phone and on an iPhone**, answered here and on the
  phone, with its sound, its echo, Mute, a headset, a second call, and music playing; **an iPhone added with Add iPhone…**: the computer in its Bluetooth list, the choice
  that shares its notifications, their buttons, leaving the room and coming back, and the same with the phone's calls on; **the messages of that iPhone**: its two switches and how long they take, the car's symbol on other devices, an SMS and an iMessage read
  and answered, in the notification and in Messages, a group, one from an e-mail address, and that the computer says what it was again after; WhatsApp's button; **the files, the messages and the trackpad of an Android phone**;
  **the pointer between two Grassfield computers** on Hyprland itself, with two screens, two layouts, the key that brings it back, and one of them asleep.
