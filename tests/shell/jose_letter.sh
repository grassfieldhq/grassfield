#!/usr/bin/env bash
# A message José prepares (cahier R-8.5, ADR-0127 D-8, docs/specs/jose.md section 11): the real Jose, her real panel and the real Connect, offscreen, against a stand-in for grassfield-connect
# (jose_letter.d/service.py). Then what the service was told is read: each message once, for the press of its button, and nothing of it on a command line, in the log or in what is kept.
# JOSE_SHOTS=DIR writes pictures, JOSE_LOOK=light and JOSE_LANG=fr change them (the checks are for English).
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: jose_letter: $tool is not installed"; exit 0; }
done
fail=0
check() { if "$@"; then echo "PASS: jose_letter: $desc"; else echo "FAIL: jose_letter: $desc"; fail=1; fi; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/jose-letter.XXXXXX")
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
service=""
cleanup() {
  for pid in $service; do kill "$pid" 2>/dev/null || true; done
  rm -rf "$tmp" "$rt"
}
trap cleanup EXIT
mkdir -p "$tmp/cfg/search" "$tmp/home" "$tmp/state" "$tmp/config"
mkdir -m 700 "$tmp/cache"
[[ -n ${JOSE_LOOK:-} ]] && printf '{"version": 1, "appearance": "%s"}' "$JOSE_LOOK" >"$tmp/config/grassfield.json"
for entry in shell/* shell/search/*; do
  case $entry in shell/shell.qml | shell/search | shell/search/SearchPanel.qml) ;; *) ln -s "$root/$entry" "$tmp/cfg/${entry#shell/}" ;; esac
done
# The panel needs a layer-shell backend (offscreen has none).
cp tests/shell/search_details/search/SearchPanel.qml "$tmp/cfg/search/"
cp tests/shell/jose_letter.d/probe.qml "$tmp/cfg/shell.qml"

python3 -I tests/shell/jose_letter.d/service.py "$rt/connect.sock" "$tmp/told" >"$tmp/ready" 2>"$tmp/service.err" &
service=$!
for _ in {1..100}; do [[ -s $tmp/ready ]] && break; sleep 0.05; done
[[ -s $tmp/ready ]] || { cat "$tmp/service.err"; echo "FAIL: jose_letter: the stand-in did not start"; exit 1; }
env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
  HOME="$tmp/home" GRASSFIELD_DEV=1 GRASSFIELD_CONNECT_SOCKET="$rt/connect.sock" GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" \
  GRASSFIELD_LANG="${JOSE_LANG:-en}" GRASSFIELD_TRANSLATIONS_DIR="$root/.dev/translations" JOSE_SHOTS="${JOSE_SHOTS:-}" LC_ALL=C.UTF-8 QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" XDG_RUNTIME_DIR="$rt" \
  XDG_CACHE_HOME="$tmp/cache" PIPEWIRE_REMOTE=none QT_QPA_PLATFORM=offscreen timeout 60 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 || true
sleep 0.2 # the last line reaches the log
desc="1 the probe: $(grep -o 'jose-letter: .*' "$tmp/out" | head -n 1 || true)"
check grep -q "jose-letter: PASS" "$tmp/out"
desc="2 the service is given each message once, when its button was pressed, as it was then"
check python3 -I - "$tmp/told" <<'PY'
import json, sys
told = [json.loads(line) for line in open(sys.argv[1], encoding="utf-8")]
wrote = [(m["device"], m["number"], m["text"]) for m in told if m["type"] == "write"]
want = [("0123456789abcdef0123456789abcdef", "699 12 34 56", "Ten minutes late"), ("AA:BB:CC:DD:EE:10", "kofi@example.org", "silent"), ("AA:BB:CC:DD:EE:10", "kofi@example.org", "gone"), ("AA:BB:CC:DD:EE:10", "kofi@example.org", "It is slow")]
if wrote != want:
    sys.exit("wrote: %r" % wrote)
PY
desc="3 no QML error"
check bash -c '! grep -E "TypeError|ReferenceError|Binding loop|Unable to assign|is not a function" "$1"' - "$tmp/out"
desc="4 no name, no number and no message is in the shell's log or in what it keeps"
check bash -c '! grep -rniE "amina|kofi|minutes late|699[^0-9]{0,2}(12|00)" "$@"' - <(grep -v "jose-letter: FAIL" "$tmp/out") "$tmp/state" "$tmp/config" "$tmp/cache" "$rt"
desc="5 one button sends: nothing else in the shell calls what does"
check test "$(grep -rlE "Letter\.send\(|Connect\.write\(" shell | sort | tr '\n' ' ')" = "shell/jose/Card.qml shell/jose/Letter.qml "
exit $fail
