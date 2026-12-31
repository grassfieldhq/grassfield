# Grassfield Passwords (`apps/passwords`)

Cahier des charges section 6.20 (Q-174), ADR-0114. The passwords that Sanaga keeps in the Vault, and those of the network places: seen, copied, changed, made,
checked, brought in and taken out. The Vault is the Secret Service (gnome-keyring in a Grassfield session): the app keeps nothing of its own there but the password of the file that goes between the person's
devices, when they turned that on (ADR-0120), and the keys of the one-time codes (Q-175, ADR-0125). A second part of the window is for the passkeys of the browsers (section 6.21, ADR-0117).

## Goals

- See and correct what the browser saved, without the browser.
- Make a good password, and find the bad ones.
- Bring the passwords of another browser, and take them away.
- Have the same passwords on the person's other devices, phones included, without a server or an account.
- Give the one-time codes that sites ask for after the password, in the place of an app on the phone.
- Show nothing to somebody who only finds the session open.

## Requirements

- **PW-1. What is listed.** Three searches of the Secret Service, and nothing else: `application=sanaga`, the schema `org.grassfield.NetworkPassword`
  (`passwordlogic.cpp` `searches()`), and the schema `org.grassfield.OneTimeCode` (`codeSearch()`, which the synchronisation does not ask for). Of Sanaga's items only those whose `site` is an `http` or `https` address: its own secrets (`https://api.anthropic.com`,
  `sanaga://sync`, `sanaga-mcp:…`) are never listed, counted, checked or exported. The list shows the site, the user name and the group; it never holds a password nor a key.
- **PW-2. One login, two programs.** A login added here has the four attributes and the label Sanaga writes (`application`, `profile`, `site`, `user`; the main
  profile is an empty text), so Sanaga fills it once it has read its list again (at its start, or when its own page of passwords opens); a password changed here is filled at once. `site` is the origin,
  `https://host[:port]`, from whatever address is typed. An edit of the password alone writes into the same item: its attributes and its label stay. The Secret Service has no change
  of a user name: another item is added with the other attributes as they were, then the old one is deleted. The site is not editable.
- **PW-3. The confirmation.** Before a password is shown, copied, edited, checked, compared (an import) or exported: see "The confirmation". Adding, deleting (which asks first), copying a user name and
  opening the site need none. An export has a question of its own, every time, and so has the file between the devices (on, joined, off). A sheet that is closed takes its confirmation with it.
- **PW-4. Shown.** 30 s at most, and hidden at once when the window loses the keyboard, is minimized or closed, when another password is chosen and when the session locks. It is a text that cannot
  be selected; a screen reader says it while it shows.
- **PW-5. Copied.** With the hint `x-kde-passwordManagerHint=secret` (no clipboard history keeps it, ADR-0034 and ADR-0101), taken back after 60 s if the clipboard still holds it, when the session
  locks and when the app quits.
- **PW-6. The generator.** 12 to 64 characters (20), with or without symbols. Each character is drawn from the kernel's random source (`getrandom`); a byte that would favour some characters is
  drawn again, and so is a whole password that lacks one of its kinds or that the app would call easy to guess. `l`, `I`, `O`, `0` and `1` are left out. The symbols are `!#$%&*+-=?@_`.
- **PW-7. Easy to guess, used for several sites.** On request, after the confirmation: see below. The result stays in memory until the window closes, the session locks or the list changes.
- **PW-8. No network.** No icon of a site, no check against lists of leaked passwords, no server. Open gives the address to the default browser. Between devices, a file goes by the person's own programs: see "Between devices".
- **PW-9. Bounds.** What comes from the Vault or a file is shown as plain text; a CSV file is read within bounds. A user name (256 characters) and a password (1024) are on one
  line: a line feed would make two lines of the list that Sanaga reads. A user name has none of the characters that turn the direction of a text (U+061C, U+200E, U+200F, U+202A to U+202E, U+2066 to U+2069), and no address has: they would
  make it read as another. A password may hold them: it is typed, not read.
- **PW-10. One window and one instance.**
- **PW-11. The one-time codes.** The key of a code is an item of its own, never a part of Sanaga's; a code is seen, copied and hidden as a password is; its key is shown after a question of its own only. See "One-time codes".

## The window

860 × 600 px, 620 × 400 at least (`passwords.*` tokens). On the left the search (site and user name, without case or accents), the list, and the network places under their name.
On the right the password chosen: its site (Open), its user name (Copy), the password (Show or Hide, Copy), when it was changed, the browser's profile when it is not the main one, then Edit… and
Delete…. A network place has no Edit: Files asks for the new password itself. In a narrow window each value has a line of its own. The toolbar has Check Passwords, New Password and a menu (New One-Time Code…, Between Devices…, Import…, Export…).
Under the password, a login has its one-time code: Add…, or Show, Copy and a menu (Show the Setup Key…, Remove the Code…). In the list, a clock marks what has a code. The codes of accounts whose password is not here stand under their name, before the network places.

