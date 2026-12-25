# ADR-0082: Another person opens their session from a locked computer

Status: Proposed · Date: 2026-12-25 · Decider: owner (cahier des charges § 6.8 asks for "Changer d'utilisateur" with several accounts;
the audit of 24 December, A11-44), design by the shared components lot · Related: ADR-0010 (the lock), ADR-0041 (the security process),
ADR-0071 (the login screen on greetd; owner decision Q-31, its account picker) · R12: the lock, a system unit, a polkit rule and a script
run as root; an independent security review reads all of it

## Context

With several accounts (Settings > Users makes them), a person who found the computer locked by another one could only wait, or force the
power off and lose that person's work. The lock said nothing and offered nothing.

greetd has no "switch user" call. It has one console per process: a second greetd beside the first shows a second login screen, and
logind keeps each session on its own console. Checked on Omarchy 4.6.3 (greetd 0.10.3, Hyprland 0.57.2): the login screen came on
another console while the first session stayed on tty1, and a second person logged in there and worked.

## Decision

1. **The lock offers "Change User"** at its foot when `/etc/passwd` holds two people or more (the login screen's rule) and greetd runs
   Grassfield's login screen in this boot. `LockSwitchUser.qml` starts one fixed unit, `grassfield-switch-user.service`, with
   `systemctl --no-ask-password`. Nothing else of the lock changes: no state, no PAM, no release. A request that fails says so under the
   field ("The login screen for another person could not be opened. This session stays locked.").
2. **`49-grassfield-switch-user.rules`** lets a person in an active session of this computer's own seat start that unit, without a
   password. Not stop it, nor start any other. It gives nothing that Ctrl+Alt+F2 does not: a login screen, where each password is asked.
3. **`grassfield-switch-user`** (root, no argument, nothing read from who asks) shows a login screen that already waits on another
   console, else gives one of the consoles 7, 8 and 9 to the next person: `grassfield-greetd@7.service`, greetd with the configuration
   the first one runs, on that console and without its autologin. logind starts a text login by itself on 1 to 6, hence 7. A login
   screen that does not come up in 25 s is stopped and the session that asked is shown again. When one of these greetd ends with
   nothing on screen, a person's session is shown again (`ExecStopPost`), never an empty console.
4. **Coming back.** The person who locked their session comes back through any login screen: `login-session` finds the graphical
   session they left on this seat and puts it on screen instead of starting a second one beside it. It is still locked, and asks for
   their password.
5. **Nobody is taken away from their session.** greetd shows its login screen again as soon as a session ends, and switches to it. The
   greetd of consoles 7 to 9 are told not to switch (`switch = false`): they wait, with nothing running, until their console is on
   screen again, and the next "Change User" uses them again. The first greetd keeps Omarchy's setting, so on its console
   `login-session` stays until the session it went back to ends.

## What stays true

- The first session is never unlocked, ended or paused by any of this. The lock is Hyprland's session lock on its own console; what is
  on screen changes, not the lock.
- Everything fails to the locked session: no rule, no unit, no greetd, a login screen that dies.
- The password is typed twice by a person who comes back through the login screen (greetd's, then the lock's). Skipping the second one
  would mean a way to open a lock from outside it. Not done.

## Consequences

- Each open session uses its memory and its battery. The computer still sleeps, restarts and shuts down for everyone: an automatic
  sleep with another session open is refused by logind without a password (`suspend-multiple-sessions`) and the computer stays awake.
- A display that only the first session knew how to arrange is arranged by the second person's own settings, as at any login.
- Four people at most have a session at once (the first console and three more); then the lock says that the login screen could not be
  opened.
- Upgrades: the greetd of a console keeps the configuration it started with until it ends; they end with greetd.service (`PartOf`).
- Tests: `tests/shell/switch_user.sh` (the script, its fail-safe paths, the units, the rule, the way back), `tst_lockmachine.qml`
  (who counts as a person), `tst_lockbackdrop.qml` (what the lock's view may call).
