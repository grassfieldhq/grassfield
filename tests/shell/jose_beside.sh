#!/usr/bin/env bash
# José beside a selected text, end to end (ADR-0127 D-7, docs/specs/jose.md section 13): the real Jose, her capsule, copied-text.sh, LocalModel and the real curl, offscreen, against
# stand-ins for wl-paste, wl-copy, hyprctl (jose_beside.d) and Ollama (search_ask.d/ollama.py): her key over a text, the button of an app, a correction put back in part and put in the
# place of the text. The network as in jose_key.sh. Prints PASS/FAIL, exits non-zero on failure. JOSE_SHOTS=DIR: pictures; JOSE_LOOK: the settings they are taken in.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
shots=${JOSE_SHOTS:-} look=${JOSE_LOOK:-}
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs curl python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: jose_beside: $tool is not installed"; exit 0; }
done
lo=""
if [[ ${1:-} == inside ]]; then
  lo=lo
elif unshare --user --map-current-user --net true 2>/dev/null; then
  exec unshare --user --map-current-user --net --keep-caps bash "$0" inside
elif ! python3 -c 'import socket; socket.create_server(("127.0.0.1", 11434)).close()' 2>/dev/null; then
  echo "SKIP: jose_beside: port 11434 is in use here and no network namespace is allowed"
  exit 0
fi
fail=0
check() { if "$@"; then echo "PASS: jose_beside: $desc"; else echo "FAIL: jose_beside: $desc"; fail=1; fi; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/jose-beside.XXXXXX")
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
cp tests/shell/jose_beside.d/probe.qml "$tmp/cfg/shell.qml"

mkdir -p "$tmp/clip" "$tmp/bin"
cp tests/shell/jose_beside.d/{wl-paste,wl-copy,hyprctl} "$tmp/bin/"
# A company's program that is signed in, and that nothing may be put to here: what would leave is shown first.
printf '#!/bin/sh\ncase $1 in --status) echo "{\\"state\\": \\"ready\\", \\"account\\": \\"\\"}" ;; *) cat >"%s/clip/left" ;; esac\n' "$tmp" >"$tmp/bin/ask"
chmod +x "$tmp/bin/ask"
printf '{"version": 1%s}' "${look:-}" >"$tmp/config/grassfield.json"
printf '{"x": 300, "y": 200}' >"$tmp/clip/cursorpos"
printf '{"address": "0xabc", "at": [100, 50], "size": [600, 400], "class": ""}' >"$tmp/clip/activewindow"

proxy=18947 elsewhere=18948
python3 -I tests/shell/search_ask.d/ollama.py "$tmp/seen" "$proxy" "$elsewhere" $lo >"$tmp/ready" 2>"$tmp/server.err" &
server=$!
for _ in {1..100}; do [[ -s $tmp/ready ]] && break; sleep 0.05; done
[[ -s $tmp/ready ]] || { cat "$tmp/server.err"; echo "FAIL: jose_beside: the stand-in did not start"; exit 1; }
p=http://127.0.0.1:$proxy
env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u no_proxy -u NO_PROXY http_proxy=$p https_proxy=$p all_proxy=$p HTTP_PROXY=$p HTTPS_PROXY=$p \
  ALL_PROXY=$p DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent HOME="$tmp/home" GRASSFIELD_DEV=1 \
  GRASSFIELD_LOCAL_MODEL=1 GF_CLIP="$tmp/clip" JOSE_SHOTS="$shots" GRASSFIELD_ASK_AGENT="$tmp/bin/ask" PATH="$tmp/bin:$PATH" GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" \
  GRASSFIELD_LANG="${JOSE_LANG:-en}" GRASSFIELD_TRANSLATIONS_DIR="$root/.dev/translations" LC_ALL=C.UTF-8 QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" XDG_RUNTIME_DIR="$rt" \
  XDG_CACHE_HOME="$tmp/cache" PIPEWIRE_REMOTE=none QT_QPA_PLATFORM=offscreen timeout 60 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 || true
sleep 0.3 # the last closed connection reaches the log
desc="1 the probe: $(grep -o 'jose-beside: .*' "$tmp/out" | head -n 1 || true)"
check grep -q "jose-beside: PASS" "$tmp/out"
grep -q "jose-beside: PASS" "$tmp/out" || grep -v hyprland.ipc "$tmp/out" | tail -n 20
seen() { python3 -I - "$1" "$2"; }
desc="2 what each button asks goes to the model of this computer, with the text and nothing else"
check seen "$tmp/seen" requests <<'PY'
import json, sys
entries = [json.loads(l) for l in open(sys.argv[1], encoding="utf-8")]
bodies = [json.loads(e["body"]) for e in entries if e["at"] == "ollama" and e["body"]]
asked = [b["messages"][-1]["content"] if "messages" in b else b["prompt"] for b in bodies]
starts = ["Explain the text below", "Translate the text below", "Correct the mistakes", "Correct the mistakes", "Explain the text below"]
if len(asked) != 5 or any(not a.startswith(s) for a, s in zip(asked, starts)):
    sys.exit("requests: %r" % asked)
if asked[0].count("La terre est tout autour.") != 1 or "slt jarive en retar " not in asked[2] or "A memo, of mine" not in asked[4] or "page of the web" in json.dumps(asked):
    sys.exit("texts: %r" % asked)
PY
desc="3 Replace writes what is on the screen, the word that was put back included, with the space that stood after it"
check test "$(cat "$tmp/clip/replaced" 2>/dev/null; echo .)" = "Salut, j’arrive en retar ."
desc="4 the place is asked once for each time she comes, and only then"
check bash -c '[[ $(sort "$1/places" | uniq -c | tr -s " " | tr "\n" ";") == " 5 activewindow -j; 5 cursorpos -j;" ]]' - "$tmp/clip"
desc="5 the proxy, any other place and the company saw nothing"
check bash -c '[[ -s $1 && ! -e $2 ]] && ! grep -qE "\"at\": \"(proxy|elsewhere)\"" "$1"' - "$tmp/seen" "$tmp/clip/left"
desc="6 nothing that was selected is in the shell's log"
check bash -c '! grep -E "tout autour|jarive|memo, of mine" "$1"' - "$tmp/out"
exit $fail