| State | What it says | What it offers |
|---|---|---|
| `opening` | Opening the Vault… | |
| `absent`: nothing answers for the Secret Service | The Vault does not answer | Try Again |
| `locked` | The Vault is locked | Unlock…, which has the session's own sheet ask for its password |
| `ready`, empty | No passwords yet, and how they arrive | Import… |
| `ready` | the list | |

After a check the list can show only the passwords to change, each with a sign and words: "Used for 3 sites", "Easy to guess".

Keys: Up, Down, Home and End in the list, Ctrl+F to search, Ctrl+N for a new password, Ctrl+Shift+C to copy the password chosen, Ctrl+Shift+O to copy its one-time code, Delete to delete it (it asks), Ctrl+W to close. Return never shows a password.

## Passkeys

"Passwords" and "Passkeys", above the search, are the two parts of the window. The second is a view of `grassfield-passkeys` (`docs/specs/passkeys.md`, "The commands"), which keeps the keys and never gives one; the app reads none of its items in the Vault.

- The switch **Use Grassfield for passkeys in the browsers** (off by default: `--status`, `--on`, `--off`), always at the top, with what it does: which browsers, that each use asks for the password or the fingerprint, that Sanaga
  cannot yet, that passkeys are not synced, and to keep another way to sign in. It shows what the program answers, not what was asked. On with nothing running behind it, the window says so.
- The list (`--list`): the site and the account, the newest first; the one search serves both parts. On the right the site, the account and the date it was added, then Remove… (`--forget`), which asks first and says that the site keeps
  its half. There is no Copy and no confirmation by polkit: nothing secret is there.
- The program is named by its whole path (`/usr/bin/grassfield-passkeys`), without a shell, 20 s to read and 60 s to change, 1 MiB of answer; the one thing it is given is the passkey's identifier, a random number. It runs when the part is
  opened, when the window comes back to it and after a change, never before. What it says of a site is shown as plain text without control or direction characters.
- `locked` offers Unlock…; an answer that is none is "The passkeys could not be read", with Try Again.

## The confirmation

Four polkit actions (`packaging/passwords/org.grassfield.passwords.policy`), never for a remote or an inactive session: `org.grassfield.passwords.reveal` to show, copy, change, check or compare a password, and to show or copy a one-time code (`auth_self_keep`),
`org.grassfield.passwords.export` to write all of them to a file (`auth_self`: asked each time, in words that say it is the export), and `org.grassfield.passwords.devices` to turn the file between devices on, to join one, to show or copy
the file's password, or to turn it off (`auth_self`), and `org.grassfield.passwords.setup-key` to show the key of one one-time code (`auth_self`): whoever has it makes those codes for ever. The app asks polkit with `CheckAuthorization`, for its own process (its name on the system bus) and with the person's interaction allowed; polkit asks the session's agent, Grassfield's authorization sheet, which checks the password
with PAM. No password of the account passes through the app.

- polkit is asked each time. It keeps a yes to `reveal` a few minutes for this process alone, and answers at once meanwhile. It keeps none to `export`, to `devices` or to `setup-key`, and a yes to one action is none to another.
- One question at a time. A yes serves what it was asked for: an export asked for while another question waits, or what is asked for after a lock, has a question of its own.
- The sheet takes the keyboard from the window. What was asked for happens once the window has the keyboard again, within 30 s; later, it is asked again.
- Refused, closed, no agent, no polkit or no action installed: nothing is read from the Vault, and the window says which it was.

**What it does not protect from.** A program that runs as the same person asks the Secret Service itself: gnome-keyring answers any program of the session while the Vault is open. The confirmation is for the
person who sits at an open session, not for a program (ADR-0114, 3).

## Easy to guess

A local estimate, not a promise (`passwordlogic.cpp` `guessBits`). The password is read from the left and its steps are counted: a character is one step, and none when it follows from the one before it (the same, the next or
the previous one of the alphabet or the digits, its neighbour on a QWERTY or an AZERTY row); a word of a list of about fifty common ones, the user name or a part of the site's name is one step for its whole length, capitals and usual
swaps (`@` for `a`, `0` for `o`) set aside. Each step is worth log2 of the characters it could be (26 small letters, 26 capitals, 10 digits, 33 signs, 100 others, for the kinds the password uses). Under 50 bits the password is easy to
guess: `P@ssw0rd123!` and `azertyuiop` are, eight characters drawn at random among all kinds are not.

