#!/usr/bin/env bash
# "Ask José…" in the menus of the apps, end to end (ADR-0123 D-7, docs/specs/jose.md section 7): the real Jose, her panel, FileText, copied-text.sh, LocalModel and the real curl, offscreen,
# against stand-ins for the confined reader (search_file.d/reader), wl-paste, wl-copy and Ollama: a file and the passages that go with a question, a text command on a short one, what cannot be
# read, a command written in a terminal, a memo. Then what each was asked is read. The network as in search_file.sh. Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs curl python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: jose_apps: $tool is not installed"; exit 0; }
done
lo=""
if [[ ${1:-} == inside ]]; then
  lo=lo
elif unshare --user --map-current-user --net true 2>/dev/null; then
  exec unshare --user --map-current-user --net --keep-caps bash "$0" inside
elif ! python3 -c 'import socket; socket.create_server(("127.0.0.1", 11434)).close()' 2>/dev/null; then
  echo "SKIP: jose_apps: port 11434 is in use here and no network namespace is allowed"
  exit 0
fi
fail=0
check() { if "$@"; then echo "PASS: jose_apps: $desc"; else echo "FAIL: jose_apps: $desc"; fail=1; fi; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/jose-apps.XXXXXX")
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
cp tests/shell/jose_apps.d/probe.qml "$tmp/cfg/shell.qml"

mkdir -p "$tmp/clip" "$tmp/bin"
cp tests/shell/jose_key.d/wl-paste tests/shell/jose_apps.d/wl-copy "$tmp/bin/"
mkdir -p "$tmp/files/Private Matters"
printf '{"version": 1}' >"$tmp/config/grassfield.json"

proxy=18955 elsewhere=18956
python3 -I tests/shell/search_ask.d/ollama.py "$tmp/seen" "$proxy" "$elsewhere" $lo >"$tmp/ready" 2>"$tmp/server.err" &
server=$!
for _ in {1..100}; do [[ -s $tmp/ready ]] && break; sleep 0.05; done
[[ -s $tmp/ready ]] || { cat "$tmp/server.err"; echo "FAIL: jose_apps: the stand-in did not start"; exit 1; }
p=http://127.0.0.1:$proxy
env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u no_proxy -u NO_PROXY http_proxy=$p https_proxy=$p all_proxy=$p HTTP_PROXY=$p HTTPS_PROXY=$p \
  ALL_PROXY=$p DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent HOME="$tmp/home" GRASSFIELD_DEV=1 \
  GRASSFIELD_LOCAL_MODEL=1 GF_CLIP="$tmp/clip" GF_FILE_SEEN="$tmp/read" GRASSFIELD_DOCUMENT_TEXT="$root/tests/shell/search_file.d/reader" GRASSFIELD_SEARCH_ROOT="$tmp/files" PATH="$tmp/bin:$PATH" GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" \
  GRASSFIELD_LANG=en LC_ALL=C.UTF-8 QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" XDG_RUNTIME_DIR="$rt" \
  XDG_CACHE_HOME="$tmp/cache" PIPEWIRE_REMOTE=none QT_QPA_PLATFORM=offscreen timeout 60 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 || true
sleep 0.3 # the last closed connection reaches the log
desc="1 the probe: $(grep -o 'jose-apps: .*' "$tmp/out" | head -n 1 || true)"
check grep -q "jose-apps: PASS" "$tmp/out"
grep -q "jose-apps: PASS" "$tmp/out" || grep -v hyprland.ipc "$tmp/out" | tail -n 20
seen() { python3 -I - "$1" "$2"; }
desc="2 a file's passages go with the question they were chosen for, never its name or its place; the earlier question goes without them"
check seen "$tmp/seen" requests <<'PY'
import json, sys
entries = [json.loads(l) for l in open(sys.argv[1], encoding="utf-8")]
bodies = [json.loads(e["body"]) for e in entries if e["at"] == "ollama" and e["body"] and "turn into" not in e["body"]]
if len(bodies) != 5:
    sys.exit("%d requests: %r" % (len(bodies), bodies))
flat = json.dumps(bodies, ensure_ascii=False)
if "lease" in flat or "Private" in flat or "too early" in flat or "summarize it" in flat:
    sys.exit("a name, a place or what was not to be sent: %s" % flat)
first = bodies[0]
if "system" in first or "A deposit of 1 280" not in first["prompt"] or not first["prompt"].endswith("Answer in English."):
    sys.exit("first: %r" % first)
second = bodies[1]["messages"]
if second[:2] != [{"role": "user", "content": "cite it: what is the deposit"}, {"role": "assistant", "content": "1 280 €, as says."}] or "keeps the lawn, the hedge" not in second[2]["content"]:
    sys.exit("second: %r" % second)
if not bodies[2]["prompt"].startswith("Summarize the text below") or "640 €" not in bodies[2]["prompt"]:
    sys.exit("third: %r" % bodies[2])
PY
desc="3 over a terminal the model is told so, and nowhere else"
check seen "$tmp/seen" terminal <<'PY'
import json, sys
bodies = [json.loads(e["body"]) for e in map(json.loads, open(sys.argv[1], encoding="utf-8")) if e["at"] == "ollama" and e["body"] and "turn into" not in e["body"]]
told = ["at a terminal of Linux" in b.get("system", "") for b in bodies]
if told != [False, False, False, True, False]:
    sys.exit("told: %r" % told)
PY
desc="4 the command is copied without a line break at its end, then the whole of an answer each time it is asked for, and nothing else was copied"
whole=$'$ lsof -i :8080\nIt says which program has that port.'
check cmp "$tmp/clip/copied" <(printf '%s\0' 'lsof -i :8080' "$whole" "$whole" "$whole")
desc="5 the reader was asked for the files that were chosen, once each"
check seen "$tmp/read" reads <<'PY'
import json, sys
said = [json.loads(line)[1] for line in open(sys.argv[1], encoding="utf-8")]
if said != ["lease.pdf", "lease note.txt", "lease gone.md"]:
    sys.exit("read: %r" % said)
PY
desc="6 the proxy and any other place saw nothing"
check bash -c '[[ -s $1 ]] && ! grep -qE "\"at\": \"(proxy|elsewhere)\"" "$1"' - "$tmp/seen"
desc="7 nothing of a file, a selection or a question is in the shell's log"
check bash -c '! grep -v "jose-apps: " "$1" | grep -E "640 €|deposit of|shared object|8080"' - "$tmp/out"
desc="8 the apps offer the files that José can read, and only those"
kinds() { grep -oE '\\.\((pdf\|[^)]*)\)\$' "$1" | tr -d '\\.()$'; }
check bash -c '[[ -n $1 && $1 == "$2" ]]' - "$(kinds shell/search/Passages.js)" "$(kinds apps/shellcall.h)"
exit $fail
