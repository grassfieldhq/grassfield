#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Spike of ADR-0093: one pretend computer. A private session bus, a headless Wayland compositor (sway: it has the data-control
# protocol the clipboard needs, no GPU) and kdeconnectd, for an unprivileged user of a throwaway machine. README.md says how.
# Never run it on a computer someone works on: it starts kdeconnectd, which listens on the network.
set -euo pipefail
[[ -e /.dockerenv || -e /run/.containerenv ]] || { echo "session.sh: refused: only in a throwaway test machine" >&2; exit 3; }
[[ $(id -u) != 0 ]] || { echo "session.sh: run it as an unprivileged user" >&2; exit 2; }
run=${XDG_RUNTIME_DIR:?}
cat >"$HOME/env.sh" <<X
export XDG_RUNTIME_DIR=$run DBUS_SESSION_BUS_ADDRESS=unix:path=$run/bus WAYLAND_DISPLAY=wayland-1 XDG_SESSION_TYPE=wayland LANG=C.UTF-8
export QT_FORCE_STDERR_LOGGING=1 QT_LOGGING_RULES='kdeconnect.*=true'
K=/modules/kdeconnect
call() { gdbus call --session --dest org.kde.kdeconnect --object-path "\$1" --method "\$2" "\${@:3}"; } # <path> <method> [args]
peer() { kdeconnect-cli -l 2>/dev/null | sed -n "s/^- \$1: \([0-9a-zA-Z_-]*\).*/\1/p"; }               # <name> -> its id
X
# shellcheck disable=SC1091
. "$HOME/env.sh"
dbus-daemon --session --address="$DBUS_SESSION_BUS_ADDRESS" --fork
env -u WAYLAND_DISPLAY WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 setsid sway -c /dev/null >"$HOME/sway.log" 2>&1 &
for _ in {1..50}; do [[ -S $run/wayland-1 ]] && break; sleep 0.1; done
[[ -S $run/wayland-1 ]] || { echo "session.sh: no compositor (see ~/sway.log)" >&2; exit 1; }
setsid dbus-monitor --session "interface=org.freedesktop.Notifications" >"$HOME/notifications.log" 2>&1 &
setsid kdeconnectd >"$HOME/kdeconnectd.log" 2>&1 &
disown -a
