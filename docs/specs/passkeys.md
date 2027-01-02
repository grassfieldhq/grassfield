# Passkeys (`apps/passkeys`)

Cahier des charges § 6.21 (R-6.21.1 to R-6.21.10), ADR-0117 (the decision and the threat model). **SECURITY REVIEW (R12).** A person makes and uses passkeys in Chromium, Firefox and what derives from them, without an extension.
Grassfield keeps them in the Vault.

## The parts

| Part | What it is | What it can do |
|---|---|---|
| `grassfield-passkeys-broker.socket` | a socket of systemd's, on every machine | nothing: it waits |
| `grassfield-passkeys-broker@.service` (`apps/passkeys/broker`) | a system service, one for a connection | make one FIDO device through `/dev/uhid`, and pass its reports |
| `grassfield-passkeys.service` (`grassfield-passkeys --daemon`) | a user unit, off at first | the security key: CTAP 2, the Vault, the questions |
| `/usr/lib/grassfield/grassfield-passkeys-window` | the alert, one process for one question | show and answer: no key, no bus |
| `org.grassfield.passkeys.use` | a polkit action | the proof that the person is there |

A request goes: browser → `/dev/hidrawN` → kernel → broker → `grassfield-passkeys` → the window → polkit's sheet (in the shell's security process) → the Vault → and back.

## Rules

### On and off
- PK1. **Off at first.** Off: no process, no device, no client of the broker, no `uhid` module loaded for it. `tests/ci/passkeys_off.py` holds it.
- PK2. On, the user unit starts with the Grassfield session and only there (`ConditionEnvironment=GRASSFIELD_SESSION=1`). It wakes for a request and for a change of the session on
  the screen; while it has no device, it also tries again, after 2 s at first and every five minutes at most.
- PK3. A development process never reaches the system's broker, the person's buses or systemd (ADR-0019): `--daemon` needs `GRASSFIELD_PASSKEYS_BROKER`, `GRASSFIELD_PASSKEYS_WINDOW` and private test buses (`GF_TEST_BUS=1`,
  `GF_TEST_BUS_DIR`); `--on` and `--off` need `GRASSFIELD_PASSKEYS_SYSTEMCTL`.

### The broker
- PK4. One device for one connection, for the person whose session is on `seat0`. Never root. Each person has one connection at a time and takes nobody else's: 16 in all, and the brokers of whoever is not on the screen end at once.
- PK5. The device never changes: 34 bytes of descriptor (usage page 0xF1D0, one input and one output report of 64 bytes, no number), "Grassfield Passkeys", bus virtual, vendor and product 0.
- PK6. From the client, a packet of 64 bytes is a report, and any other size ends the link. To the client, a packet of 64 bytes is a report, and one byte is a notice: 1 the device is there, 2 a program has opened it, 3 nobody has it open
  any more (`apps/passkeys/src/wire.h`). A packet that carries a file descriptor is refused to whoever sends it (`EPERM`; Linux 6.16 and later), from the first one on.
- PK7. A request to get or set a report is answered "no" by the broker itself.
- PK8. The device goes when the client goes, and when another session comes to the screen. The service then waits for logind to say that its session is back.
  An upgrade of the package stops the broker that runs: the service comes back to the new one after 2 s, and a request on the screen ends without an answer.

### The security key
- PK9. CTAPHID: `INIT`, `PING`, `CBOR`, `CANCEL`, `KEEPALIVE`; 64 channels, messages of 4096 bytes at most, half a second between the packets of one. No U2F (`MSG`), no `WINK`.
- PK10. `getInfo`: `FIDO_2_0`; AAGUID `5fd49ce5-7179-4655-b655-069a52b43cf2`; `rk`, `up`, `uv`; 4096 bytes. Nothing about a code (`clientPin`) or a token: no browser shows a window for a code.
- PK11. Every passkey is ES256, resident, and says: present, verified, may be backed up, is backed up. The counter is 0. The attestation is `none`. The identifier is 32 random bytes.
- PK12. A site's domain is lower-case ASCII, 253 characters, as the browsers write it. Another one is refused.
- PK13. A request is answered so:

