#!/usr/bin/env bash
# José's answers read aloud, end to end (ADR-0123 D-10, docs/specs/jose.md section 8): the real Jose, her panel, LocalModel and the real curl, offscreen, against stand-ins for the
# voice (jose_aloud.d/voice, asked as spd-say is) and Ollama (search_ask.d/ollama.py). Then what the voice was asked is read. No sound is made. Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs curl python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: jose_aloud: $tool is not installed"; exit 0; }
done
lo=""
if [[ ${1:-} == inside ]]; then
  lo=lo
elif unshare --user --map-current-user --net true 2>/dev/null; then
  exec unshare --user --map-current-user --net --keep-caps bash "$0" inside
elif ! python3 -c 'import socket; socket.create_server(("127.0.0.1", 11434)).close()' 2>/dev/null; then
  echo "SKIP: jose_aloud: port 11434 is in use here and no network namespace is allowed"
  exit 0
fi
fail=0
check() { if "$@"; then echo "PASS: jose_aloud: $desc"; else echo "FAIL: jose_aloud: $desc"; fail=1; fi; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/jose-aloud.XXXXXX")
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
cp tests/shell/jose_aloud.d/probe.qml "$tmp/cfg/shell.qml"

printf '{"version": 1}' >"$tmp/config/grassfield.json"

proxy=18945 elsewhere=18946
python3 -I tests/shell/search_ask.d/ollama.py "$tmp/seen" "$proxy" "$elsewhere" $lo >"$tmp/ready" 2>"$tmp/server.err" &
server=$!
for _ in {1..100}; do [[ -s $tmp/ready ]] && break; sleep 0.05; done
[[ -s $tmp/ready ]] || { cat "$tmp/server.err"; echo "FAIL: jose_aloud: the stand-in did not start"; exit 1; }
p=http://127.0.0.1:$proxy
env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u no_proxy -u NO_PROXY http_proxy=$p https_proxy=$p all_proxy=$p HTTP_PROXY=$p HTTPS_PROXY=$p \
  ALL_PROXY=$p DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent HOME="$tmp/home" GRASSFIELD_DEV=1 \
  GRASSFIELD_LOCAL_MODEL=1 SPOKEN="$tmp/spoken" GRASSFIELD_VOICE="$root/tests/shell/jose_aloud.d/voice" GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" \
  GRASSFIELD_LANG=en LC_ALL=C.UTF-8 QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" XDG_RUNTIME_DIR="$rt" \
  XDG_CACHE_HOME="$tmp/cache" PIPEWIRE_REMOTE=none QT_QPA_PLATFORM=offscreen timeout 60 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 || true
sleep 0.3 # the last closed connection reaches the log
desc="1 the probe: $(grep -o 'jose-aloud: .*' "$tmp/out" | head -n 1 || true)"
check grep -q "jose-aloud: PASS" "$tmp/out"
grep -q "jose-aloud: PASS" "$tmp/out" || grep -v hyprland.ipc "$tmp/out" | tail -n 20
seen() { python3 -I - "$1" "$2"; }
desc="2 the voice was asked as spd-say is, in the language of each answer, with no word of it in its arguments"
check bash -c '[[ $(grep "^asked" "$1" | sort -u) == "asked -S
asked -w -e -N grassfield-jose -t female1 -l en
asked -w -e -N grassfield-jose -t female1 -l fr" ]]' - "$tmp/spoken"
desc="3 only the answers were said, sentence by sentence, and silence cut the rest: $(grep -v '^asked' "$tmp/spoken" | tr '\n' '|')"
check bash -c '[[ $(grep -v "^asked" "$1" | tr "\n" "|") == "$2" ]]' - "$tmp/spoken" "$(cat tests/shell/jose_aloud.d/expected | tr '\n' '|')"
desc="4 no answer is in the shell's log"
check bash -c '! grep -E "Lakes are" "$1"' - "$tmp/out"
exit $fail
