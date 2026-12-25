#!/usr/bin/env bash
# GF-015 / D-2: the login screen leads into Grassfield, Omarchy stays reachable, and a check reports when that stops
# being true. packaging/bin/grassfield-login and grassfield-login-check against a fixture root (no login manager runs, no session).
set -euo pipefail
# grassfield-login-check's test hooks act only in a development process that is not root (ADR-0019); the owner's terminal
# says GRASSFIELD_SESSION=1.
export GRASSFIELD_DEV=1
unset GRASSFIELD_SESSION
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/login.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }
pk=$root/packaging

# A fixture root: the files Omarchy and Grassfield install.
fx=$tmp/root
mkdir -p "$fx/usr/share/wayland-sessions" "$fx/usr/local/share/wayland-sessions" "$fx/usr/lib/grassfield" "$fx/etc/systemd/system"
cp "$pk/wayland-sessions/grassfield.desktop" "$fx/usr/share/wayland-sessions/"
cp "$pk/bin/grassfield-login" "$fx/usr/lib/grassfield/"
cat >"$fx/usr/local/share/wayland-sessions/omarchy.desktop" <<'EOF'
[Desktop Entry]
Name=Omarchy (Hyprland uwsm)
Exec=uwsm start -g -1 -e -D Hyprland hyprland.desktop
Type=Application
EOF

# The tests' own terminal or session must not make a login look typed.
unset WAYLAND_DISPLAY GRASSFIELD_SESSION
exec </dev/null
login() { HOME=$tmp/home XDG_CONFIG_HOME=$tmp/home/.config GRASSFIELD_LOGIN_ROOT=$fx GRASSFIELD_LOGIN_DRY_RUN=1 sh "$pk/bin/grassfield-login" "$@"; }
mkdir -p "$tmp/home"

desc="default choice is Grassfield: the login starts the Grassfield session's Exec line"
out=$(login)
check test "$out" = "$(sed -n 's/^Exec=//p' "$pk/wayland-sessions/grassfield.desktop")"
desc="audit G1: the session runs Hyprland itself under uwsm with Grassfield's config, never start-hyprland (whose restart after a crash loads Hyprland's sample config in safe mode, and keeps a lock no client may take)"
check bash -c '[[ $1 == "uwsm start -e -D Hyprland:Grassfield -N Grassfield -C \"Grassfield Desktop\" -- Hyprland --config /usr/share/grassfield/hypr/session.lua" ]] && ! grep -v "^#" "$2" | grep -q "start-hyprland\|--safe-mode\|--locked"' _ "$out" "$pk/wayland-sessions/grassfield.desktop"
desc="audit G1: the session config turns Hyprland's \"started without start-hyprland\" warning off, in its misc block"
check bash -c 'awk "/^  misc = \\{/{m=1} m && /^  \\},/{m=0} m && /^    disable_watchdog_warning = true,\$/{f=1} END{exit !f}" "$1"' _ "$root/config/hypr/grassfield/looknfeel.lua"
desc="set omarchy: the next login starts Omarchy's own, unmodified session line"
login set omarchy >/dev/null
out=$(login)
check test "$out" = "uwsm start -g -1 -e -D Hyprland hyprland.desktop"
desc="get reports the choice; set grassfield switches back"
check test "$(login get)" = omarchy
login set grassfield >/dev/null
check test "$(login get)" = grassfield
desc="set --notify (Omarchy's launcher entry): the choice is written and said in a notice, in the session's language"
mkdir -p "$tmp/nbin"; printf '#!/bin/sh\necho "$*" >>"%s/notices"\n' "$tmp" >"$tmp/nbin/notify-send"; chmod +x "$tmp/nbin/notify-send"
login set omarchy >/dev/null; : >"$tmp/notices"
PATH="$tmp/nbin:$PATH" LC_ALL=C login set grassfield --notify >/dev/null; PATH="$tmp/nbin:$PATH" LC_ALL=fr_FR.UTF-8 login set grassfield --notify >/dev/null
check bash -c '[[ $1 == grassfield ]] && grep -q "Grassfield opens at your next login" "$2" && grep -q "Grassfield s’ouvrira à votre prochaine connexion" "$2"' _ "$(login get)" "$tmp/notices"
desc="Omarchy's launcher entry runs exactly that, and is not shown in Grassfield"
check bash -c 'grep -qx "Exec=/usr/lib/grassfield/grassfield-login set grassfield --notify" "$1" && grep -qx "NotShowIn=Grassfield;" "$1"' _ "$pk/xdg/session-switch/org.grassfield.NextLogin.desktop"
desc="a garbage value in the choice file means Grassfield"
printf 'rm -rf /\n' >"$tmp/home/.config/grassfield/login-session"
check test "$(login get)" = grassfield
desc="a start without HOME (a login manager that set none) takes the account's home: the choice is still read"
check bash -c '[[ $(env -u HOME XDG_CONFIG_HOME=$1/home/.config GRASSFIELD_LOGIN_ROOT=$2 GRASSFIELD_LOGIN_DRY_RUN=1 sh "$3" get) == grassfield ]]' _ "$tmp" "$fx" "$pk/bin/grassfield-login"
desc="set refuses an unknown session"
status=0; login set windows >/dev/null 2>&1 || status=$?
check test "$status" = 2
desc="SS-11: Omarchy's session file has no Exec= line: the stock Hyprland uwsm session is used, not an empty line"
login set omarchy >/dev/null; sed -i '/^Exec=/d' "$fx/usr/local/share/wayland-sessions/omarchy.desktop"
printf '[Desktop Entry]\nName=Hyprland (uwsm)\nExec=uwsm start -e -D Hyprland hyprland.desktop\n' >"$fx/usr/share/wayland-sessions/hyprland-uwsm.desktop"
out=$(login)
check test "$out" = "uwsm start -e -D Hyprland hyprland.desktop"
rm "$fx/usr/share/wayland-sessions/hyprland-uwsm.desktop"
desc="Omarchy chosen but not installed: Grassfield starts (never a dead login)"
login set omarchy >/dev/null; rm "$fx/usr/local/share/wayland-sessions/omarchy.desktop"
out=$(login)
check test "$out" = "$(sed -n 's/^Exec=//p' "$pk/wayland-sessions/grassfield.desktop")"

