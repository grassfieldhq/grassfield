#!/usr/bin/env bash
# José by the Dock and her notes, end to end (ADR-0127 D-9, docs/specs/jose.md section 14): the real Jose, Rise.qml, her panel, the banners, LocalModel and the real curl, offscreen, against
# stand-ins for wl-paste, the dictation tool (jose_key.d) and Ollama (search_ask.d/ollama.py): her key held, what a rule reads, what it does not, Escape, a failure, and a note. The network as in jose_key.sh. Prints PASS/FAIL, exits non-zero on failure. JOSE_SHOTS=DIR: pictures; JOSE_LOOK: the settings they are taken in.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
shots=${JOSE_SHOTS:-} look=${JOSE_LOOK:-}
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs curl python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: jose_rise: $tool is not installed"; exit 0; }
done
lo=""
if [[ ${1:-} == inside ]]; then
  lo=lo
elif unshare --user --map-current-user --net true 2>/dev/null; then
  exec unshare --user --map-current-user --net --keep-caps bash "$0" inside
elif ! python3 -c 'import socket; socket.create_server(("127.0.0.1", 11434)).close()' 2>/dev/null; then
  echo "SKIP: jose_rise: port 11434 is in use here and no network namespace is allowed"
  exit 0
fi
fail=0
check() { if "$@"; then echo "PASS: jose_rise: $desc"; else echo "FAIL: jose_rise: $desc"; fail=1; fi; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/jose-rise.XXXXXX")
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
server=""
cleanup() {
  for pid in $server; do kill "$pid" 2>/dev/null || true; done
  rm -rf "$tmp" "$rt"
}
trap cleanup EXIT
mkdir -p "$tmp/cfg/search" "$tmp/home" "$tmp/state" "$tmp/config"
mkdir -m 700 "$tmp/cache"
for entry in shell/* shell/search/*; do
  case $entry in shell/shell.qml | shell/search | shell/search/SearchPanel.qml) ;; *) ln -s "$root/$entry" "$tmp/cfg/${entry#shell/}" ;; esac
done
# The panel needs a layer-shell backend (offscreen has none).
cp tests/shell/search_details/search/SearchPanel.qml "$tmp/cfg/search/"
cp tests/shell/jose_rise.d/probe.qml "$tmp/cfg/shell.qml"

mkdir -p "$tmp/clip" "$tmp/bin"
cp tests/shell/jose_key.d/wl-paste "$tmp/bin/"
printf '{"version": 1, "keyboard": {"dictation": true}%s}' "${look:-}" >"$tmp/config/grassfield.json"

proxy=18949 elsewhere=18950
python3 -I tests/shell/search_ask.d/ollama.py "$tmp/seen" "$proxy" "$elsewhere" $lo >"$tmp/ready" 2>"$tmp/server.err" &
server=$!
for _ in {1..100}; do [[ -s $tmp/ready ]] && break; sleep 0.05; done
[[ -s $tmp/ready ]] || { cat "$tmp/server.err"; echo "FAIL: jose_rise: the stand-in did not start"; exit 1; }
p=http://127.0.0.1:$proxy
env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u no_proxy -u NO_PROXY http_proxy=$p https_proxy=$p all_proxy=$p HTTP_PROXY=$p HTTPS_PROXY=$p \
  ALL_PROXY=$p DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent HOME="$tmp/home" GRASSFIELD_DEV=1 \
  GRASSFIELD_LOCAL_MODEL=1 GF_CLIP="$tmp/clip" JOSE_SHOTS="$shots" GRASSFIELD_DICTATION="$root/tests/shell/jose_key.d/dictation" PATH="$tmp/bin:$PATH" GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" \
  GRASSFIELD_LANG="${JOSE_LANG:-en}" GRASSFIELD_TRANSLATIONS_DIR="$root/.dev/translations" LC_ALL=C.UTF-8 QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" XDG_RUNTIME_DIR="$rt" \
  XDG_CACHE_HOME="$tmp/cache" PIPEWIRE_REMOTE=none QT_QPA_PLATFORM=offscreen timeout 60 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 || true
sleep 0.3 # the last closed connection reaches the log
desc="1 the probe: $(grep -o 'jose-rise: .*' "$tmp/out" | head -n 1 || true)"
check grep -q "jose-rise: PASS" "$tmp/out"
grep -q "jose-rise: PASS" "$tmp/out" || grep -v hyprland.ipc "$tmp/out" | tail -n 20
desc="2 what a rule read went to no model, the rest to the one of this computer"
check python3 -I - "$tmp/seen" <<'PY'
import json, sys
entries = [json.loads(l) for l in open(sys.argv[1], encoding="utf-8")]
bodies = [json.loads(e["body"]) for e in entries if e["at"] == "ollama" and e["body"]]
asked = [b["messages"][-1]["content"] if "messages" in b else b["prompt"] for b in bodies]
if asked != ["What is a lake", "What is a river"] or any(e["at"] != "ollama" for e in entries):
    sys.exit("asked: %r" % asked)
PY
desc="3 the microphone opens once for each time she rises, and is closed each time"
# (a tool that never says that it has ended is told once more)
check awk '$1 == "start" { if (open) exit bad = 1; open = 1; n++ } /^(stop|cancel)$/ { open = 0 } END { exit bad || open || n < 8 }' "$tmp/clip/dictation"
[[ $fail == 0 ]] || tr '\n' ' ' <"$tmp/clip/dictation"
desc="4 nothing that was said is in the shell's log"
check bash -c '! grep -E "What is a|minutes" "$1"' - "$tmp/out"
exit $fail
