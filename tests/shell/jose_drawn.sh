#!/usr/bin/env bash
# What José draws of an answer (ADR-0127 D-2, docs/specs/jose.md section 10): the real Jose and her real panel, offscreen: amounts and their total, a table, the minutes that start a timer, and a passage
# that opens its document, with a stand-in for the Viewer that writes what it was given.
# JOSE_SHOTS=DIR writes pictures, JOSE_LOOK=light and JOSE_LANG=fr change them (the checks are for English).
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs; do
  command -v "$tool" >/dev/null || { echo "SKIP: jose_drawn: $tool is not installed"; exit 0; }
done
fail=0
check() { if "$@"; then echo "PASS: jose_drawn: $desc"; else echo "FAIL: jose_drawn: $desc"; fail=1; fi; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/jose-drawn.XXXXXX")
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
cleanup() {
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
cp tests/shell/jose_drawn.d/probe.qml "$tmp/cfg/shell.qml"

cat >"$tmp/viewer" <<'SH'
#!/bin/sh
printf '%s\n' "$@" "passage: $GRASSFIELD_PREVIEW_PASSAGE" >"$(dirname "$0")/shown"
SH
chmod +x "$tmp/viewer"
env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
  HOME="$tmp/home" GRASSFIELD_DEV=1 GRASSFIELD_PREVIEW_CMD="$tmp/viewer" JOSE_FILE="/tmp/the lease.pdf" GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" \
  GRASSFIELD_LANG="${JOSE_LANG:-en}" GRASSFIELD_TRANSLATIONS_DIR="$root/.dev/translations" JOSE_SHOTS="${JOSE_SHOTS:-}" LC_ALL=C.UTF-8 QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" XDG_RUNTIME_DIR="$rt" \
  XDG_CACHE_HOME="$tmp/cache" PIPEWIRE_REMOTE=none QT_QPA_PLATFORM=offscreen timeout 60 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 || true
sleep 0.2 # the last line reaches the log
desc="1 the probe: $(grep -o 'jose-drawn: .*' "$tmp/out" | head -n 1 || true)"
check grep -q "jose-drawn: PASS" "$tmp/out"
desc="2 the Viewer is given the page and the file, and the words in its environment alone"
check diff - "$tmp/shown" <<'TXT'
--page
5
--
/tmp/the lease.pdf
passage: The rooms are looked at together on the last day.
TXT
desc="3 no QML error"
check bash -c '! grep -E "TypeError|ReferenceError|Binding loop|Unable to assign|is not a function" "$1"' - "$tmp/out"
exit $fail
