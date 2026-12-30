# ADR-0113: An Android app of Grassfield's own, made from KDE Connect's

Status: Accepted (owner, 2026-12-30, Q-174: an app of ours, before the 1.0, in Grassfield's colours); its upkeep and its publication are still open; step 1 is built, not yet tried on a phone · Date: 2026-12-30 ·
Decider: owner (the app, when, the colours); the lead, by delegation, for the way · Amends: ADR-0103 (D1, the app on the phone; "A phone is added from a guide", where an app of ours was "weighed and
not decided"), Q-139 · Keeps: Q-131 (no network protocol of our own) · Related: ADR-0110, ADR-0111, ADR-0109, cahier des charges § 6.16, Q-155, Q-163, Q-172, R-6.16.12 · Spec, as each step
is built: `docs/specs/connect.md`

**Security-sensitive (R12).** The app reads a phone's notifications, messages, contacts and files. Each step below needs the dedicated security review before it ships.

## Context

On the computer nobody sees KDE Connect: Grassfield draws everything and decides every permission (ADR-0103). On the phone they do: another name, another look, other words, and
no function that KDE Connect does not have. The owner asked on 2026-12-30 whether its phone app could be forked, "so that everything is uniform and works as we want, and very far".
Q-139 left that question open until real phones have been tried. They have not been yet (`docs/release/feuille-des-preuves.md`, D17 to D26).

### What was measured (2026-12-30)

Read in KDE's repositories: Android 1.37.8 (`68aa8b7c`), the desktop 26.12.0, iOS 0.6.1. No phone was used. The app was built after the decision ("Step 1", below).

- **Size.** 37,514 lines of Kotlin and Java, 3,265 of them tests: 18,134 in the plugins (notifications, SMS, files, media…), 6,365 in the general interface, 2,784 for the network and
  Bluetooth, 3,969 of helpers. The interface is half moved to Compose: 25 files use it, 33 XML layouts remain.
- **Pace.** 664 commits on its main branch in twelve months, translations apart; 496 commits are one person's. 19 versions tagged between 2026-02-03 and 2026-12-22.
- **What a fork costs at each update**, by merging KDE's later versions into a simulated fork with git:

| The fork | KDE's versions caught up | Files in conflict | Of these, not translations |
|---|---|---|---|
| Its internal package is renamed too | 1.35.13 to 1.37.8 (4.5 months) | 94 | 59 |
| Every file of the general interface is rewritten in place | the same | 75 | 40 |
| Only the name and the colours, in KDE's own files | the same | 37 | 2 |
| **Ours in files of our own** (an Android build variant), and one block in `build.gradle.kts` | 1.35.1 to 1.37.8 (10.5 months) | **0** | 0 |
| The same, with the five edits of point 3 in KDE's files | the same | 4 (`ThemeUtil.kt`, `SharePlugin`, `CompositeReceiveFileJob`, `NotificationsPlugin`) | 4 |

  The last two were also tried from 1.35.13, 1.37.0 and 1.37.3: none without the edits; with them three files, then one (`ThemeUtil.kt`) for the last two. KDE had rewritten the others from Java to Kotlin in between. This counts what git cannot merge, no more. A merge without a conflict can still fail to build or behave otherwise.

- **What a late fork risks.** KDE announced CVE-2025-66270 on 2025-11-28, rated critical: another device could pass for a paired one. Zorin Connect is made from the same app. On F-Droid its version 1.33.4, whose
  number is in the vulnerable range, was followed by 1.35.13 on 2026-08-27, nine months later. That its numbers follow KDE's is deduced; its other channels were not looked at.

### What a phone app of ours can change, and what it cannot

| Wanted | With a fork | Why |
|---|---|---|
| Grassfield's name, look and words | yes | |
| Finding the computer by the QR code of Add Phone… | yes | the app already connects to an address it is given |
| No code to compare | not with the app alone | point 5 below |
| Calm on both sides; "the page opened" | yes | nothing of it in KDE's app today |
| The phone as a camera or a scanner (Q-172) | possible, to be decided alone | video needs a way of its own through the network |
| Reading Android's clipboard in the background | no | Android 10 and later refuse it to an app that is not in front. KDE's app has a way round, for who lets it read the phone's logs |
| More on an iPhone | no | iOS keeps such an app silent in the background, and gives it no notification, call or message |

## Ways looked at

| Way | Why not, or why |
|---|---|
| Keep KDE's app | Nothing to maintain, and the best security. The phone keeps another product's name, look and limits. **It stays the way out** (point 7) |
| A small app of ours beside KDE's | Two apps to install and two to allow, for one use |
| An app written from nothing | The network, the encryption, SMS and files again, all to be reviewed, before the first gain |
| A fork that renames and rewrites in place | 75 to 94 files in conflict after 4.5 months: it would fall behind, and with it its security |
| **A fork whose own part is a build variant** | KDE's files stay as they are but for a few lines; what is ours is added beside them. **Chosen** |
| A fork of the iPhone's app | KDE's has eight functions, none for notifications, calls or messages, which Connect is made to receive over Bluetooth without an app (ADR-0103 C5, C7). Little more than our name would be gained |
| A fork of the computer's engine | Nothing would be seen of it. Its defects are worked around, and KDE has begun to mend them: `fusermount3` and the buttons of notifications are in its main branch |

## Decision

1. **One app, for Android, "Grassfield Connect"**, made from KDE Connect's and compatible with it both ways: it speaks the same protocol, works with any computer that has KDE Connect, and a phone with KDE's app keeps
   working with Grassfield. No protocol of ours (Q-131), no account, no server (R-6.16.1).
2. **A repository of its own**, under the GPL as KDE's code is. This one stays MIT: nothing of the app is copied or linked here. KDE's authors, licence and history are kept, and the app's About says what it is made from. KDE's name
   and logo are not the app's.
3. **What is ours stays in our files**: the variant's name, icon, colours, texts, screens and plugins. KDE's internal package name is kept. A change to one of KDE's files is an exception, listed in the repository with its reason; the list is read at each
   update. Five are known, besides the variant's block in `build.gradle.kts`: `KdeTheme.kt` and `ThemeUtil.kt`, which take the phone's colours (point 4), `SharePlugin.kt` (point 6), and two where KDE's identifier is written in the code: `CompositeReceiveFileJob.kt` (under ours, opening a received file would stop the app) and `NotificationsPlugin.kt` (the app would send its own notifications to the computer). A continuous build merges each new version of KDE, builds it and runs KDE's tests and ours.
4. **What is replaced, and what is kept.** The colours are Grassfield's on every screen, KDE's included, in light and in dark: never those that Android takes from the wallpaper (owner). Home, pairing, permissions and settings are ours. The network, the encryption, notifications, SMS and files stay KDE's. The screens of single functions (trackpad, media) follow later or are hidden. Permissions
   that no function kept needs are taken out of the variant: KDE's manifest asks for 38, among them the microphone, the location in the background and the list of installed apps.
5. **Pairing keeps its two confirmations.** The QR code of Add Phone… can carry the computer's address and the fingerprint of its key: the phone finds it and knows that it is the right one. The computer still cannot tell this phone from another that asks at
   the same moment: before pairing, KDE's engine hears nothing but the pairing request and says nothing of what else is in it. So the code is still compared (ADR-0103 D3). Leaving it out needs a proof that comes from the QR code and an engine that hands it on: a decision of its own.
6. **Our functions use the way that exists.** Two Grassfield computers already speak by `grassfield-connect:` addresses inside the engine's "share a link" (ADR-0103 C4), without a second port or a change of the engine. The phone can send them as it is; to
   receive them without showing them as a page, `SharePlugin.kt` needs one small edit. The app says that it is Grassfield's by a word of its own, not the computers', which opens functions a phone does not have. The way's limits stay: only while the
   session is unlocked and files are allowed.
7. **Its upkeep is a promise, or there is no app** (proposed; the owner has still to say who holds it). A version of KDE's that mends a security defect is published here within three days, any other within two weeks. If that is missed twice, or nobody can hold it any more, the app says so and leads back to KDE Connect, which works with Grassfield unchanged.
8. **No fork of the iPhone's app.** To be looked at again if Apple's Accessory Notifications (ADR-0103 C7) is offered outside of the European Union, and to more than one accessory at a time.

## Steps

Each is accepted, built and reviewed alone; each is useful if the next one never comes.

| Step | Content | Done when |
|---|---|---|
| 0 | Real phones are tried with KDE's app (D17 to D26), and what is missing is written down | the list exists; this ADR is read again with it |
| 1 | The variant builds unchanged but for its name, and the next version of KDE merges into it | the app is built by the repository itself, installed on a phone, and paired with Grassfield |
| 2 | Name, icon, colours, French complete, our four screens; a chapter "On a phone" in `docs/design-system.md`, which has none | light, dark, French and large text looked at on a phone; TalkBack names every control; R12 done |
| 3 | The QR code finds the computer; Add Phone… leads to our app, and to KDE's as well | a person who knows neither name pairs a phone without help (R-6.16.8) |
| 4 | Published | see "Publishing" |
| 5 | Our functions, one at a time, Calm first | each with its rule in the cahier and its line in `docs/specs/connect.md` |

**Step 1, on 2026-12-30.** Built in a container from KDE's 1.37.6, then 1.37.8 merged: no conflict. The identifier is `org.grassfield.connect`, as the desktop's `org.grassfield.*`; it cannot change once the app is published. KDE's own app was
built beside it, as a witness: the same screens, services and permissions, and KDE's 143 tests pass on both. The name is ours in every language: KDE's translations each carry their own, so a script writes ours from KDE's strings and fails on a new sentence nobody has
sorted. A plugin placed in our files was found by KDE's list (tried, then removed). **Still missing**: its repository (GitHub refused its creation from the agent's session), the build made there, and a phone.

**When.** Before the public 1.0: the owner made an exception to Q-163, the seventh. Step 0 is already part of the proof of the 1.0. **Applied, to be confirmed**: the app does not hold the 1.0 back. If it is not ready, or its security
review or Google keeps it waiting, the 1.0 ships with KDE's app and Add Phone… as it is today, as Q-82 does for lot 13.

## Publishing

- **Google Play**, from Google's own pages: a personal developer account opened since 13 November 2023 must first run a closed test with 12 people for 14 days without a break. Access to SMS and calls is kept for the phone's own SMS and phone apps; "connected device companion apps" can be given an exception, looked at
  case by case. If it is refused, the app is published there without SMS and calls.
- **Outside of it** (F-Droid, a file to download): from 2027, Google says, Android asks everywhere that the developer be verified, or that the person go through a longer way.
- **The signing key** is the app's identity for good: lost, nobody can update it. It is kept as the packages' key is, and is part of R12.
- **Moving from KDE's app** means pairing again: the new app has another key.

## Consequences

- Exception to Q-163, asked by the owner (Q-174). Work on it is work not done on the proofs of the 1.0 (`docs/release/1.0-plan.md`).
- A second product to keep, with Kotlin and Android's tools, its own builds, tests, captures and phones to try it on. None of it enters this repository.
- `PRIVACY.md` and `PRIVACY.fr.md` get a part for the phone; `THIRD_PARTY.md` and `TRADEMARKS.md` name the app and what it is made from; the design's values are exported for the phone from `tokens.json`, not typed again.
- What we mend in KDE's files can seldom be given back as it is: KDE refuses contributions made mostly by an AI and asks that a person understand and defend each one. A defect is reported to KDE by a person.
- Found on the way: a phone's file server uses the phone's own key (`SimpleSftpServer.kt`), whose certificate the computer has since the pairing. So the check that `sshfs` lacks (ADR-0103 C6, "for the review") is the computer's to make, and does not wait for this app.
- Until step 4, nothing changes here: Connect and its guide go on with KDE's app.

## The owner's answers (2026-12-30)

| Question | Answer |
|---|---|
| An app of ours, or KDE's for good | **An app of ours** |
| After the 1.0, or before | **Before**: an exception to Q-163 |
| The colours | **Grassfield's** |
| Who holds the promise of point 7, and whether three days and two weeks are the right limits | open; to be answered before step 4 |
| Google Play, F-Droid or both, and under whose name the account is opened (Q-152: Grassfield belongs to a person, who gives no postal address; what Google shows of a developer was not checked) | open; to be answered before step 4. Google Play's closed test alone takes 14 days |

## Not verified

- **The app at work**: it was built and tested, never opened. No release build was made (KDE shrinks its code there), and a debug build is signed with the test key that KDE publishes: for our own trials only.
- A phone of any kind; what the shared address does with the app in the background.
- What Google would answer, and what F-Droid would accept.
- The licence question was read, not put to counsel, as the others (Q-155).

## Sources

[KDE Connect for Android](https://invent.kde.org/network/kdeconnect-android/-/tree/v1.37.8) · [for the desktop](https://invent.kde.org/network/kdeconnect-kde/-/tree/v26.12.0), with its `CONTRIBUTING.md` ·
[for iOS](https://invent.kde.org/network/kdeconnect-ios) · [KDE's advisory of 2025-11-28](https://kde.org/info/security/advisory-20251128-1.txt) · [Zorin Connect on F-Droid](https://f-droid.org/en/packages/com.zorinos.zorin_connect/) ·
[Google Play: closed testing](https://support.google.com/googleplay/android-developer/answer/14151465?hl=en) · [SMS and calls](https://support.google.com/googleplay/android-developer/answer/10208820?hl=en) ·
[Android developer verification](https://developer.android.com/developer-verification/guides)