| What comes | What the person sees | What the browser gets |
|---|---|---|
| A creation | the window, then the proof | the passkey |
| A creation, and the account has a passkey here | "Replace", then the proof | the new one; the older one goes |
| A creation, and the site says it knows one that is here | "You already have a passkey", with the account of the one that is here, OK | `CREDENTIAL_EXCLUDED`, only after OK |
| A sign-in | the window, with the choice of an account when there are several, then the proof | the signature |
| A sign-in for which nothing is here | nothing | keepalives, until it gives up: it can offer another way meanwhile |
| "Is this one here?" (`up` false) | nothing | yes, without a signature or a flag of the person; or `NO_CREDENTIALS`, always in a locked session |
| "Which key?", when a browser finds several | "Use a passkey of this computer?" | the browser goes on with this one |
| A sign-in for which something is here, and the Vault stays closed | the Vault's own prompt | keepalives, until it gives up: the same as when nothing is here |
| No, a window closed, no proof, a locked session, a creation whose Vault stays closed | | `OPERATION_DENIED` |
| The same request again within two minutes of a no | nothing | `USER_ACTION_TIMEOUT`, at once |
| Another request during one | nothing | busy |
| Nobody answers for five minutes | the window goes | `USER_ACTION_TIMEOUT` |
| The browser gives up | the window and the sheet go | `KEEPALIVE_CANCEL` |

### The consent and the proof
- PK14. The window is the permission alert (`docs/specs/system-dialogs.md`, section 2): its delay before an answer counts, no default button, Esc and the window closed say no. It follows the settings as every window does (`AppearanceSettings`: appearance, accent, Increase Contrast, Reduce Motion, Text Size; VQ-049). It names the site alone on its line, whole, in ASCII, and the account. The menu bar names Passwords, the app that lists the passkeys, while it is there; the Dock and its recent apps leave it out (`docs/specs/dock.md`, 3b).
- PK15. Then polkit, each time: the person's password or fingerprint, in the sheet of the session. A system that lets the action through without asking is refused, and the journal says so.
- PK16. The session must be the active one and unlocked (`Active` and `LockedHint` of logind): before anything is looked for, again before each question (PK17), and again after the proof. What cannot be read counts as locked.
  Locked, every request gets the same answer whether something is here for the site or not: `OPERATION_DENIED` when it comes; when it was locked while a question waited, keepalives until the browser
  gives up, as when nothing is here.
- PK17. After three questions within ten minutes that did not end in a yes, the next one waits 10 s, then 20, 40, 80 and 120. A yes, or ten minutes, clears it. A question is a window or the Vault's
  prompt; refused, closed or given up by the browser, it counts, once for each request and when that request ends.
- PK18. Text of a site is shown as plain text, on one line, 64 characters, without control, invisible or direction characters; the letters and signs that are drawn as nothing (the fillers of
  Hangul, the empty Braille pattern) count as spaces (`shown.cpp`).

