# Connect spec · platform-engineer, shell-engineer, apps-engineer · ADR-0093

**Nothing here is built.** ADR-0093 is proposed; this file is the contract its lots (C1 to C6) build, and each lot updates it.

Naming: the feature is **Connect** (fr « Connect »), "Grassfield Connect" where the name stands alone. Internal: `bridges/connect/`,
`grassfield-connect`, `org.grassfield.Connect1`. A visible string names no engine and no protocol; one exception, the name of the app to
install on a phone (KDE Connect), as LocalSend has. The words of other systems stay out (`tests/ci/ui_names.py`).

## Behaviour

| # | Requirement | Lot |
|---|---|---|
| CN-1 | **Off by default.** Off: no process, no socket, no open port. Settings › Connect says in three lines what it does, then "Turn On Connect" | C1 |
| CN-2 | Turning it on installs what is missing and opens the firewall to private networks, with one administrator password for both; each step that fails says so and can be tried again. Turning it off closes the firewall and stops the service; the paired devices are kept | C1 |
| CN-3 | **Devices nearby** appear by themselves, with their name and the symbol of their kind (phone, tablet, laptop, desktop). None found: what to check, in order (the app on the phone, the same Wi-Fi, the firewall), and "Connect by Address…" for a private network such as a VPN | C1 |
| CN-4 | **Pairing**, asked from either side: a sheet with the device's name and the same 8-character code as on the other screen; Pair or Don't Pair, no default on an incoming request; it closes after 30 s. The policy of ADR-0093 D3 is written before the answer is sent. Never while the session is locked | C1 |
| CN-5 | **A device's page**: battery, the connection (Wi-Fi, Bluetooth), Ring, the permissions of D3, what this device can't do (D7), Unpair… (asked first) | C1 |
| CN-6 | Received files go to Downloads, never over an existing file; a notification offers Open and Show in Folder | C1 |
| CN-7 | **Clipboard**: a copy that passes ADR-0034's filters reaches the other devices, and theirs reaches this one. Never a secret, a protected app's copy, or anything while locked. Off for a device: neither way | C2 |
| CN-8 | **Quick Settings**: a Connect tile once a device is paired (its name and battery, or "2 devices"); its detail lists them with Ring, Send Clipboard and Send Files… | C2 |
| CN-9 | **Files**: Share › the paired devices that are reachable, then LocalSend; dropping items on a device in the Connect detail sends them. A folder is sent as an archive | C2 |
| CN-10 | A transfer either way is an In Progress activity (ADR-0052) with its size, its device and Stop | C2 |
| CN-11 | **A phone's notification** shows under its own app's name, with "on <device>"; it can be answered in place when the app allows it. Dismissed here, dismissed there. Calm applies. Never sent back to where it came from | C2 |
| CN-12 | **Calls**: an incoming call brings the In Progress capsule forward (Q-51) with the caller's name or number, Answer and Decline; during it, Hang Up, Mute, Keypad and the output. Calm lets it through when the person said so. Media pauses and resumes | C3 |
| CN-13 | The sound of a call goes to the computer only when it is answered here; the phone can take it back at any time | C3 |
| CN-14 | **Continue on <computer>** in the Window menu of an app that can say what it shows; the other computer offers it, and opens it on a click only | C4 |
| CN-15 | **Resume the Session of <computer>**: named desktops, their apps and documents, as a list with check boxes; what can't be opened here is said | C4 |
| CN-16 | An iPhone's notifications, without an app; its two actions as buttons under the phone's own words | C5 |

## Fluidity

| What | Target | Where it stands |
|---|---|---|
| A copy reaches the other computer | 150 ms at most on a home network | 41 to 47 ms on the bench |
| A known device is back after wake or a network change | 5 s at most | not measured |
| An incoming call shows here | 1 s at most after the phone rings | not measured |
| At rest | no wake-up from Connect; P1 and P2 pass with it on | on the bench, the engine alone: see ADR-0093 |

A device that goes away leaves its controls in place, disabled, with "Not reachable" and the time it was last seen: nothing jumps
(P-7). After a wake or a network change, `grassfield-connect` asks the engine to look again; it does not poll.

## States to draw, each in light, dark, French and at 1366 × 768

Off · installing · no device · found, not paired · asking · asked by a device · paired and reachable · paired, not reachable · firewall
closed · engine missing or stopped · an old phone app the engine refuses.

## Security (R12)

- What arrives (names, notifications, caller, file names) is another machine's text: validated and bounded in `grassfield-connect`,
  again in the shell, shown as plain text, with no markup and no link.
- The list of the engine's capabilities is pinned by a test: a new one stays closed until someone reviews it.
- The firewall helper takes `on` or `off` and nothing else.
- To settle with the review: a paired device may ask the engine to open the file it sends (ADR-0093, Evidence).

## Tests to write with each lot

- `tests/unit/connect/`: the policy, the merge of devices, the validation of every line, both ways.
- `tests/integration/connect_engine.sh`: the real engine on a private bus and network, with a pretend phone (from `spikes/connect/`):
  the policy holds from the first packet; a password never leaves; an unknown capability is closed.
- Development runs never touch the owner's devices: with `GRASSFIELD_DEV=1` the service refuses the default session bus (ADR-0019).
- With real devices, by the owner: an Android phone, an iPhone, a second Grassfield computer; Wi-Fi, Bluetooth, the firewall on.
