# ADR-0077: Settings › Users through AccountsService

Status: Accepted as built (shipped in 1.0.0-rc15; 2026-12-26, by the lead's delegation, to be confirmed by the owner). Before: Proposed · Date: 2026-12-13 · Decider: owner (decision Q-59 of 2026-12-13: « un panneau Utilisateurs complet via
AccountsService »), design by the integrator · Related: cahier des charges § 13 (Q-59, and Q-31: the account picker of the login
screen), ADR-0045 (Fingerprint & Key: a system D-Bus service plus polkit, the model followed here), ADR-0030 (the system
services of Settings ask polkit themselves), ADR-0019 (dev sessions change nothing), ADR-0071 (the login screen), R12 (security
review), `docs/specs/settings.md` (Users), `docs/design-system.md` sections 12.9, 12.10 and 12.16 · Number: 0077 (the next free
number after ADR-0076)

**Security-sensitive (R12).** This ADR adds a way to create, remove and change accounts, passwords and the administrator right.
It needs the dedicated security review before it ships.

**Amended 2026-12-13 (owner decisions on the three points this ADR left open):** one's own password goes through PAM like
passwd(1), with the current password and no administrator, and the Vault follows it (section 1b); one's own full name and
picture need no password, as AccountsService ships it (section 2); the lock screen shows the AccountsService picture first, then
`~/.face` (section 6).

## Context

Until rc14 the settings spec kept « Users & Groups (no account editing in 1.0) » out of scope, and the account's own password
was « not a Settings action ». On 2026-12-13 the owner decided otherwise (Q-59): a full Users pane in Settings that shows the
accounts of the computer and can add one (standard or administrator), remove one (keeping or erasing its home folder), change
an account's full name, picture and password, and grant or remove the administrator right. Every change asks for the
administrator's password through polkit.

What the machine offers, verified on the owner's Omarchy 4.6.0 (read-only):

- **AccountsService** is in Arch's `extra` repository at 26.27.3-1 (the sync database's `desc`, and the package itself fetched
  from the Omarchy mirror into a scratch folder, its SHA-256 equal to the database's, read, never installed). It is **not
  installed** on Omarchy 4.6.0 (`/var/lib/pacman/local` has no `accountsservice`). Its D-Bus interfaces
  (`/usr/share/dbus-1/interfaces/org.freedesktop.Accounts*.xml` in the package) and its polkit policy
  (`/usr/share/polkit-1/actions/org.freedesktop.accounts.policy`) are the ones quoted below. It is D-Bus activated
  (`org.freedesktop.Accounts.service`, `SystemdService=accounts-daemon.service`), so nothing has to be enabled.