### The Vault
- PK19. One item for each passkey: schema `org.grassfield.Passkey`; attributes `rpId`, `credential`, `user` (base64url); label "site (account)". The secret is one line: the private key (PKCS#8, base64url), a
  point, then in base64url the JSON with the site, the identifiers, the names, the person's own name for it and the date. No other sign is in it: a Vault without a password (Omarchy's own) is a text
  file, which gnome-keyring refuses whole at the next login when a secret has a line break, and where it reads "\" as an escape. A secret that does not read so is no passkey.
  The form before 1.0.0-rc22, two lines, is read still, and written again in the form of now. In a Vault without a password it leaves a file that does not open: at its start the service puts these
  passkeys on one line in the files of `~/.local/share/keyrings` that are text, and changes nothing else there. The Vault then opens once gnome-keyring has started again: after a restart of the computer, for it can outlive a sign-out (systemd keeps the user's services for ten seconds, or longer).
- PK20. A sign-in, or a creation whose passkey is here, may ask to unlock the Vault: in its turn (PK17), in an open session (PK16), and never while another call to the Vault may still have its prompt
  on the screen, even one of a request that is over. A list never asks. A call to the Vault is never cancelled: the answer that comes too late is dropped, and a passkey that was saved too late is
  removed. When the Secret Service goes, its prompt goes too, and the next request may ask again.
- PK21. Private keys are in memory for one signature, in buffers that are wiped, the ones they pass through too; the process has no core file and no other program of the person can read its memory (`PR_SET_DUMPABLE`). None is ever printed, logged or
  shown. This holds for `--rename` too, which writes the whole secret again with the key in it; the service alone is kept out of the swap (`MemorySwapMax=0`), as a command of a terminal has no such limit.
- PK22. The answer to a probe given up, or of a channel that began again, goes nowhere: a channel never gets the answer of an earlier request. "Nothing here" is remembered for 64 channels, as many as there are.

## The commands

For the Passwords app, whose Passkeys part has the switch, the list and Remove… (`docs/specs/passwords.md`, "Passkeys"), and for a terminal. Each prints one line of JSON and never a key. `state` is always there, and the exit code goes with it: `done` 0, `failed` 1, `usage` 2, `refused` 3 (a development session, root), `not-found` 4, `locked` 5.

| Command | Answer |
|---|---|
| `grassfield-passkeys --status` | `{"state":"done","on":true,"running":true,"device":true}` |
| `grassfield-passkeys --on`, `--off` | the same, once systemd has done it; `failed` with the same three when what is there is not what was asked |
| `grassfield-passkeys --list` | `{"state":"done","passkeys":[{"id":"…","site":"example.org","account":"ewa@example.org (Ewa)","name":"","created":1767090000}]}` |
| `grassfield-passkeys --forget ID` | `{"state":"done"}` |
| `grassfield-passkeys --rename ID`, the name on standard input | `{"state":"done"}` |

- `on`: the person turned it on. `running`: the service runs. `device`: the browsers see it; false for a moment at the start, and while another session is on the screen. `on` without `running` is a failure to show.
- `--on` enables the unit, then starts it; `--off` disables it, then stops it. Each step waits 30 s at most, and the answer is what systemd shows afterwards, not what the steps said: on a slow computer the first one can outlast its wait and be done all the
  same. Count two minutes at most before giving up on the command. `failed` without `on`, `running` and `device`: systemd did not answer, and nobody knows; `--status` later tells.
- `--list` has the newest first. `account` is ready to show: the person's own name for it, else what the site calls it, else empty ("An account without a name"). `name` is the person's own, or empty. `created` is in seconds since 1970.
  With `locked`, the Vault is closed: `passkeys` holds what could be read, often nothing, and nothing asked to open it. Offer a button that unlocks the Vault.
- `--rename` with an empty name gives back the site's. It may ask to unlock the Vault. Names are cut at 64 characters. The name is never an argument: arguments are seen by every program.
- `--forget` removes the key for good. Ask first, and say that the site keeps its half: the person must have another way in, or remove the passkey on the site too.
- `--on` and `--off` ask nothing: they change this account only.

What a switch must say: the passkeys stay on this computer, in the Vault; to keep another way to sign in to each site; that a browser that is open sees the change at its next request.

## Known limits
- The threat model, with what is not protected, is in ADR-0117.
- Sanaga: later (its engine has no WebAuthn for an application). `ssh` and `pam_u2f` do not see this key: they look on USB only.
- A second person at once (two seats) has no passkeys: the broker knows `seat0`.
- ES256 only. A site that takes nothing else than another algorithm (none known) cannot make a passkey here.
- No extension of CTAP 2 (`hmac-secret`, `credProtect`, `largeBlob`): what a site asks through them is left aside.
- **Not verified**: the real chain, `docs/testing/passkeys.md`.

## Tests
- `tests/unit/passkeys` (gtest, also with ASan and UBSan): CBOR (hostile input, canonical form), CTAPHID (fragments, busy, cancel, wrong channel, time), the rules of the security key with a pretend Vault, window and proof (each way to
  say no; several accounts; the lists of a site; the signatures, checked against the public key; 60,000 broken requests), the broker over a pretend `/dev/uhid` (only FIDO reports pass).
- `tests/integration/passkeys.sh`: python-fido2 speaks to the real program, makes passkeys and checks them as a site does; a pretend Secret Service, polkit and logind; the real
  gnome-keyring, where it is installed; the commands. Skipped where python-fido2 is not installed.
- `tests/unit/tst_passkeyalert.qml` (the window), `tests/ci/passkeys_off.py` (off costs nothing; the broker's limits).
- By hand, on a machine: `docs/testing/passkeys.md`.
