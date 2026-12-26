#!/usr/bin/env bash
# Stay Awake (cahier des charges R-6.14.8, ADR-0079 section 3.4; docs/specs/controlcenter.md "Stay Awake", R12): the real
# StayAwake, SessionState and LockClient (shell/services) offscreen, next to a probe that plays the security process and a stub
# `qs` that records the calls the shell makes to it (tests/shell/stay_awake.d/probe.qml).
#  - while it is on, the only call is the lease `idle inhibit 150`, renewed; `idle inhibit 0` as soon as it ends;
#  - it ends when it is turned off, at its time, at the low battery warning, when the session locks, and when the security
#    process says nothing (fail closed); it cannot be turned on while the session is locked, and an unlock does not bring it back;
#  - a shell that is killed asks for nothing more: the last lease (150 s) runs out by itself;
#  - shell.qml hands it to the lease and to the screen saver, and nothing under shell/security/ knows it.
# The services are a copy with short times (the choices, the renewal) and a battery step the probe sets. No compositor, no bus.
# Plain shell test: PASS/FAIL lines, non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"
unset QT_QPA_PLATFORMTHEME
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/stay-awake.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
verdict() { # <0|1> <what>
  if [[ $1 == 0 ]]; then echo "PASS: $2"; else
    echo "FAIL: $2"
    fail=1
  fi
}

mkdir -p "$tmp/runtime" "$tmp/home" "$tmp/cfg" "$tmp/bin"
chmod 700 "$tmp/runtime"
for entry in shell/*; do
  name=$(basename "$entry")
  [[ $name == shell.qml || $name == security.qml || $name == services ]] || ln -s "$root/$entry" "$tmp/cfg/$name"
done
cp -a shell/services "$tmp/cfg/services"
python3 -I - "$tmp/cfg/services" <<'PY'
import sys
base = sys.argv[1]
for name, old, new in (
    ("StayAwake.qml", "halfHour: Tokens.stayAwakeHalfHourMs", "halfHour: 1500"),
    ("StayAwake.qml", "readonly property int batteryStep: Logic.batteryStep(Battery.present, Battery.source, Battery.level)", "property int batteryStep: 0"),
    ("LockClient.js", "var INHIBIT_RENEW_MS = 60000;", "var INHIBIT_RENEW_MS = 500;"),
):
    text = open(f"{base}/{name}").read()
    if text.count(old) != 1:
        sys.exit(f"{name}: not there exactly once: {old}")
    open(f"{base}/{name}", "w").write(text.replace(old, new))
PY
cp tests/shell/stay_awake.d/probe.qml "$tmp/cfg/shell.qml"
qs=$(command -v qs)
cat >"$tmp/bin/qs" <<EOF
#!/bin/sh
echo "\$*" >>"$tmp/calls"
EOF
chmod +x "$tmp/bin/qs"
: >"$tmp/calls"

env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u DISPLAY -u DBUS_SESSION_BUS_ADDRESS -u GRASSFIELD_SESSION \
  GRASSFIELD_DEV=1 STAY_AWAKE_CALLS="$tmp/calls" HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/runtime" XDG_CACHE_HOME="$tmp/home/.cache" \
  GRASSFIELD_STATE_HOME="$tmp/home/state" GRASSFIELD_CONFIG_HOME="$tmp/home/config" PATH="$tmp/bin:$PATH" \
  QT_QPA_PLATFORM=offscreen QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml" GRASSFIELD_LANG=en \
  timeout 90 "$qs" -p "$tmp/cfg" --no-color >"$tmp/log" 2>&1 || true
out=$(grep -m1 -oE "stay-awake: (PASS|FAIL).*" "$tmp/log" || echo "no verdict ($(grep -E 'ERROR|WARN' "$tmp/log" | head -n 3 | tr '\n' ' '))")
[[ $out == "stay-awake: PASS" ]] && ok=0 || ok=1
verdict "$ok" "Stay Awake: the lease while it is on, and what ends it${out:+ ($out)}"

# The only thing it ever asks of the security process is that lease, never longer than 150 s.
others=$(grep -vE '^ipc -p .*/security\.qml call idle inhibit (0|150)$' "$tmp/calls" || true)
[[ -s $tmp/calls && -z $others ]] && ok=0 || ok=1
verdict "$ok" "Stay Awake asks the security process for nothing but the lease ($(wc -l <"$tmp/calls") calls)${others:+: $others}"

# The wiring the probe repeats, and the other side.
grep -qF 'readonly property bool idleInhibited: MenuBridge.screenSaverInhibited || StayAwake.on' shell/shell.qml &&
  [[ $(grep -cF 'root.idleInhibited' shell/shell.qml) == 2 ]] && ok=0 || ok=1
verdict "$ok" "shell.qml: one value for the lease and for the screen saver"
grep -rqi 'stayawake\|stay awake' shell/security shell/security.qml && ok=1 || ok=0
verdict "$ok" "nothing under shell/security/ knows Stay Awake"
exit "$fail"
