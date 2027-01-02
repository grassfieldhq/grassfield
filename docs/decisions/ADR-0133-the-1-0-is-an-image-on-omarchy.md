# ADR-0133: The 1.0 is an image, Grassfield OS, built on Omarchy

Status: Accepted (decided by the owner on 2027-01-02, Q-201 and Q-202); the points marked *to confirm* are the lead's, by delegation · Date: 2027-01-02 · Decider: owner · Supersedes: Q-161 (the 1.0 is Grassfield Desktop on
Omarchy) · Amends: ADR-0045 OC-15 (the reset and the first-run assistant now have their lot), ADR-0046 (the removable list, D-4) · Related: Q-162, Q-163, ADR-0033 (updates), ADR-0043 (install script), ADR-0055 (Sanaga and Notes),
ADR-0071 (greetd), ADR-0109 (legal position), `docs/legal/licenses-audit.md` § 6, `docs/release/image-plan.md`

Security review: wanted (R12) for the installer, the first start, the signing of the image, and every change to the login, to the update helper and to the Store helper this lot asks for. Nothing in the product changes with this document.

## Context

Until now a person had to install Omarchy, then run our script in a terminal. That suits testers, not the general public the 1.0 is for. The owner decided that the 1.0 is an image of our own, and that it stays built on Omarchy: independence
is not part of it.

What was read on 2027-01-02, in Omarchy 4.6.3, in `omacom/omarchy-iso` (commit 6ee21e6) and in the public package database. No image was built and nothing was started.

- **The builder exists.** `omacom/omarchy-iso` (MIT) makes the image and its installer: an offline package mirror, an encrypted Btrfs disk, installation in the free space beside Windows, 40 languages of which French, a live trial, a check of
  the medium before the disk is touched. Its tests install the image in virtual machines, then try a reset, a snapshot, Secure Boot, a damaged medium and an upgrade.
- **The list of packages is a file.** The builder copies `install/omarchy-base.packages` into the image (`builder/build-iso.sh`). The package `omarchy` depends on Hyprland, Quickshell, greetd, Sway and a few tools, and on none of the
  applications we do not want. Removing them breaks no dependency.
- **Omarchy is not a detail we can drop now.** Our tree names 113 of its commands, comments and tests included: the lock, the login, updates, themes, power, snapshots, hardware.
- **It shows.** 133 of our sentences say "Omarchy". A person who installed Grassfield OS has never heard of it.
- **It comes back.** Omarchy's updates run migrations, and some install applications (Monologue, Hype, Signed, Fantasi, Flowtunes) unless `~/.local/state/omarchy/preinstalls-removed` exists; one installs Omaview in any case. Our own list of migrations allows all six.
- **Part of its list is not free software**: Google Chrome, Obsidian and Superwhisper, besides firmware and drivers. On a person's Omarchy it is Omarchy that distributes them; on our image it would be us.
- **Size**: Omarchy's own image for x86_64 weighs 6.45 GB.

## Decision

- **D-1 One product for the public: the image.** It is called Grassfield OS and installs Grassfield Desktop on Omarchy's packages. About says it in plain text: "Grassfield OS, based on Omarchy and Arch Linux". x86_64 only.
- **D-2 Omarchy stays underneath, whole and unmodified.** Its packages come from its repositories, its commands keep their names, its security fixes reach the computer by Software Update as today. We patch none of them. Independence keeps the rule of
  Q-162: a cost study first, after the 1.0.
- **D-3 A fork of the builder, with few changes.** A repository of its own, `grassfieldhq/grassfield-iso`, a fork on GitHub whose upstream is merged, never rebased. What is ours stays in a few places: the signed `[grassfield]` repository and its key,
  our list of packages, the installer's names and colours, the steps our install script does after the packages. The MIT notice stays. What serves everyone is proposed upstream.
- **D-4 What belongs to the image is one package**, `grassfield-os`, in the signed channel. It holds the mark that says "this is our image", the system's name (`/usr/lib/os-release` keeps `ID_LIKE=arch`), and what changes when that mark is there:
  - the Omarchy session is not offered: not at the login, not in Settings, and "Match the appearance" with it has no row;
  - Omarchy's migrations do not bring back an application we left out;
  - the Store knows the applications of the image, and lets a person remove each of them (its list is wrong today: three defects, in the plan).
  Without the package, Grassfield on a person's own Omarchy behaves as today.
- **D-5 The Omarchy session is a rescue, not a choice** *(to confirm)*. Its files come with the package, and `grassfield-login` already goes to it when Grassfield fails several times in a row. That stays: a plain session is better than no login. It
  says what happened and how to come back.
- **D-6 The words.** Every visible sentence that says "Omarchy" is read again. On the image it speaks of Grassfield or of the system; credits and licences keep the name.
- **D-7 The applications** (Q-202): none twice, none that serves a few. The list and its reasons are in the plan. Nothing in it that we may not redistribute: an application whose licence is not clear is left out, and the Store may offer it.
- **D-8 The first start.** The installer asks for the language, the keyboard, the account and the disk. Grassfield's assistant (cahier § 6.10) opens in the first session and asks for none of them again. It has an ADR of its own before its code.
- **D-9 The proofs are made on the image.** Steps 12 to 18 of the plan of the 1.0 run on a computer installed with it, except what does not depend on it: D1b, the `grassland` trial.
- **D-10 Grassfield on an existing Omarchy stays possible, for testers** *(to confirm)*. Same packages, same script, no promise of the 1.0 attached to it. It is how development and the beta go on, and removing it would strand the people who have it.

## Considered

- **The 1.0 on Omarchy first, the image after** (Q-161). Sooner, but the public 1.0 would begin with installing another system and a command in a terminal, and the proofs would be made twice.
- **An image independent of Omarchy.** The owner refused it for the 1.0. It means writing again what the 113 names cover, most of it in the parts where a mistake costs the most.
- **Another installer** (Calamares, archinstall with our own profile) on a plain Arch. Possible, and a second base to maintain next to the one our packages are built against; the tests of Omarchy's builder would be lost.
- **Omarchy's image unchanged, with our script started at the end.** The least work, and the wrong product: its names, its applications, its session.

## Consequences

- **The 1.0 comes later.** An installer, a first start, licences and real computers are added to proofs that are still missing. Nothing measured allows a date yet; the first step of the plan gives the facts to make one.
- **A new kind of fault.** An installer can erase a person's files. It never goes to the public without the trials of the plan on real computers, and its security review.
- **We become a distributor.** Sources, notices and the right to redistribute each package are ours to answer for (`docs/legal/licenses-audit.md` § 6).
- **We depend on servers that are not ours.** Every installed computer fetches from `mirror.omarchy.org` and `pkgs.omarchy.org`. Omarchy's maintainers are asked before the public image; if they refuse, we need a mirror of our own.
- **Limits known at the start**, which the download page says: Secure Boot is turned off to install; beside Windows, the free space must be made in Windows first, and a BitLocker partition asks for more steps; the installer has no screen reader that we
  found (not tried).
- `PRIVACY.md` and `PRIVACY.fr.md` say what the image contacts, in the pull request that builds it.