- **The administrator right is membership of `wheel`.** AccountsService 26.27.3 is built with `wheel` as its administrator
  group (its daemon's own message "failed to set account type: wheel group not found"); polkit's admin identity on Arch is
  `unix-group:wheel` (`/usr/share/polkit-1/rules.d/50-default.rules`); the owner's administrator account is in `wheel`
  (`getent group wheel`). Omarchy manages `/etc/sudoers.d` (its migrations) but that folder is 0750: the sudoers line that
  gives `wheel` sudo was **not read** (not verified).
- `/etc/login.defs`: `UID_MIN 1000`, `UID_MAX 60000`, `ENCRYPT_METHOD YESCRYPT`, `USERGROUPS_ENAB yes`.
- libpwquality 1.4.5 is installed on the owner's machine (pulled in by systemd and gnome-disk-utility), with its headers; libxcrypt
  4.5.2 is in `core`.
- The lock screen reads the account's picture from `~/.face`, then `/var/lib/AccountsService/icons/<login>`
  (`shell/security/LockMachine.js` `accountsIconPath`, `avatarSource`), through a copy the shell makes; the login screen shows
  the initials only (`packaging/greetd/greeter` lists the accounts with `getent passwd`; it reads no picture). Neither talks
  to AccountsService.

## Decision

### 1. AccountsService over D-Bus, no Grassfield root helper

Settings talks to `org.freedesktop.Accounts` on the system bus, from the Backend's D-Bus worker as for every other system service
(`apps/settings/src/accounts.h`, `accounts.cpp`; `systembus.h` routes the `account.*` actions there). AccountsService runs as
root, checks polkit itself for each call (it asks the session's polkit agent: the Grassfield authorization sheet), and runs
`useradd`, `userdel` and `usermod` for us.

Why not a Grassfield root helper (a `pkexec` program as for updates, ADR-0033): such a helper would be new root code of ours
that parses requests, validates user names, runs the shadow tools and handles home folders: the largest R12 surface we could
add. AccountsService is the maintained, packaged service every desktop uses for exactly this; its root side and its polkit
policy are upstream's and Arch's. Grassfield ships no polkit rule, no root program and no file under `/etc` or `/var/lib` for
this pane. The cost is one dependency (section 6).

The calls, with what each needs (AccountsService 26.27.3's own documentation in its interface files):

| Pane action | Calls | polkit action |
|---|---|---|
| The list | `Accounts.ListCachedUsers`, each account's `Properties.GetAll`; logind's `Manager.ListUsers` (who is logged in) | none (reads) |
| Add Account… | `FindUserByName` (refuse a known name), `CreateUser(name, fullName, 0 \| 1)`, then `User.SetPassword(hash, "")` on the new account | `user-administration` (auth_admin_keep: one dialog for both) |
| Remove Account… | `DeleteUser(uid, removeFiles)` | `user-administration` |
| Administrator | `User.SetAccountType(1 \| 0)` (adds to or removes from `wheel`) | `user-administration` |
| Full name | `User.SetRealName(name)` | `change-own-user-data` (own account), else `user-administration` |
| Picture | `User.SetIconFile(path of a private copy)` | `change-own-user-data` (own), else `user-administration` |
| Password of another account | `User.SetPassword(hash, "")` | `user-administration` |
| One's own password | none: passwd(1) through PAM (section 1b) | none: the current password |

`SetPassword` takes the password **hashed**: Settings hashes it with `crypt(3)` from libxcrypt, yescrypt (`$y$`, as
`login.defs` says), a new salt each time, and sends only the hash; the typed password never goes on the bus, is never logged and
is dropped from the sheet's fields as soon as the request is built (as Disk Encryption's sheet does, ADR-0045 OC-8).

### 1b. One's own password: passwd(1) through PAM, then the Vault

Owner decision of 2026-12-13: the account in use changes its own password with its current password and no administrator, as
passwd(1) does, and the Vault (gnome-keyring's login keyring) follows the new password. AccountsService cannot do this
(`SetPassword` takes a hash and `change-own-password` is auth_admin), so Settings drives the system's own reviewed path:

- **passwd(1) on a pseudo-terminal** (`apps/settings/src/ownpassword.h`). `/usr/bin/passwd` (shadow, setuid root, unchanged) runs
  with **no argument** (it then changes the account of the process that runs it), on a new pty whose echo is off, with an
  environment of `LC_ALL=C`, `LANG=C`, `PATH` and `TERM` only, every other descriptor closed. No password is ever in its
  argument vector, its environment or a log: they go through the terminal only, each answer once. Its PAM service is
  `/etc/pam.d/passwd`, which on Omarchy 4.6.0 is `include system-auth` for auth, account and password (read: pam_faillock,
  pam_systemd_home, pam_unix `try_first_pass nullok shadow`). Settings writes no system file and runs nothing of its own as root.
- **The exchange** (C locale; libpam's prompts read from `libpam.so.0`): "Current password:" gets the current password, "New
  password:" and "Retype new password:" the new one. Success is passwd's "password updated successfully" with an exit status
  of 0. Asked again for the current password, or again for a new one (PAM refused it: "You must choose a longer password.",
  "Password has been already used."…), Settings stops passwd at once (SIGKILL, allowed: the real uid is the caller's) and says
  so: **never a second try**. Any other prompt stops it too. Each step waits at most 15 s, the whole at most 90 s. The words
  of passwd and PAM go behind Show Details with any password removed; the sheet says "the current password is not correct",
  "the new password was not accepted", "it was changed too recently", "the password could not be changed". A wrong current
  password counts as one failure for pam_faillock (`deny=10 unlock_time=120` in system-auth), as it does for passwd in a
  terminal. The sheet keeps the current password in its masked field until the answer (second audit, A2a-28): only passwd's "not
  correct" empties it, so a refused new password is typed again alone. It is held nowhere else, and closing the sheet empties it.
- **After the new password went in twice** (review of the Users pane, LOW-2), shadow may already hold it, whatever passwd does
  next. A step or the whole running out then, passwd ending by a signal, its output overflowing, or passwd exiting 0 without
  its words of success (counter-review, LOW-1), is **not** reported as a failure: the sheet says "Your password may have changed: the system stopped answering after the new one. Try the new password
  the next time you unlock or log in; the Vault was not changed." The Vault is **not** re-keyed then: re-keying it to a password
  passwd may not have set could lock the person out of it.
- **What is wiped, and what is not** (review, INFO-7; counter-review, INFO-6). Wiped with `explicit_bzero` before they are
  freed: the UTF-8 byte arrays Settings makes from the passwords for passwd and for gnome-keyring, the lines written to the
  pty, every chunk read from it and the accumulated transcript, the Diffie-Hellman shared secret, the HKDF results (the PRK and
  the output block) and the AES key, and the clear secrets once encrypted (the DH private value lives in OpenSSL's secure heap
  and is cleared when freed). **Not** wiped: the QML strings of the sheet's fields (the fields are emptied, the strings stay in
  the JavaScript heap until collected), the `QVariantMap` and its `QString`s that carry the request from QML to the Backend's
  worker, the copies Qt D-Bus makes while it marshals a message, the internal copies `QMessageAuthenticationCode` makes of its
  key and data during HKDF, and the temporary copies of passwd's output the exchange makes to read it (the lower-cased
  `said`, and the `transcript.mid()` slices handed to the prompt matcher and to the detail): those hold what passwd printed,
  never a password (the terminal does not echo), but they are freed without being wiped. A password is never logged, never put in an argument vector or an
  environment, and never part of an answer.
- **The Vault.** Omarchy's `/etc/pam.d/passwd` has **no `pam_gnome_keyring` line** (read on Omarchy 4.6.0), so PAM does not
  re-key the login keyring; adding one would change `/etc`. Settings re-keys it itself, only once passwd said the password was
  updated, through gnome-keyring's own D-Bus interface on the person's session bus: a Secret Service session (`OpenSession`),
  then `org.gnome.keyring.InternalUnsupportedGuiltRiddenInterface.ChangeWithMasterPassword(
  /org/freedesktop/secrets/collection/login, (session, parameters, current, "text/plain"), (session, parameters, new,
  "text/plain"))`, then `Session.Close`. That method is what gnome-keyring 51.1 exports for this (verified in the installed daemon's strings and in
  gnome-keyring's source, `daemon/dbus/gkd-secret-service.c`: it checks that both secrets come in a session of the caller and
  that the original opens the collection). It is gnome-keyring's internal interface (its name says so), the one a password
  change can use without a prompt; the supported alternative, `ChangeWithPrompt`, would make the person type both passwords
  again in a keyring prompt.
- **The session that carries them** (review, LOW-4) is the Secret Service's encrypted one,
  `dh-ietf1024-sha256-aes128-cbc-pkcs7`, as gnome-keyring (`gkd-secret-session.c`) and libsecret do it: Diffie-Hellman in RFC
  2409's 1024-bit MODP group, generator 2; the shared secret padded to 128 bytes, through HKDF-SHA256 (zero salt, no info) to a
  16-byte AES key; each secret AES-128-CBC with PKCS#7 padding under its own random IV, the IV as its parameters. Settings uses
  OpenSSL's libcrypto for the arithmetic and AES (a new link dependency, `openssl`, in `core`); the private value comes from
  OpenSSL's private DRBG and is marked `BN_FLG_CONSTTIME`, so its exponentiations take the constant-time path; every random
  draw is checked, and a failed one (the private value or an IV) fails the re-key, never a zero or partial IV. Settings falls
  back to the "plain" session **only** when gnome-keyring explicitly refuses the algorithm with
  `org.freedesktop.DBus.Error.NotSupported` (what `gkd-secret-session.c` answers for an algorithm it does not know); a timeout,
  any other error or a bad answer is "failed", never plain (counter-review, INFO-3). Plain sends the two passwords on the
  session bus to gnome-keyring-daemon in clear (a process of the same account; nothing else on that bus can read a method call
  addressed to another peer without being a monitor of the same account). Which session ran is written to the journal ("users:
  the Vault's re-key runs in the … Secret Service session", and the error's name when gnome-keyring refused; never a secret)
  and returned in `VaultOutcome.session` (the integration test's probe prints it); the page does not show it. With
  gnome-keyring 51.1 it is the encrypted one (its source negotiates it; not run against the real daemon).
- **Its outcomes, each in its own words** (review, LOW-3): re-keyed ("updated", nothing to say); no Vault (no Secret Service, or
  no login collection: "none", nothing to say); a keyring the old login password does not open (gnome-keyring's
  `org.gnome.keyring.Error.Denied`: "own", "The Vault has a password of its own and still opens with it."); anything else, a
  timeout included ("failed": "Your password was changed, but the Vault could not be changed: it still opens with your old
  password.").
- **Never through an administrator**: `account.setPassword` on the account in use is refused; it is for other accounts only.

### 2. Who may do what (AccountsService's polkit policy, unchanged)

From `org.freedesktop.accounts.policy` in 26.27.3:

| Action | Any | Inactive | Active session |
|---|---|---|---|
| `org.freedesktop.accounts.user-administration` | auth_admin | auth_admin | **auth_admin_keep** |
| `org.freedesktop.accounts.change-own-password` | auth_admin | auth_admin | **auth_admin** |
| `org.freedesktop.accounts.change-own-user-data` | yes | yes | **yes** |
| `org.freedesktop.accounts.set-login-option` | auth_admin | auth_admin | auth_admin_keep (not used) |

So: managing any account, the administrator right and another account's password ask for an administrator's password (a
member of `wheel`), kept for a few minutes. One's **own full name and picture ask for nothing**, as AccountsService's policy
ships it (`change-own-user-data`: yes); the owner confirmed it on 2026-12-13 and Q-59's line in the cahier says so. One's
**own password** does not use AccountsService at all (`change-own-password` stays unused): it goes through PAM with the
current password (section 1b). Grassfield ships no polkit rule.

### 3. Threat model and guards

Every guard runs twice: the page dims the control and says why (`Users.js`), and the Backend reads AccountsService's state
again right before it acts and refuses (`accounts.cpp`, `removalProblem`, `demotionProblem`), whatever the page sent.

- **The last administrator.** The only administrator account can neither lose the right nor be removed. Without it nobody could
  run sudo, approve a polkit prompt or give the right back.
- **The account in use** cannot be removed (userdel under a live session leaves the session without its owner). It may give up
  its own administrator right while another administrator exists, after a confirmation that says only another administrator
  can give it back.
- **A logged-in account** cannot be removed (logind's `ListUsers`); when logind does not answer, no account can be removed
  ("whether that person is logged in cannot be read"). AccountsService and `userdel` would otherwise kill or orphan its session.
- **Only listed accounts.** An action names an account by uid; the Backend acts only on a uid of the list it has just read
  (`ListCachedUsers` without AccountsService's system accounts and without uid 0), never on a path or a name the page sends.
- **Names.** A new login name is 1 to 32 of `[a-z0-9_-]`, starting with a lower-case letter or `_` (useradd's rule without
  machine accounts' `$`). A name is refused when the system has a user **or a group** of that name (`getpwnam_r`,
  `getgrnam_r`: `useradd` makes a group of the login's name) or when AccountsService knows it (`FindUserByName`). A full name
  is 1 to 128 characters with no control character (C0, DEL and C1: no line feed, carriage return or NEL), no line or paragraph
  separator (U+2028, U+2029: a name never breaks its row; counter-review, INFO-5), no bidirectional control (U+061C, U+200E, U+200F, U+202A to U+202E, U+2066
  to U+2069: an account could otherwise disguise its own name in the list; review, INFO-6), no `:` (the passwd separator) and no
  `,` (AccountsService refuses it; the login screen cuts the GECOS field at its first comma). Names read from AccountsService
  have the same bidirectional controls removed before they are shown; the joiners (ZWJ, ZWNJ) stay, Persian and Indic names
  need them. Every action map is checked for its exact fields and types; an extra
  field is a refusal (`validAccountAction`).
- **Password quality.** When libpwquality is installed, the system's `pwquality.conf` decides (`pwquality_check` with the login
  name, loaded at run time with `QLibrary`: not a link dependency); its own words go behind Show Details, the sheet says "the
  password is too easy to guess". Without it, at least 8 characters. Checked before any call, so a weak password makes nothing.
- **Nothing half made.** A refused or cancelled polkit dialog makes AccountsService answer `PermissionDenied` and change nothing.
  Add Account is two calls: if `SetPassword` fails after `CreateUser`, the Backend removes the new account again
  (`DeleteUser`, within the same kept authorization) and says so. Its home folder goes with it only when it is the new one:
  `/home/<login>` did not exist before `CreateUser` (useradd reuses a folder kept from an earlier removal, which the rollback
  must never erase; review, LOW-5) and AccountsService reports that very path as its home; otherwise `removeFiles` is false; if that removal fails too, the answer
  names the account, which has no password (nobody can log in to it) and stays in the list to be removed.
- **The picture.** The person chooses a file through the system's file chooser (the desktop portal's Open panel). Settings never
  hands that file to AccountsService. It opens it with `O_NOFOLLOW | O_NONBLOCK` (a link is refused, a FIFO never waits), checks
  that it is a regular file of at most 20 MiB, a PNG or a JPEG by its first bytes and at most 8192 pixels a side (read from the
  header before decoding), decodes it, cuts its centre square, scales it to at most 256 × 256 and writes a **new PNG** (no
  metadata: no location, no camera) to a 0600 file in the session's runtime folder. AccountsService then copies that file
  itself, reading it as the caller (it refuses a file that is not regular, or one too large) into
  `/var/lib/AccountsService/icons/<login>`; Settings removes its copy once AccountsService answered. Settings never writes under
  `/var/lib`.
- **Shown pictures** (corrected after the review of the Users pane, HIGH-1). Every account sets its own picture without a
  password (`change-own-user-data`: yes), so for an administrator's Settings each other account's picture is **hostile data**.
  The first version handed `/var/lib/AccountsService/icons/<login>` to a QML `Image` as a file: the file has no suffix, so Qt
  chose the decoder by sniffing its content, and a suffix-less EPS went to kimageformats' EPS reader, which runs Ghostscript
  (`/usr/bin/gs`); PDF, XCF and camera raw readers were reachable the same way. That broke `docs/specs/security-images.md`.
  Now the pane never gives an account's picture to an `Image` as a file: it asks the Backend's `image://accountpicture/<login>`
  provider (`src/accountpictureprovider.h`, off the GUI thread), which only reads `/var/lib/AccountsService/icons/<plain login>`
  through `accounts.h` `readPicture`: opened with `O_NOFOLLOW | O_NONBLOCK`, a regular file of at most 1 MiB, a PNG or a JPEG by
  its first bytes and nothing else, decoded by that one decoder (`QImageReader` with its format set, autodetection and content
  sniffing off), at most 2048 pixels a side, cut square and scaled to the size drawn. Anything else is refused before any
  decoder runs, and the page shows the initials. The state the page reads also names a picture only when `IconFile` is exactly
  that path and it is a regular file (not a link) of at most 1 MiB; an account's own `~/.face` is never shown here.
  `tst_accounts.cpp` (`ShownPicturesAreNeverSniffed`) feeds suffix-less EPS, PDF and XCF files and checks that no decoder ran.
- **The home folder choice.** Remove Account… asks first (a destructive sheet, Cancel the default): **Keep the home folder**
  (the default: `removeFiles` false; its files stay, reachable by an administrator) or **Erase the home folder** (`removeFiles`
  true; "This cannot be undone."). AccountsService refuses to erase a home that is the root file system.
- **Dev sessions** (ADR-0019) read the list (a canned one in the visual tests, `GRASSFIELD_ACCOUNTS_FIXTURE`) and change nothing:
  the Backend refuses every `account.*` action there, and the D-Bus guard lets only the reads of `isAccountsReadCall` through.
- **The Vault.** The login keyring is unlocked with the login password (Omarchy's PAM stack). One's own password change
  re-keys it (section 1b). Another account's password, set by an administrator through AccountsService (`usermod`), does not
  reach that account's keyring: nobody can open it without its old password, which is the point of a keyring.

### 4. Changes made elsewhere

The Backend follows AccountsService's signals on the system bus (`Backend.followBus("accounts")`): `UserAdded` and `UserDeleted`
on `/org/freedesktop/Accounts`, and `Changed` on every account. Each becomes `busChanged("accounts")` (at most once per 1.5 s
while they keep coming), and the pane reads the list again; an account sheet whose account was removed closes. The pane also
reads again when the window is active again (the polkit sheet closed) and after each action's answer.

### 5. Out of scope

Groups other than the administrator right; renaming a login or moving a home folder; the login shell; automatic login;
parental controls; guest accounts; password hints, expiry and "change at next login"; accounts of systemd-homed and of a
directory service beyond what AccountsService itself allows (they are listed; a change AccountsService refuses is said);
fingerprints of another account (Fingerprint & Key stays the account's own).

### 6. Packaging

`accountsservice` becomes a dependency of `grassfield-desktop` (`packaging/arch/PKGBUILD`, with a comment saying why). Install and
update: pacman installs it with the package or with the upgrade that brings this version; it is D-Bus activated, so
no service needs enabling and no step is asked of the person. Uninstall: pacman leaves it as an orphan dependency; it holds no
Grassfield file and nothing of ours depends on it afterwards. Settings links libxcrypt (`libcrypt.so.2`, in `core` and already a
dependency of AccountsService and shadow) and loads libpwquality only when present.

The lock and login screens do not use AccountsService: the lock reads the picture file directly and falls back to the initials,
the login screen lists accounts with `getent`. Both keep working when AccountsService is absent or stopped. Owner decision of
2026-12-13: the lock shows the AccountsService picture first, then `~/.face`, then the initials (`shell/security/LockMachine.js`
`avatarSource`, `Lock.qml`; docs/specs/security.md SEC5), so the picture this pane sets is the one the lock shows. Its safety is
unchanged: the plain login name check, and each picture only as the PNG the shell's image-copy helper made from a regular file
under its size limit. The login screen shows no picture at all (the initials, ADR-0071: it reads no file of an account before
it is opened), so there is no order to keep consistent there.

## Consequences

- One new dependency, no new root code, no polkit rule, no file written outside the person's own runtime folder.
- Changing the account's own password now exists in Settings, through PAM with the current password, and the Vault follows it.
- The settings spec drops its "no account editing in 1.0" exclusion; the cahier records Q-59.
- Tests: `tests/unit/settings/tst_accounts.cpp` (a canned AccountsService: every guard, each polkit refusal, the picture's copy on
  real files, the hash), `tests/integration/settings_dbus.sh` section 16 (a fake AccountsService and logind on a private bus, the
  real D-Bus code), `tests/unit/tst_settingsusers.qml` (the pane and its sheets), `tests/visual/users-pane.sh` (nested captures
  with a canned list); `tests/unit/settings/tst_ownpassword.cpp` (the exchange against a scripted passwd and against fake passwd
  programs on a real pseudo-terminal, never /usr/bin/passwd; the Vault against a canned session bus) and `settings_dbus.sh`
  section 17 (the Vault re-keyed against a fake gnome-keyring on a private bus); `tests/security/tst_lockmachine.qml` (the
  lock's picture order).
- Not verified: the pane against a running accounts-daemon (it is not installed on the owner's machine, and the tests never touch
  the real system bus); the sudoers rule for `wheel` (unreadable); the account sheet's file chooser through the portal; one's
  own password against the real passwd and PAM (never run against an account of the owner's machine) and the Vault against the
  real gnome-keyring-daemon.

## Alternatives considered

- **A Grassfield root helper** (pkexec, our own validation, `useradd`/`userdel`/`usermod`): the most R12 surface; rejected.
- **Omarchy's terminal** with `sudo useradd …` behind a sheet (ADR-0045's pattern for setups): a technical step for the person,
  against the delegated rule "no technical step for the end user"; rejected.
- **libaccountsservice** (the C client library): a GLib main loop in the Settings process for what five D-Bus calls do;
  rejected.
- **Writing the picture to `~/.face`** as well, so the lock shows it at once: writes into the account's home (another account's,
  for an administrator) as the caller; rejected (the lock reads the AccountsService picture first instead).
- **One's own password through AccountsService** (`SetPassword` with a hash): needs an administrator (`change-own-password` is
  auth_admin) and leaves the Vault behind; replaced by section 1b.
- **`pam_gnome_keyring` added to `/etc/pam.d/passwd`** (Arch's documented way for the keyring to follow passwd): a change to
  `/etc` and to the PAM stack of every passwd run; not done. **A Grassfield PAM conversation** (libpam's `pam_chauthtok` in
  Settings): pam_unix needs root to write `/etc/shadow` and would run `unix_chkpwd`/`unix_update` helpers itself; passwd is the
  setuid program made for it.