"Used for 3 sites" counts the different sites with the same password. Two passwords are compared by an HMAC-SHA-256 whose key is drawn for that check and forgotten with it.

## One-time codes

The code of six digits that a site asks for after the password (TOTP, RFC 6238; ADR-0125). `otp.cpp` reads the keys and makes the codes, `codes.cpp` is what the window sees, `otppicture.cpp` reads a picture.

- **What is kept**: an item of the schema `org.grassfield.OneTimeCode`, whose secret is `otpauth://totp/…` in one form. Its attributes are the `profile`, `site` and `user` of its login, or the `issuer` and `account` of one that stands alone. Nothing of the key is in
  them, nor in the label. It has no `application`: Sanaga does not meet it, and neither do the check, the export and the synchronisation.
- **To add one** (New One-Time Code…, or Add… beside a password): type or paste the key (32 letters, usually; spaces, dashes, small letters and a missing `=` do not matter) or the `otpauth://` address, or give a picture of the QR code, chosen or pasted.
  Then the window shows the code that the key makes, with the time it lasts, and the names of an account that stands alone. The person compares it with their other app, or types it on the site. **Nothing is kept before Add.** The key is a password's field; it is let go when the sheet
  closes and when the session locks, and the digits are dots while another window has the keyboard. A key that is there already is never written over.
- **What is refused, in words**: HOTP (`otpauth://hotp`: a code for each use, which is not the same in two places), another kind of address, another calculation than SHA-1, SHA-256 and SHA-512, other lengths than six to eight digits, other periods than 10 to 300 s, a key
  under 10 bytes or over 128, a character that no key has. What would be kept is read back first: it has to make the same codes.
- **A picture** (PNG, JPEG, WebP, BMP, GIF; 32 MiB; 16 384 points a side) is decoded away from the window, made grey and at most 4096 points wide, and handed to `/usr/bin/zbarimg` on its standard input, with Preview's arguments and bounds (`apps/recognition.h`): it is asked for the text on its output and nothing else.
  No other decoder than those of the five formats is given the file. There must be one code of this kind in it. The program gets no name of a file, what it says of its troubles goes nowhere, and the app writes no file of the picture. The window then offers the Trash for a picture that was
  chosen, which still holds the key; one that was pasted stays in the clipboard and in its history, and the sheet says it under the button. Without zbar a sentence says so, and that the key can be typed.
- **The export code of Google Authenticator** (`otpauth-migration://offline?data=…`, `otpmigration.cpp`), typed, pasted or in a picture, holds several accounts. They are shown as an import is, line by line, without their codes: which are added, which have the names of one that is there already (it stays, and is not compared), which cannot be kept (HOTP,
  MD5) or is not, because another key in it has the same names. While the passwords are being checked, the sheet says to give it again in a moment. Each one stands alone, with the names that the other app gave it. A code with one account is as the one of a site. That app shows a code for every ten accounts: the sheet says which one of them this is. What is not whole, or has more than 100 accounts, is refused.
- **Shown** (Show, after `reveal`): 30 s at most, under the rules of PW-4. It changes by itself at its second. How long it lasts is a ring that empties and a number of seconds; with Reduce Motion the ring goes from one second to the next at once. A screen reader says the digits one by one, and
  that they change every 30 seconds: not the seconds. **Copied** under the rules of PW-5.
- **Show the Setup Key…** (after `setup-key`, each time): the QR code (`/usr/bin/qrencode`, on its standard input; without it the key alone), the key in groups of four, and what is unusual in it (its digits, its period, its calculation). 2 minutes at most, and only while the window has the
  keyboard. The code carries the names of today: a login may have changed its user name since. Copy the Key follows PW-5.
- **With its login**: deleting the login deletes the code too, and the question says it; another user name takes the code along, and is refused when a code is there already under that name. Both are there under the new name before either goes under the old one. When Sanaga or the
  synchronisation takes the login away, its code stays and stands alone, under the name of the site; it is with the login again when that comes back.
- **The clock**: the code is made with the date and the time of the computer. When they are wrong the site refuses it, and the sheet says to look there.

## A Vault without a password

