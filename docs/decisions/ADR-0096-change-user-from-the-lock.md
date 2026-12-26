# ADR-0096: Another person opens their session from a locked computer

Status: Accepted (2026-12-26, by the lead's delegation, to be confirmed by the owner; built, not published yet) · Number: ADR-0082 until 26 December 2026 · Date: 2026-12-25 · Decider: owner (cahier des charges § 6.8 asks for "Changer d'utilisateur" with several accounts;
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
   password. Not stop it, nor start any other. What it gives is a login screen, where each password is asked, and from which nobody can
   switch the computer off while a session is open (6).
3. **`grassfield-switch-user`** (root, no argument, nothing read from who asks) shows a login screen that already waits on another
   console, else gives one of the consoles 7, 8 and 9 to the next person: `grassfield-greetd@7.service`, greetd with the configuration
   the first one runs, on that console and without its autologin. logind starts a text login by itself on 1 to 6, hence 7. A login
   screen that does not come up in 25 s is stopped and the session that asked is shown again. When one of these greetd ends with
   nothing on screen, a person's locked session is shown again (`ExecStopPost`), else a login screen that waits, else a text login. Three things are the
   same as for the first login screen or stricter:
   - Hyprland is asked first whether it loads the login screen's configuration (`grassfield-greetd-start verify`); refused, nothing
     starts. The login screen itself (`greeter`) asks again when Hyprland, its configuration or a package has changed since the last
     answer: greetd shows it again after each session without a new start.
   - Until the login screen has the console, the console writes back nothing of what is typed on it (`quiet-console`: no echo, an empty
     screen, what was typed thrown away). The login screen and `login-session` do the same as their first act, on every console.
   - The unit is tied to no other (`PartOf`, `Requires`): greetd.service ends each time its login screen does, and starts again; the
     person at work on another console sees nothing of it.
4. **Coming back.** The person who locked their session comes back through any login screen: `login-session` finds the graphical
   session they left on this seat and puts it on screen instead of starting a second one beside it. It is locked, and asks for
   their password.
5. **Nobody is taken away from their session.** greetd shows its login screen again as soon as a session ends, and switches to it. The
   greetd of consoles 7 to 9 are told not to switch (`switch = false`): their login screen waits in the background, and the next
   "Change User" puts it on screen. The first greetd keeps Omarchy's setting, so on its console
   `login-session` stays until the session it went back to ends.

6. **Nobody ends somebody else's session from a login screen.** While a session is open on this computer, the login screen has no
   Restart and no Shut Down; its foot says why ("A session is open: the computer cannot be shut down from here."). logind decides:
   `49-grassfield-login-screen.rules` refuses the greeter the `-multiple-sessions` form of reboot, power-off and halt, and the login
   screen asks logind (`CanPowerOff`) at its start and each time a session opens or ends. While it runs, the login screen holds
   logind's `handle-power-key` and `handle-reboot-key`, so that neither key does what the buttons may not. With no session open, the
   two buttons are there as before. A person who has logged in can still restart: they have said who they are, and logind allows it.
   Holding the power button for seconds, the plug, or Ctrl+Alt+Del on a text console are the computer's own and stay as they are.
7. **A session that is not on the screen is locked.** logind says when a session leaves the screen (its `Active` property), whatever
   the way: Ctrl+Alt+F2, a login screen, the end or the start of another session. The security process then locks at once, and reads
   the property once each time it begins to listen, for a change it did not hear. What puts a session on the screen, `login-session`
   and `grassfield-switch-user`, locks it first and waits until its lock holds. The lock never opens by itself when the person is back, nor
   by a finger while they are away: the reader is the session's on the screen.

## What stays true

- The first session is never unlocked, ended or paused by any of this. The lock is Hyprland's session lock on its own console; what is
  on screen changes, not the lock.
- Everything fails to the locked session: no rule, no unit, no greetd, a login screen that dies.
- The password is typed twice by a person who comes back through the login screen (greetd's, then the lock's). Skipping the second one
  would mean a way to open a lock from outside it. Not done.

## Consequences

- Each open session uses its memory and its battery. The computer sleeps for everyone, from the login screen too: sleep ends nothing.
  logind allows it to the session on the screen (`suspend-multiple-sessions`) and refuses it to the others, so the timer of a session
  nobody looks at does not put the computer to sleep under somebody else.
- Going to a text console and back asks for the password, also with one account.
- A display that only the first session knew how to arrange is arranged by the second person's own settings, as at any login.
- Four people at most have a session at once (the first console and three more); then the lock says that the login screen could not be
  opened.
- Upgrades: the greetd of a console keeps the configuration it started with until its login screen or the computer ends.
- A computer whose Hyprland refuses the login screen's configuration, or that went back to Omarchy's login screen in this boot, offers
  no Change User, or says that the login screen could not be opened: the lock is the only way, as before.
- Tests: `tests/shell/switch_user.sh` (the script, its fail-safe paths, the units, the rules, the way back, `quiet_console.py`),
  `tests/shell/greetd_start.sh` (what Hyprland is asked, and when), `tests/ci/greeter_ui.py` and `tst_greeterlogic.qml` (when Restart
  and Shut Down are there), `tests/security/logind_session.sh` (the lock of a session that leaves the screen), `tst_lockmachine.qml`
  (who counts as a person), `tst_lockbackdrop.qml` (what the lock's view may call).