# ADR-0071: Omarchy 4.6 (greetd). Its session is splash/login-session (what its own login screen and autologin start); its
# session file left /usr/share/wayland-sessions for /usr/share/omarchy/default/wayland-sessions.
o46=$fx/usr/share/omarchy/default
mkdir -p "$o46/splash" "$o46/wayland-sessions"
printf '#!/bin/bash\nexec systemd-cat --identifier=omarchy-session uwsm start -g -1 -e -D Hyprland hyprland.desktop\n' >"$o46/splash/login-session"
chmod +x "$o46/splash/login-session"
printf '[Desktop Entry]\nName=Omarchy (Hyprland uwsm)\nExec=uwsm start -g -1 -e -D Hyprland hyprland.desktop\nType=Application\n' >"$o46/wayland-sessions/omarchy.desktop"
printf '[Desktop Entry]\nName=Omarchy 4.5\nExec=uwsm start -e -D Hyprland omarchy-45-left-over\n' >"$fx/usr/local/share/wayland-sessions/omarchy.desktop"
login set omarchy >/dev/null
desc="Omarchy 4.6: grassfield-login set omarchy starts Omarchy's own login-session (preferred over any session file)"
check test "$(login)" = "$o46/splash/login-session"
desc="Omarchy 4.6: a login-session that is not executable is skipped: 4.6's omarchy.desktop, before a 4.5 left-over in /usr/local"
chmod -x "$o46/splash/login-session"
check test "$(login)" = "uwsm start -g -1 -e -D Hyprland hyprland.desktop"
desc="Omarchy 4.5 (no 4.6 files): /usr/local/share/wayland-sessions/omarchy.desktop, as before"
rm -r "$fx/usr/share/omarchy"
check test "$(login)" = "uwsm start -e -D Hyprland omarchy-45-left-over"
rm "$fx/usr/local/share/wayland-sessions/omarchy.desktop"
login set grassfield >/dev/null

# Typed by a person to see what it does: it says the choice and how to change it, starts nothing and counts nothing (two of them
# sent the next login to Omarchy).
desc="typed inside a session: the choice and the usage, no session started"
out=$(WAYLAND_DISPLAY=wayland-1 login)
check bash -c '[[ $1 == *"The next login starts: "* && $1 == *"usage: grassfield-login"* && $1 != *"uwsm start"* ]]' _ "$out"
desc="the login screen's own start is never taken for a typed one"
out=$(GRASSFIELD_SESSION=1 WAYLAND_DISPLAY=wayland-1 login start)
check bash -c '[[ $1 == *"uwsm start"* ]]' _ "$out"
check bash -c '[[ $(grep -c "^ *exec .*/usr/lib/grassfield/grassfield-login start$" "$1") == 2 ]]' _ "$pk/greetd/login-session"