Omarchy's own keyring has none, and gnome-keyring keeps such a one as a text file. When it reads that file it changes a password that holds a `\` (an escape there) or starts with a space, and a secret with a line break makes it
refuse the whole file. It reads it at each login, and in the same session too, once another secret was saved at a later second. A `\n` in a password is a line break from then on; the next secret that is saved puts that line break in the file, and at the login after it nothing in the Vault can be read any more. So with such a Vault a new password, an edit and an import refuse these passwords, and say why (`SecretVault::plain`, `survives`; one of several keyrings that hold logins is enough, since a password is changed in the keyring where it is); a line break is refused in every Vault. What the other programs of
Grassfield write there has none of these signs: `apps/vaulttext.h` for Agenda, Backups and the password of the file for the other devices, and `docs/specs/passkeys.md` PK19. The two that keep a secret as they got it leave out one that such a
Vault would change: a share's password stays in the session's memory only (`docs/specs/system-dialogs.md` SC9c), and what comes from KWallet stays there (SC10). A password that comes from the file for the other
devices and that such a Vault would change is not written there: it stays in the file ("Between devices"). One that a browser saves is written by the browser itself, and nothing here can prevent it: with a `\` in it, it is wrong after the next login at the latest, and with a `\n` it
does what is said above. The file for the other devices has it as it was typed, when a run came before the end of the session. What an earlier version of Grassfield wrote there from that file stays there too, with what comes of it: a password on the Vault puts an end
to both. `tests/integration/passwords_vault.sh` has the real gnome-keyring show all this.

## Import and export

- **Read**: Chromium and Chrome (`name,url,username,password,note`), Firefox (`url,username,password,…`) and Bitwarden (`…,type,…,login_uri,login_username,login_password,login_totp`), by the names of their columns. UTF-8, 4 MiB,
  10 000 lines, 64 columns, 16 384 characters a field and 20 000 addresses at most: past a bound nothing is taken. Bitwarden's several addresses make several logins, 100 at most: a line with more is left.
- **Said before anything is written**, line by line: added, password changed (the same site and user name are in the Vault's main profile with another password), or left, and why: the same password is there already, not a website's address,
  no password that can be kept, one that this Vault would change (below), a user name that cannot be kept, too many addresses, twice in the file, or, when it is another password or another key, that another line has this account or this name (the first is taken).
- **The one-time codes**: the column `login_totp`, `totp`, `otpauth` or `otp` holds a key or an address. Each line says whether its code is added, cannot be kept, or is not added because the Vault has a code with these names already: that one stays, and the line says that the two were not compared. A line with a code and no website is an account that stands
  alone, under its own name; when it has a password too, that one is left out, and the line says so.
- **The passwords that are left out are counted**: under the plan's title, and again in the question about the Trash, which says to look for them in the file first. So are the codes, in that question, for a file and for the picture of an export code: how many were not kept, and how many have the name of one that is in the Vault, which may have another key.
- **What changed meanwhile stays.** The Vault is listed again before the first password is written, and each login is looked at again just before its own is: one to add that is there now, and one to change whose date is no longer that of the plan, stay as they
  are, and the result says how many.
- **It is not left halfway without a word.** Closing the window while it writes says so first; a second time closes it. A lock stops it: once the session is open again the window says how many were kept, and that the file is still there, in clear.
- **Then** the app offers to move the file to Trash: it holds the passwords in clear, and so does the Trash until it is emptied.
- **Written**: `name,url,username,password`, for its owner alone (mode 0600), after a warning and the confirmation. The logins of every profile are in it; the network places are not, nor the one-time codes: the warning says so. A spreadsheet may read a field that begins with `=` as a formula: the
  fields are written as they are, since a password changed would be a password lost.

## Between devices

"Between Devices…" (ADR-0120, R-6.20.7). Off at first. A KeePass file, in a folder that a program of the person's carries (Nextcloud, Syncthing, a drive), holds the logins of the websites too. Another computer with Grassfield reads it, and so do KeePassXC
(Windows, macOS, Linux), KeePassDX (Android), KeePassium and Strongbox (iPhone). The app has no network code: it reads and writes a file.

- **On.** *Create a File…* (a place, then a password typed twice, with its strength in words; one that is easy to guess is refused; *Suggest One* gives four groups of five characters, 99 bits) or *Use a File From Another Device…* (its password, whatever it is: one that is easy to
  guess is used, and the window says that the file deserves a longer one). Both ask the confirmation. A file that is there already is never written over by *Create*. The password is kept in the Vault, in an item of the app's own
  (`xdg:schema=org.grassfield.PasswordsFile`) that no list, check or export meets; the window shows or copies it after the confirmation of this file, asked each time (it opens all the passwords, wherever the file is), under the rules of PW-4 and PW-5.
- **Off.** Asks the confirmation. The file stays where it is, for the other devices; its password leaves the Vault, and the state goes.
- **What goes.** The logins of the websites, of every profile of Sanaga (a profile that is not the main one is a field of the entry, "Grassfield profile"). Title, address, user name, password; the notes of an entry are not touched. Not the network places, not
  the passkeys, not the one-time codes: the sheet says so. The fields that another app keeps its codes in (`otp`, `TimeOtp-Secret-Base32` and the others) stay in the file as they are. From the file come the entries with a website's address, a password and a user name that PW-9 allows. Those of the recycle bin and of the templates, and those whose user name or password refers to another entry (`{REF:…}`), stay in the file only.

**The same everywhere.** Once everything has been exchanged and nobody changes anything, every device has the same logins with the same passwords, whatever the order of the changes, of the conflicts and of the copies; the file has each login once, and the
password that was written last is the one that stays. A run does four things, in this order:

1. **The copies first.** What other devices wrote, and is beside the file as the copy of a conflict, is brought into the file before anything is compared (`absorb` of `kdbxentries.cpp`). Two devices that bring the same copies together make the same file, whichever of them was
   in the other's place: by entry, the later version stays and the other one is in its history. Two versions of one second: what they say decides, in the same way everywhere, and the one that stays is dated a second later, so that a device that had the other one sees a change.
2. **What changed in the Vault** since the last time goes to the file.
3. **One entry for each login.** Two devices that saved the same login before they met made two entries of it. The newest one stays, or the one that a person made something of (a title that is not the site's name, notes, an attachment): it takes the newest password. The
   other's versions go to its history. Two that a person made something of stay two, the newest one stands for both, and a deletion is of both. **Two accounts of one site** under one user name, which only their addresses tell apart (`/photos` and `/mail`), stay two as well,
   whatever their titles: only an entry with the same address, or with the site alone, is one login with another. (Beside two accounts, one with the site alone stays too: nothing says which of them it is.) The Vault knows the site only and has the newest of them: what is changed or deleted there is that one, and after a deletion the next one takes its place.
4. **The Vault takes what the file says.** Every device draws the same from the same file.

An entry that is known and is missing comes back under its own number and with its own date, never as a new one, so that it is not there twice when a copy brings it too. A deletion is dated a second after the version that whoever deleted it knew, not of the day: a password that
another device had saved after that one survives it. An entry that was deleted because another one has its login leaves its versions to that one, those that another device had put in it meanwhile included.
`tests/unit/passwords/tst_syncsimulation.cpp` plays this: two and three devices and another program, with conflicts, copies in any order, a device that is away, files from before, keyrings from before that lack from one to
nearly all of tens of logins, runs that end between two writes, several accounts of one site, clocks that differ; and a device whose Vault has no password and changes what it holds from one session to the next, and in the middle of a run. `SyncTest.WithAndWithoutAPassword` plays the same acts twice, with and without a password on some Vaults, and compares the two files.

**What is compared** (`syncplan.cpp`), entry by entry. The state remembers, for each login that is on both sides, the entry's UUID, the item of the Vault, the two dates at which they were the same, when the item was made and when the entry was put where it is.
An item is a number, which a keyring that is made again gives to another login: a pair stands when the item was made at the date it remembers, or has the site, user name and profile of the entry. Else its item is taken as gone, and what has the number now is a
login of its own. The Vault does not hold the file's password when the file is joined: it is a new Vault, and every pair is forgotten.

| What changed since | What happens |
|---|---|
| The Vault only | The file gets it. The version replaced goes to the entry's history, in the file |
| The file only, with a later date than the one known | The Vault gets it |
| The file only, twice in the second of the date that is known (its history holds a version of that second) | The Vault gets it: a date that did not change is not proof there |
| The file only, with an earlier date (a copy of the file from before was put back, by hand or by whoever carries it) | The Vault keeps its own and the file gets it again, with the date that it had, or a later one when it changed here since; the older version goes to the history |
| Neither, and the login is older in the Vault than it was (a keyring from before was put back) | The Vault gets what the file says. An older date with a password that the entry never had is a clock that was put right: that is a change. When the file is from before too, it does not have all that the entry had, and proves nothing of the kind: what the two say keeps its own dates, and not the later one that is known, so that the later password, which another device has, is still the later one. A password that the entry never had, saved while the clock was wrong, then goes to its history, just before the one that stays |
| Both, the same password | Nothing |
| Both, another password | The later date wins, the other version goes to the entry's history. The same date: the file's wins. Two versions have one when both were saved in one second, or while the date known of the login was still to come (a clock that was ahead). That is seen when the two versions meet, in the file, its history or a copy. When an older file took the place of the one that had the first of them before any other device saw it, the date says nothing, and each device keeps its own until that login changes again: the passwords of the Vault are not all read at each run for that. Deleted on one of them meanwhile, the login goes from both, with the password of the other |
| Nothing known, the same site, user name and profile | One login: as above |
| Only in the Vault, or only in the file, never met | It is added on the other side |
| Deleted in one place, unchanged in the other | Deleted there too: `DeletedObjects` in the file; its recycle bin when the entry holds more than a login (notes, attachments, other fields) and the file has one. Every entry of that login goes, up to the version that was known |
| Deleted in one place, changed in the other | It stays, and comes back |
| Missing from the file without a trace of a deletion (an older copy was put back) | It is added again. When another entry has its login there, and the login is older in the Vault than it was, it goes with that one: the file does not say that the missing one was deleted, since another device may have a later password in it |
| Deleted there up to a version that is not the last one (dated before it, or the recycle bin has an earlier version), or put back since, or the whole file is older than one that was seen | It stays: added again, or taken out of the bin |
| Deleted here, then saved again with the same site, user name and profile | The same login: the later date wins |
| Deleted here while the file cannot be written | It stays deleted here, and is deleted there once the file can be written; a question that was answered in between is asked again |
| Deleted on both sides, in the file up to an earlier version than the one that was here | The file says that it was deleted up to this one: a copy that still has it does not bring it back |
| Deleted on both sides, and there again in the file (an older copy was put back) | It comes back: delete it again |
| Gone from the Vault: more than five at once; or, however few, when none of what both had is left, when a login is older than it was, or when two or more of those that are missing were made after the last change known of what is left | Nothing is deleted. The window says how many and asks: bring them back, or delete them on the other side too. The question waits for its answer, whatever is saved meanwhile |
| Gone from the file: more than five at once, and more than half of what both had (what is on neither side any more is not counted) | The same question |
| A user name changed here, or there | The same entry, with its new name. When another login has that name, they are one login from then on |
| A new user name, given here by the app, and another login saved here under the name of before, or given it, before a run | Two logins: the entry takes the new name, and the other one has an entry of its own. When the entry was changed elsewhere after the new name was given, it keeps its name, and the login saved under it here is that one, unless the first was saved again under its new name since |
| A login deleted here, while its entry, or another that said the same login, gets another name in the same run | Only what still has the name of the deleted login goes: the one with the new name stays |
| The file has a password that a Vault without a password would change ("A Vault without a password") | It is not written there, and the sheet says how many there are. What this Vault has under that name stays (an older password, or none), is no change, and gets the next one that it can keep. Deleted here, only that older one is: the login stays in the file. Deleted in the file, it goes from here too |
| Such a Vault has made another password of one that it had (a browser had saved it there, or an earlier version of Grassfield did), and nobody saved that login here since | It is still the version of the entry whose date is the one that was known, in the recycle bin too, and no other one that looks like it: nothing goes to the file |
| The same, and the file does not have that version any more (one from before came back) | The Vault gets what the file says, and what it had goes to the history, never in the place of a password. When the entry is only missing, neither side changes; when the person asks for it back, what is here is all there is, and it goes back. (One that still holds a `\` and that no version of the entry explains may be the password itself: it is taken for it.) A new user name that such a file lacks too is not sent again: it stays here |
| A login saved here since, or never met, is what such a Vault would make of the password that the entry has now | With a `\` in it, the file's stays, and what is here goes to its history. With a space at the start alone, the later one is the password: a person may have left it out |
| An empty password in such a Vault | It is what the Vault left of one: the file's takes its place, or stays in the file alone |
| The keyring of an earlier day, of such a Vault | What it made of any password that the entry had is no change |
| Another device gives a login a new user name, and its password is one that this Vault would change | The Vault keeps the user name and the password that it has. Saved here again under that name, it is a new login: the other one stays as the file says it |
| A new user name, given here by the app, and a later password in the file | The name goes to the file, the password stays. Saved again under the new name since, or under the old one just before the app gave the new one, it is a password like any other: the later one wins |
| The Vault has a password now | What it could not keep comes from the file, and what it had changed is put right |

**What "Delete" is for**: the logins that the question on the window counted at the moment of the answer, and no other. The state says which they are. The Vault or the file may be another one by then, or another run may have asked about more: a login that is there again stays, and
any other one that is missing, on either side and however few they are, is asked about in its turn. One that was named and is on neither side by then is kept as deleted, so that no older copy brings it back.

A clock that is wrong: when both sides changed, the device whose clock is ahead wins; a change made by another program whose clock is behind the date known is taken for an older copy. In both cases what lost goes to the history. Such an entry has a version in its history that is later than itself: a deletion from before that version is none. What this app changes is always dated later than the version it replaces.

**The history** is the file's: how many versions an entry keeps is a setting of it (`HistoryMaxItems`), ten in a file that this app makes, and another program may put it at none. A version that lost is kept for as long as that lets it, and no longer. A deletion for good has no
history: one that another program dates, by its own clock, after a password that it never saw takes that password with it.

**A keyring from before** is seen when a login of it is older than it was, or has an item that is older than the one that was known, or whose last change was before that one's; when a login that was gone the last time is there again as it was; and when it only lacks some, which it does without a trace: then two at least of those that are missing, in the file too or not, were made after the last change known of what is left. (A login
that was saved again since the last run says of the keyring only when it was made.) All that is missing is asked about then, however many logins there are, an older one that was deleted since included; and more than five always are. So are two logins that somebody made last and deletes. One that lacks a single login, and where nothing
else is older, cannot be told from one where that login was deleted: it goes from the file too. Two such keyrings, put back one after the other with a run between them, are looked at one by one: where each lacks a single login that the last run knew, neither is asked about. What such a keyring lacks and the file lacks as well is not taken for deleted
either, and is asked about once the file has it again; when the person answered meanwhile that nothing was deleted, it comes back with the file, without another question. Until then
it counts among what is missing, and more questions come: at each later deletion here when there are five of them, or two that were made after the last change known of what is left; with one, when the login that is deleted was made after that change as well.
One answer "bring them back" ends it. What was deleted on the other devices since comes back with an old keyring, as a login that was never met.

**The age of the file** is the latest date that something in it was made, changed, moved or deleted. The state keeps the latest that was seen; a file whose own is earlier is one from before, and nothing is deleted here for what it says. It is put right by the
same run: what it misses goes to it again, with the dates that it had, and the file is dated of that moment. A date more than ten minutes to come is a clock that is wrong, here or there: it is set aside, and nothing says how old such a file is, so that what is deleted in it is judged by the dates of each login. When the older file comes back three times in a row, the window says so: the program that carries it is at fault.

**Copies left by a conflict.** `name.sync-conflict-….kdbx` (Syncthing), `name (… conflicted copy …).kdbx` (Nextcloud, Dropbox) and `name_conflict-….kdbx` (ownCloud, and this app: below), beside the file. They are brought in before the
file and the Vault are compared, 20 a run and for 30 s (the first one always; the others with the next runs), and moved to the Trash once the file is written. One that cannot go there is remembered and not brought in twice.
Anybody who writes in the folder can leave such a name: a copy whose key asks for more memory or work than the file's own is refused before anything is computed, and one that does not open (another password, damaged) is remembered by its place, size and date,
and not looked at again until one of them changes. A copy is counted, and that is kept, before it is looked at: after three runs that ended there, the runs go on without it. The window says that a copy could not be brought in.

**When.** With the app open: when the Vault opens, a second after a change, by *Sync Now*. Without it: `grassfield-passwords --sync`, a run without a window that ends by itself, started by `grassfield-passwords-sync.timer` (every 15 min) and
`grassfield-passwords-sync.path` (the folder of the keyrings changed: the browser saved a login). Both are user units, enabled when this is turned on and disabled when it is turned off. The run does nothing when it is off, when logind says that the session is
locked, is not on the screen, or does not answer, and when the Vault is closed: it never asks to open it. It ends after three minutes at most; if it was not done by then, the window says that the file took too long.

**What a run costs.** Nothing new on either side (the file's size, date and number; the Vault's items and dates): neither the file nor a password is read. The file is written only when its content changes: a file beside it, flushed to the disk, then renamed over it, once it is
checked that nobody wrote it meanwhile (three tries, then the next run). Between that look and the rename another program may still write: the two files change places in one step (`renameat2`), and a version that nobody read is kept beside as the copy of a conflict, which
the same run brings in. On a folder that cannot do that (some servers'), the look is just before the rename. One run at a time, by a lock file. Each item of the Vault is looked at again just before it is written over, and what was written is
read again at the end: what a browser saved meanwhile stays, and the next run finds that both sides changed. The Secret Service dates its items to the second and has no call that writes an item only if it is still the one that was seen: a password that is saved between the look and
the write is written over, and the second of two that are saved for one login in the second in which a run reads it may wait for the next change of that login.

**A run that ends too early.** Once something was written in the Vault, a run that is stopped (the session locks) writes nothing more, and says in the state what it wrote before it ends. For a process that ends between two writes, what is about to be written, what is the same on both sides already, and what the person is about to be asked, is kept in the state before the
first one: a login that such a run had met and that is deleted before the next one was here, and its deletion goes to the others. The next run takes an item that says what the entry said at the date it noted for the file's, and not for a change made here. The entry may be one with another by then, or have another name: that version, with its name, its password and its date, tells it wherever it is. Where no entry has it any more (it was deleted since, its history is full, or an older file came back), nothing tells what that run wrote from a password that was saved here at that moment: it counts as a change made here, stays on every device, and what
it takes the place of goes to the history. Where that cannot be kept, nothing is written in the Vault.

**What the app keeps**: `~/.local/state/grassfield/passwords/sync.json`, mode 0600: where the file is, its size and date, the pairs of identifiers with their dates and whether the question that waits names them, which entries a Vault without a password has with a password that it changes, or under the user name of before (their numbers), how many it cannot have, those that are being written in the Vault, the latest date seen in the file, the copies that were looked at (their place, size and date), the last time, the last trouble. No user name, no site, no password. Beside it `previous.kdbx`, mode 0600: the encrypted file as it was
before Grassfield last wrote it, for the day when something went wrong. Turned off, both go.

**What stands in the way** is said in the window's list, with *See Why…*, and in the sheet: the file is gone; it cannot be read, or written; there is no room on the disk; its password changed (*Type Its New Password…*); it is damaged, too large, too heavy, of an older
form or encrypted in a way not known here; it is only read; another program keeps writing it, or puts older ones in its place; it takes too long; a copy beside it could not be brought in. Nothing is deleted here in any of these cases.

## The file

KDBX 4.0 and 4.1, read and written by `kdbx.cpp` (the format) and `kdbxentries.cpp` (what its XML means), with OpenSSL, zlib and Qt's XML reader.

- **Read**: AES-256-CBC and ChaCha20; Argon2d, Argon2id and AES-KDF; gzip or none; the ChaCha20 or Salsa20 inner stream. Not read: KDBX 3 and before, Twofish, a key file or a hardware key. **Written**: with the settings that the file has. A new file: AES-256-CBC, Argon2id
  (64 MiB, 10 passes, 2 lanes), gzip. Each writing draws a new seed, vector and inner key; the salt of the key's function stays, so that the password is worked on once.
- **A hostile file** (`kdbx.h`): 64 MiB, 128 MiB unpacked, 64 MiB of XML, two million nodes, 64 levels; for the key 512 MiB, 32 GiB of memory times passes, 100 million rounds of AES, 64 lanes. The parameters of the key are checked before anything is computed; the
  header's code (HMAC-SHA-256) before anything after the header is read, and each block's before it is decrypted. A document type or an entity ends the reading. A document without its first group is a damaged file. A copy of a conflict has the file's own cost for a bound.
- **Nothing is lost**: every element, attribute, field, attachment, date and unknown header field that was read is written back in its place. What is made is read again and compared with what was meant before it takes the place of the file. When the structure holds something that
  could not be written back as it was, the file is **read only**: its passwords come, and nothing is written.

## Interfaces

- The Secret Service through libsecret, asynchronously, over an encrypted session. A call is never cancelled: it may hold the prompt that unlocks the Vault (ADR-0035, decision 9-50).
- `org.freedesktop.PolicyKit1.Authority.CheckAuthorization` on the system bus; `org.freedesktop.login1`: the session's `LockedHint`, which the shell sets, and `Active` for `--sync`.
- `grassfield-passwords --sync`, and the user units `grassfield-passwords-sync.{service,timer,path}` (`systemctl --user enable --now`, `disable --now`).
- The session bus name `org.grassfield.Passwords` (`Activate(token)`): a second launch brings the window forward.
- The global menu: File, Edit and Password.
- `/usr/bin/grassfield-passkeys`, for the passkeys' part.
- `/usr/bin/zbarimg` and `/usr/bin/qrencode` (both optional), for the QR codes of the one-time codes: on their standard input, 60 s and 3 s, lowest priority for the first.
- `GRASSFIELD_PASSWORDS_QML` and `GRASSFIELD_PASSWORDS_PASSKEYS` (another program in the place of that one) in a development run, which is refused on any bus but a private test one.

## The process

Not dumpable, so without a core file (once the desktop portal has seen it, before anything is read from the Vault: `main.cpp` says why); the debug output of the two D-Bus libraries off. The class is in the list of windows that captures and screen sharing leave black
(`shell/services/protected-classes.txt`). A password is asked for one at a time, only when it serves, and what the app holds of it is overwritten after. What Qt and QML copy on the way to the screen or the clipboard is freed, not overwritten.

## Non-goals

A server or an account, the passkeys between devices, the one-time codes between devices, codes that count their uses (HOTP), notes and cards, filling in other browsers, sharing with somebody, a check against leaks.

## Tests

`tests/unit/passwords` (the rules, hostile CSV files, the backend with a pretend Vault and a pretend confirmation, a pretend `grassfield-passkeys`, polkit's answers on a private bus; the one-time codes with the vectors of RFC 6238 and a loop of damaged addresses, a pretend and the real `zbarimg`; the format with files made by hand, hostile ones and a loop of damaged ones; two devices over one file), `tests/integration/passwords_vault.sh` (the real gnome-keyring, with items made as Sanaga makes them: the key of a code is none of them),
`tests/integration/passwords_kdbx.sh` (files exchanged with KeePassXC and pykeepass, both ways, where they are installed), `tests/ci/passwords_sync_off.py` (the units: off, nothing runs),
`tests/unit/tst_passwords.qml` (the window), `tests/unit/tst_clipboard.qml` and `tests/security/screenshare_rules.sh` (the protected class).
