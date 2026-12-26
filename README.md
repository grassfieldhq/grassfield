# Grassfield

A calm, complete desktop for [Omarchy](https://omarchy.org), in English and French. It installs beside Omarchy, not over it: nothing of
Omarchy is changed, you choose which of the two starts, and you can go back or remove it at any time.

**Status: beta.** Version 1.0.0 is not out; the release candidates are published on the beta channel.

## What it is

- **A desktop session**: a menu bar with the menus of the app in front, a Dock on each display, the Overview with desktops you can
  name, Search, Quick Settings, the Feed (your notifications), a lock screen and a login screen.
- **Its own apps**: Files, Settings, Viewer (pictures, PDF, sound, video), Capture, Memos, Activity and the Store. Two sister projects
  come with it: the browser Sanaga and Grassfield Notes.
- **Windows you place as you like**, or in halves, quarters and groups, with the keyboard, the mouse or the trackpad.
- **Yours to adjust**: light, dark or by the time of day; three levels of the Mist, its translucent material; text size, more contrast, less
  motion, less transparency, a screen reader.

The habits are familiar; the forms are Grassfield's own. The rules of the design are in
[`docs/cahier-des-charges.md`](docs/cahier-des-charges.md) (French) and [`docs/design-system.md`](docs/design-system.md).

## Install

You need **Omarchy 4.6 or newer** (Arch Linux, x86_64), about 4 GB free and an administrator account. In a terminal of Omarchy, as
yourself (not with `sudo`):

```bash
curl -fsSL https://packages.grassfield.site/install/grassfield-install.sh | bash
```

The script checks the computer, shows what it will change and asks before it does anything. To read it or check it first, to know what
the signing key is, and for every step: [`docs/install.md`](docs/install.md) (English and French). Updates then come in Settings ›
General › Updates.

**Something goes wrong?** [`docs/install.md`](docs/install.md#if-something-goes-wrong) says what to type when the screen stays locked,
stays black, or when windows lose their title bars.

## Go back, uninstall

To start Omarchy at the next login: Settings › General › At the Next Login, or `grassfield-login set omarchy`, then log out.
To remove Grassfield (your files stay; its settings stay too, and the script says how to delete them):

```bash
curl -fsSL https://packages.grassfield.site/install/grassfield-install.sh | bash -s -- --uninstall
```

## Known limits

- It is a beta, tried on few computers. The script takes a snapshot first when Omarchy's snapshots are set up.
- It needs Omarchy: there is no version for another distribution, and no installer of its own yet (Grassfield OS comes later).
- English and French only; no language written from right to left.
- The windows' title bars, the fold into the Dock and Plateaus come from an extension built for one version of Hyprland. After an update
  of Hyprland, a notice offers to build it again (Settings › Windows can do it by itself); until then windows have no title bar and
  Super+W closes one.
- Apps that draw their own title bar (Chrome, some GTK apps) keep their own look there, without the layout menu.
- The legal review of the visual identity comes before the public 1.0. Grassfield uses no Apple asset, and is affiliated neither with
  Apple, nor with Arch Linux, nor with Omarchy.

The limits of each part are at the end of its page in [`docs/specs/`](docs/specs/).

## Help

- A question, an idea: [Discussions](https://github.com/grassfieldhq/grassfield/discussions). In the session: the Grassfield menu › Help.
- Something does not work: [report it](https://github.com/grassfieldhq/grassfield/issues/new/choose), with the file that Settings ›
  General › About › Create Diagnostic Report… writes.
- A security problem: never in public; [`SECURITY.md`](SECURITY.md) says how.

## Take part

[`CONTRIBUTING.md`](CONTRIBUTING.md) explains how to build Grassfield, try a change in a nested session (never in your own), and which
checks to run; [`CLAUDE.md`](CLAUDE.md) holds the working rules for people and agents. One page per part is in
[`docs/specs/`](docs/specs/), the reasons for the choices in [`docs/decisions/`](docs/decisions/). Please read the
[Code of Conduct](CODE_OF_CONDUCT.md).

## Licence

Grassfield's code is under the MIT licence ([`LICENSE`](LICENSE)). Icons, wallpapers and sounds: [`branding/LICENSES.md`](branding/LICENSES.md).
What comes from other projects, with its licence: [`THIRD_PARTY.md`](THIRD_PARTY.md).