# SS-11: a session that dies at once. Fake sessions (each logs its name, then lives as long as $tmp/live-<name> says), the
# threshold at 2 s, the real script run (no dry run): its child is the session.
fx2=$tmp/root2
mkdir -p "$fx2/usr/share/wayland-sessions" "$fx2/usr/local/share/wayland-sessions" "$tmp/home2"
cat >"$tmp/fake-session" <<'SH'
#!/bin/sh
echo "$1" >>"$FAKE_DIR/sessions.log"
trap 'echo "$1 TERM" >>"$FAKE_DIR/sessions.log"; kill "$s" 2>/dev/null; exit 0' TERM
sleep "$(cat "$FAKE_DIR/live-$1" 2>/dev/null || echo 0)" &
s=$!
wait "$s"
exit 7
SH
chmod +x "$tmp/fake-session"
printf '[Desktop Entry]\nName=Grassfield\nExec=%s grassfield\n' "$tmp/fake-session" >"$fx2/usr/share/wayland-sessions/grassfield.desktop"
printf '[Desktop Entry]\nName=Omarchy\nExec=%s omarchy\n' "$tmp/fake-session" >"$fx2/usr/local/share/wayland-sessions/omarchy.desktop"
start() { status=0; FAKE_DIR=$tmp HOME=$tmp/home2 XDG_CONFIG_HOME=$tmp/home2/.config XDG_STATE_HOME=$tmp/home2/.state GRASSFIELD_LOGIN_ROOT=$fx2 \
  GRASSFIELD_LOGIN_QUICK_SECONDS=2 sh "$pk/bin/grassfield-login" "$@" 2>>"$tmp/login.err" || status=$?; }
last_session() { tail -n 1 "$tmp/sessions.log"; }
echo 0 >"$tmp/live-grassfield"; echo 0 >"$tmp/live-omarchy"
desc="SS-11: the session runs as the login's child: its exit status is the login's"
start; check bash -c '[[ $1 == 7 ]] && [[ $(tail -n 1 "$2/sessions.log") == grassfield ]]' _ "$status" "$tmp"
desc="SS-11: a second quick exit in a row of the chosen session: the next login starts the other one, once, and says so"
start; start
check bash -c '[[ $(tail -n 3 "$1/sessions.log" | tr "\n" " ") == "grassfield grassfield omarchy " ]] && grep -q "the grassfield session ended within 2 s of its start 2 times in a row: starting omarchy this time" "$1/login.err"' _ "$tmp"
desc="SS-11: the login after the fallback tries the chosen session again; one more quick exit falls back again (bounded: it alternates)"
start; start
check bash -c '[[ $(tail -n 2 "$1/sessions.log" | tr "\n" " ") == "grassfield omarchy " ]] && [[ $(cat "$1/home2/.config/grassfield/login-session" 2>/dev/null || echo grassfield) == grassfield ]]' _ "$tmp"
desc="SS-11: a chosen session that lives past the threshold clears its count: the next logins start it"
echo 3 >"$tmp/live-grassfield"
start; echo 0 >"$tmp/live-grassfield"; start
check bash -c '[[ $(tail -n 2 "$1/sessions.log" | tr "\n" " ") == "grassfield grassfield " ]] && grep -qx "grassfield 1" "$1/home2/.state/grassfield/login-quick-exits"' _ "$tmp"
desc="SS-11: grassfield-login set clears the record (the user's choice starts afresh)"
start; FAKE_DIR=$tmp HOME=$tmp/home2 XDG_CONFIG_HOME=$tmp/home2/.config XDG_STATE_HOME=$tmp/home2/.state sh "$pk/bin/grassfield-login" set grassfield >/dev/null
start
check bash -c '[[ $(tail -n 1 "$1/sessions.log") == grassfield ]] && grep -qx "grassfield 1" "$1/home2/.state/grassfield/login-quick-exits"' _ "$tmp"
desc="SS-11: a TERM to the login reaches the session (no session left running), and a garbage record reads as no quick exit"
printf 'grassfield 99999\nrm -rf /\n' >"$tmp/home2/.state/grassfield/login-quick-exits"
echo 30 >"$tmp/live-grassfield"
( FAKE_DIR=$tmp HOME=$tmp/home2 XDG_CONFIG_HOME=$tmp/home2/.config XDG_STATE_HOME=$tmp/home2/.state GRASSFIELD_LOGIN_ROOT=$fx2 GRASSFIELD_LOGIN_QUICK_SECONDS=2 \
  exec sh "$pk/bin/grassfield-login" 2>>"$tmp/login.err" ) &
