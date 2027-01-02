# The graphical bench

`scripts/gates/vm-bench.sh` (`just vm-bench`): a QEMU machine whose disk is an Omarchy machine of the stable channel with this tree's
Grassfield installed by pacman, and a first user whom greetd logs in as Omarchy sets it up. It is the place to crash, freeze and fill a real
session: the real Hyprland of Omarchy, the real extension loaded in it, the real shell and security process under systemd, the real login
screen. It needs no graphics card, no display and no KVM, so it runs where the nested session cannot (a container, a CI runner, an agent's
machine). Written for the stability audit of 30 December 2026 (`stability-audit-2026-12-30.md`).

It is **not** a session of yours: nothing of the host is shared with the machine but one forwarded port on the loopback (SSH, 2222), and the
disk is built in one throwaway container through `tests/integration/container.sh` (ADR-0057). The nested session (`just nested-up`) stays the
quick tool for a visible change; the bench is for what would end a session.

## Use

```sh
just vm-bench build                 # the disk, about an hour and 35 GB free: .dev/vm-bench/
just vm-bench up --fresh            # boot; the last run's changes are forgotten
just vm-bench wait                  # until grassfield-shell.service is active
just vm-bench shot desktop          # .dev/vm-bench/shots/desktop.png
just vm-bench key meta_l+ret        # Super+Return; QEMU's key names
just vm-bench type 'echo hello'
just vm-bench click 742 426         # a pixel of the 1366 x 768 screen
just vm-bench session 'hyprctl plugin list; systemctl --user is-active grassfield-shell'
just vm-bench ssh 'coredumpctl list; journalctl -b -p warning'
just vm-bench down
```

On the host: `qemu-system-x86_64`, `qemu-img`, `sshpass`, an OpenSSH client, python3, and a container engine for `build` only. Behind a proxy
that re-signs TLS, put its CA bundle under `.dev/` and name it in `GRASSFIELD_TEST_CA`, as for the other container gates. `build --photos
placeholder` draws the wallpaper photographs instead of downloading them (Wikimedia Commons refuses some networks).

The packages are built from `HEAD`: commit, then build. A changed script, unit or configuration file can also be copied into the
running machine (`scp -P 2222`); the extension and the apps need a build. A changed QML or JavaScript file of the shell must go through the
two steps of the package first, or the shell does not load: `scripts/dev/migrate-qs-imports.py` on a copy of the tree, then
`packaging/arch/compile-qml.sh` for its compiled form beside it; then `systemctl --user restart grassfield-shell` in `session`.

## What it is not

- **Not real hardware.** Mesa's software renderer draws everything, and Grassfield lowers its own effects on it. Without KVM the processor is
  emulated: minutes to the desktop, half a minute for an app to open. No timing from the bench says anything about gates P1 to P5 or about
  the click gate. No battery, lid, suspend, second display, sound card, Bluetooth, or graphics driver reset.
- **Not Omarchy's installer.** Arch's `linux` kernel; Omarchy's `omarchy` package and base package list (without four large applications and one font); the user,
  the login screen and the lock set up by `omarchy-system-login --autologin` and `omarchy-apply-lock`; Omarchy's default configuration copied
  to the user's folder. The first-run steps of Omarchy's installer did not run.
- **Not the published packages.** `grassfield-keyring`, `grassfield-sanaga` and `grassfield-notes` come from the `[grassfield]` repository:
  they are assumed, not installed, so the Dock's first two tiles and Software Update's catalog are not there.
- **A frame can take seconds without KVM.** Qt takes a window for hidden when a frame is late and draws it again, so everything would
  redraw for ever (`docs/specs/compositor.md`, "A slow frame must not feed itself"): the image gives Qt a minute then, in
  `/etc/environment`. `top` in `session` must show the compositor near 0 % once nothing moves; if it does not, no run means anything.
- **Emulation has its own faults.** With a processor model that offers AVX2, QEMU's emulation faults inside Mesa's compiled code and every
  compositor dies at its first frame; the script chooses a model without it. A crash whose stack ends in `libgallium` with no symbol is the
  bench's, not Grassfield's.

## The repository's own session in the machine

The scripts of `tests/compositor/`, `tests/security/` and `tests/visual/` that ask for the nested session (`just nested-up`) run here too. There is nothing
to nest in: the repository's session takes a console itself.

1. Put the tree and its builds in the machine, the plugin built for the machine's Hyprland, at the path the apps were built in (a link is enough: it is
   written in them).
2. Stop the login screen, then start `scripts/dev/nested-up.sh` as the user, logged in on a console (`systemd-run -p PAMName=login -p TTYPath=/dev/tty3 …`),
   with `HYPRLAND_INSTANCE_SIGNATURE=none`, `WAYLAND_DISPLAY=none` and no `.dev/main.instance`.