lp=$!
sleep 1; kill -TERM "$lp"; t=0; while kill -0 "$lp" 2>/dev/null && [ $t -lt 50 ]; do sleep 0.1; t=$((t + 1)); done
check bash -c '! kill -0 "$1" 2>/dev/null && [[ $(tail -n 2 "$2/sessions.log" | tr "\n" " ") == "grassfield grassfield TERM " ]]' _ "$lp" "$tmp"
wait "$lp" 2>/dev/null || true

chk() { GRASSFIELD_LOGIN_ROOT=$fx sh "$pk/bin/grassfield-login-check" "$@"; }
mkdir -p "$tmp/fakebin"; printf '#!/bin/sh\n' >"$tmp/fakebin/uwsm"; chmod +x "$tmp/fakebin/uwsm"
# Owner decision Q-30 (ADR-0071 A-13): Grassfield's login screen runs on greetd only; any other login manager starts Omarchy.
desc="login-check without greetd (no display-manager.service): says the login screen starts Omarchy, and --strict fails"
out=$(PATH="$tmp/fakebin:$PATH" chk); status=0; PATH="$tmp/fakebin:$PATH" chk --strict >/dev/null || status=$?
check bash -c 'grep -q "^WARN: the login manager is not set (display-manager.service), not greetd: Grassfield.s login screen runs on greetd only, so this login screen starts Omarchy" <<<"$1" && [[ $2 == 1 ]]' _ "$out" "$status"
desc="login-check on SDDM (an Omarchy before 4.6): names it, says how Omarchy moves to greetd, checks no SDDM file of Grassfield's"
ln -sf /usr/lib/systemd/system/sddm.service "$fx/etc/systemd/system/display-manager.service"
out=$(PATH="$tmp/fakebin:$PATH" chk)
check bash -c 'grep -q "^WARN: the login manager is sddm (display-manager.service), not greetd" <<<"$1" && grep -q "moves its login screen to greetd" <<<"$1" && ! grep -q "grassfield-login.desktop\|sddm.conf.d\|uwsm)" <<<"$1"' _ "$out"
rm "$fx/etc/systemd/system/display-manager.service"
# ADR-0035 decision 10-15: bluetoothd's AlwaysPairable (BlueZ 5.87 reads /etc/bluetooth/main.conf as a GLib key file).
mkdir -p "$fx/etc/bluetooth"
desc="login-check: no /etc/bluetooth/main.conf, or BlueZ's own file with AlwaysPairable commented out: no warning"
out=$(PATH="$tmp/fakebin:$PATH" chk)
check bash -c '! grep -q "AlwaysPairable=" <<<"$1" && grep -q "^ok: Bluetooth: no /etc/bluetooth/main.conf" <<<"$1"' _ "$out"
printf '[General]\n#AlwaysPairable = true\n#PairableTimeout = 0\n[Policy]\nAutoEnable=true\n' >"$fx/etc/bluetooth/main.conf"
out=$(PATH="$tmp/fakebin:$PATH" chk)
check bash -c '! grep -q "^WARN: /etc/bluetooth" <<<"$1" && grep -q "^ok: Bluetooth: AlwaysPairable is not set" <<<"$1"' _ "$out"
desc="login-check warns when bluetoothd keeps the adapter pairable without an agent (AlwaysPairable = true, or 1), and --strict fails"
printf '[General]\nName = box\n  AlwaysPairable = true  \n' >"$fx/etc/bluetooth/main.conf"
out=$(PATH="$tmp/fakebin:$PATH" chk)
status=0; PATH="$tmp/fakebin:$PATH" chk --strict >/dev/null || status=$?
check bash -c 'grep -q "^WARN: /etc/bluetooth/main.conf sets AlwaysPairable=true: while Grassfield.s shell is not running" <<<"$1" && [[ $2 == 1 ]]' _ "$out" "$status"
printf '[General]\nAlwaysPairable=1\n' >"$fx/etc/bluetooth/main.conf"
out=$(PATH="$tmp/fakebin:$PATH" chk)
check bash -c 'grep -q "^WARN: /etc/bluetooth/main.conf sets AlwaysPairable=1" <<<"$1"' _ "$out"
desc="login-check reads it as BlueZ does: only [General], the last value, \"true\" and \"1\" only"
printf '[Policy]\nAlwaysPairable=true\n' >"$fx/etc/bluetooth/main.conf"
out=$(PATH="$tmp/fakebin:$PATH" chk)
check bash -c '! grep -q "^WARN: /etc/bluetooth" <<<"$1"' _ "$out"
printf '[General]\nAlwaysPairable=true\nAlwaysPairable=false\n' >"$fx/etc/bluetooth/main.conf"
out=$(PATH="$tmp/fakebin:$PATH" chk)
check bash -c '! grep -q "^WARN: /etc/bluetooth" <<<"$1"' _ "$out"
printf '[General]\nAlwaysPairable=false\n[Policy]\nAutoEnable=true\n[General]\nAlwaysPairable=true\n' >"$fx/etc/bluetooth/main.conf"
out=$(PATH="$tmp/fakebin:$PATH" chk)
check bash -c 'grep -q "^WARN: /etc/bluetooth/main.conf sets AlwaysPairable=true" <<<"$1"' _ "$out"
printf '[General]\nAlwaysPairable=yes\n' >"$fx/etc/bluetooth/main.conf"
out=$(PATH="$tmp/fakebin:$PATH" chk)
check bash -c '! grep -q "^WARN: /etc/bluetooth" <<<"$1"' _ "$out"
rm -r "$fx/etc/bluetooth"
# ADR-0071: the check on greetd (Omarchy 4.6): display-manager.service is greetd's.
mkdir -p "$fx/etc/systemd/system" "$fx/etc/greetd" "$fx/usr/lib/systemd/system/greetd.service.d" "$fx/usr/lib/grassfield/greetd" \
  "$fx/usr/share/grassfield/greeter/ui" "$fx/etc/systemd/system/greetd.service.d" "$fx/run"