3. Turn the machine's own display off, so that only GF-REF is drawn:
   `scripts/nestctl eval 'hl.monitor({ output = "Virtual-1", disabled = true })'`.
4. Run a script from outside that session, and start the session again after one that leaves it locked.

Their waits are made for a computer that draws. Here they need more: `READY_SECONDS=240`, `TC_POINTER_SECONDS=300` (`top_clamp.sh`), `SHEETS_CALL_SECONDS=60`
(`sheets_process.sh`), `LP_SLOW=8` (`lock_privacy.sh`), `RL_SETTLE_SECONDS=5` (`reload_locked.sh`), `LKR_LEAD_MS=6000` (`lock_keyboard_replaced.sh`), `VS_MUST=90` (the captures). What a script says of a
duration or of a processor's load means nothing here.
`lock_keyboard_replaced.sh` needs a session without a keyboard: a udev rule that sets `LIBINPUT_IGNORE_DEVICE=1` on the machine's own, before the session
starts.

## The runs of the stability audit

Wait for `just vm-bench wait` first, and between two runs for the shell to be back (`session 'systemctl --user is-active grassfield-shell'`).
`S` stands for `just vm-bench session`, `R` for `just vm-bench ssh`. Take a capture after each (`just vm-bench shot NAME`).

| Run | Commands | Passes when |
|---|---|---|
| 3. The shell crashes | `S 'kill -SEGV $(systemctl --user show grassfield-shell -p MainPID --value)'` | the journal says "failure 1 of 3"; the open windows stay; menu bar and Dock are back |
| 4. A crash loop | the same, three times within a minute | the safe mode notice is on the screen; `click` on Try Again brings the shell back |
| 5. The shell hangs | `S 'kill -STOP $(systemctl --user show grassfield-shell -p MainPID --value)'` | within 130 s the probe logs "no beat" and the shell is back |
| 6. A hang before the first beat | `S 'systemctl --user restart grassfield-shell; sleep 1; kill -STOP $(systemctl --user show grassfield-shell -p MainPID --value)'` | the shell is back within three minutes |
| 7, 8. The security process crashes | `S 'kill -SEGV $(systemctl --user show grassfield-security -p MainPID --value)'`, unlocked, then locked (leave the machine idle, or the lock key) | restarted; locked: the windows never show, the lock screen returns, `type gf` and `key ret` open it |
| 10. A tray item with a wrong answer | a status notifier item whose `Properties.GetAll` returns `a{ss}` (python-dbus is in the machine) | `grassfield-menu-bridge` keeps its pid |
| 11. A FIFO where the bridge reads | `mkfifo /tmp/f`; `bwrap --ro-bind /usr /usr --symlink usr/lib /lib --symlink usr/lib /lib64 --symlink usr/bin /bin --ro-bind /etc /etc --proc /proc --dev /dev --bind /run/user/1000 /run/user/1000 --bind /tmp/f /.flatpak-info busctl --user call org.grassfield.Ongoing1 /org/grassfield/Ongoing1 org.grassfield.Ongoing1 Publish 'sa{sv}' x 0 &` then `busctl --user call … Version` | `Version` answers |
| 12. The runtime folder is full | `S 'dd if=/dev/zero of=$XDG_RUNTIME_DIR/fill bs=1M'`, wait 150 s, remove the file | the shell keeps its pid, and the screen says there is no room |
| 13. Notifications | `S 'for i in $(seq 300); do notify-send "n $i" "$(head -c 6000 /dev/urandom \| base64 -w0)"; done'` | no restart of the shell |
| 14. The compositor crashes | `R 'kill -SEGV $(pgrep -x Hyprland)'`, then `type gf`, `key ret` at the login screen | the login screen returns; the next session says what happened |
| 15. An error in the configuration | `R` puts `error("x")` on the first line of `/usr/share/grassfield/hypr/grassfield/core.lua`, `R 'loginctl terminate-user gf'`, log in | a session one can use, and the error said in Grassfield's words |
| 16. Neither process can start | `R 'chmod 000 /usr/share/grassfield/shell/shell.qml /usr/share/grassfield/shell/security.qml; loginctl terminate-user gf'`, log in | the screen says what is wrong and offers a way out |
| 17. A frozen app started again | `S 'kill -STOP $(pgrep -x grassfield-term); time grassfield-terminal'` | an answer within a few seconds, on the screen |
| 18. No memory left | `S 'systemd-run --user --scope python3 -c "a=[]\nwhile True: a.append(bytearray(64<<20))"'` (touch the pages) | only that program dies |

After a run that changes a system file, `just vm-bench down` and `just vm-bench up --fresh`.