ln -sf /usr/lib/systemd/system/greetd.service "$fx/etc/systemd/system/display-manager.service"
cp "$root/tests/fixtures/greetd/omarchy-autologin.toml" "$fx/etc/greetd/config.toml"
cp "$pk/greetd/zz-grassfield.conf" "$fx/usr/lib/systemd/system/greetd.service.d/"
cp "$pk/greetd/grassfield-greetd-start" "$pk/greetd/greeter" "$pk/greetd/login-session" "$fx/usr/lib/grassfield/greetd/"
cp "$pk/greetd/greeter.lua" "$fx/usr/share/grassfield/greeter/"; : >"$fx/usr/share/grassfield/greeter/ui/shell.qml"
printf '[Service]\nExecStartPre=-/usr/bin/omarchy-system-wait-drm\n' >"$fx/etc/systemd/system/greetd.service.d/10-omarchy-wait-drm.conf"
export GRASSFIELD_LOGIN_GREETD_ARGS=
desc="login-check on greetd: a good install warns nothing (--strict exits 0), says autologin starts grassfield-login, no SDDM line"
out=$(PATH="$tmp/fakebin:$PATH" chk --strict); status=$?
check bash -c '[[ $2 == 0 ]] && ! grep -q "^WARN" <<<"$1" && grep -q "^ok: a boot (autologin) starts grassfield-login" <<<"$1" && ! grep -qi "sddm\|uwsm)" <<<"$1"' _ "$out" "$status"
desc="login-check on greetd: no autologin is said"
cp "$root/tests/fixtures/greetd/omarchy-no-autologin.toml" "$fx/etc/greetd/config.toml"
check bash -c 'PATH="$1:$PATH" GRASSFIELD_LOGIN_ROOT=$2 sh "$3" | grep -q "^ok: no autologin"' _ "$tmp/fakebin" "$fx" "$pk/bin/grassfield-login-check"
desc="login-check on greetd: a configuration Omarchy did not write is reported (greetd runs it unchanged)"
printf '[terminal]\nvt = 1\n[default_session]\ncommand = "tuigreet"\n' >"$fx/etc/greetd/config.toml"
out=$(PATH="$tmp/fakebin:$PATH" chk)
check bash -c 'grep -q "^WARN: greetd.s configuration (/etc/greetd/config.toml) is not one Omarchy wrote (the login screen is not Omarchy.s greeter)" <<<"$1"' _ "$out"
cp "$root/tests/fixtures/greetd/omarchy-autologin.toml" "$fx/etc/greetd/config.toml"
desc="login-check on greetd: a mask of the drop-in in /etc, a later drop-in setting ExecStart, a missing greeter, this boot's fallback"
ln -s /dev/null "$fx/etc/systemd/system/greetd.service.d/zz-grassfield.conf"
printf '[Service]\nExecStart=\nExecStart=greetd\n' >"$fx/etc/systemd/system/greetd.service.d/zzz-other.conf"
rm "$fx/usr/lib/grassfield/greetd/greeter"
mkdir -p "$fx/run/grassfield-greetd"; : >"$fx/run/grassfield-greetd/fallback"
out=$(PATH="$tmp/fakebin:$PATH" chk)
check bash -c 'grep -q "^WARN: /etc/systemd/system/greetd.service.d/zz-grassfield.conf masks" <<<"$1" &&
  grep -q "^WARN: /etc/systemd/system/greetd.service.d/zzz-other.conf sets greetd.s ExecStart after" <<<"$1" &&
  grep -q "^WARN: /usr/lib/grassfield/greetd/greeter is missing" <<<"$1" && grep -q "^WARN: this boot fell back to Omarchy.s login screen" <<<"$1" &&
  ! grep -q "10-omarchy-wait-drm" <<<"$1"' _ "$out"
rm "$fx/etc/systemd/system/greetd.service.d/zz-grassfield.conf" "$fx/etc/systemd/system/greetd.service.d/zzz-other.conf" "$fx/run/grassfield-greetd/fallback"
cp "$pk/greetd/greeter" "$fx/usr/lib/grassfield/greetd/"
desc="login-check on greetd: greetd started before the drop-in was installed: restart once; after it: nothing"
out=$(GRASSFIELD_LOGIN_GREETD_ARGS="greetd " PATH="$tmp/fakebin:$PATH" chk)
check bash -c 'grep -q "^WARN: greetd has been running since before Grassfield.s login screen was installed" <<<"$1"' _ "$out"
# Every update of the package writes the drop-in again: its date says nothing (the terminal asked for a restart after each one).
touch "$fx/usr/lib/systemd/system/greetd.service.d/zz-grassfield.conf"
out=$(GRASSFIELD_LOGIN_GREETD_ARGS="greetd --config /run/grassfield-greetd/config.toml " PATH="$tmp/fakebin:$PATH" chk)
check bash -c '! grep -q "since before" <<<"$1"' _ "$out"
desc="login-check on greetd: the drop-in missing (package half removed) is reported"
rm "$fx/usr/lib/systemd/system/greetd.service.d/zz-grassfield.conf"
out=$(PATH="$tmp/fakebin:$PATH" chk)
check bash -c 'grep -q "^WARN: /usr/lib/systemd/system/greetd.service.d/zz-grassfield.conf is missing" <<<"$1"' _ "$out"
rm "$fx/etc/systemd/system/display-manager.service"

desc="login-check: the fixture prefix acts only in a development run (R12 review, round 2): without it the prefix's greetd script never runs"
hk=$tmp/hookroot
mkdir -p "$hk/etc/systemd/system" "$hk/etc/greetd" "$hk/usr/lib/grassfield/greetd"
ln -sf /usr/lib/systemd/system/greetd.service "$hk/etc/systemd/system/display-manager.service"
cp "$root/tests/fixtures/greetd/omarchy-autologin.toml" "$hk/etc/greetd/config.toml"
printf '#!/bin/sh\n: >"%s/ran"\nexit 1\n' "$hk" >"$hk/usr/lib/grassfield/greetd/grassfield-greetd-start"
chmod +x "$hk/usr/lib/grassfield/greetd/grassfield-greetd-start"
env -u GRASSFIELD_DEV GRASSFIELD_LOGIN_ROOT=$hk PATH="$tmp/fakebin:$PATH" sh "$pk/bin/grassfield-login-check" >/dev/null 2>&1 || true
GRASSFIELD_SESSION=1 GRASSFIELD_LOGIN_ROOT=$hk PATH="$tmp/fakebin:$PATH" sh "$pk/bin/grassfield-login-check" >/dev/null 2>&1 || true
check test ! -e "$hk/ran"
desc="login-check: in a development run the prefix is used (control: the prefix's script runs)"
GRASSFIELD_LOGIN_ROOT=$hk PATH="$tmp/fakebin:$PATH" sh "$pk/bin/grassfield-login-check" >/dev/null 2>&1 || true
check test -e "$hk/ran"

exit $fail
