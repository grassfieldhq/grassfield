#!/usr/bin/env bash
# A found file asked about, end to end (ADR-0094 D-13, docs/specs/text-commands.md section 7): the real Search, LocalModel and the real curl,
# offscreen, against stand-ins for the confined reader (search_file.d/reader; the real one: tests/unit/portal/tst_documenttext.cpp) and
# Ollama (search_ask.d/ollama.py). Then what each was asked is read: the reader the file that was chosen and nothing else, the model the
# passages that were shown and never the file's name or place.
# In a network namespace of its own when the machine allows one, so that the owner's Ollama is never asked; else on the machine's
# loopback when the port is free, else SKIP. Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs curl python3 find; do
  command -v "$tool" >/dev/null || { echo "SKIP: search_file: $tool is not installed"; exit 0; }
done
lo=""
if [[ ${1:-} == inside ]]; then
  lo=lo
elif unshare --user --map-current-user --net true 2>/dev/null; then
  exec unshare --user --map-current-user --net --keep-caps bash "$0" inside
elif ! python3 -c 'import socket; socket.create_server(("127.0.0.1", 11434)).close()' 2>/dev/null; then
  echo "SKIP: search_file: port 11434 is in use here and no network namespace is allowed"
  exit 0
fi
fail=0
check() { if "$@"; then echo "PASS: search_file: $desc"; else echo "FAIL: search_file: $desc"; fail=1; fi; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/search-file.XXXXXX")
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
server=""
cleanup() {
  for pid in $server; do kill "$pid" 2>/dev/null || true; done
  rm -rf "$tmp" "$rt"
}
trap cleanup EXIT
mkdir -p "$tmp/cfg/search" "$tmp/home" "$tmp/state" "$tmp/config" "$tmp/files/Private Matters"
mkdir -m 700 "$tmp/cache"
for name in "lease.pdf" "lease note.txt" "lease long.txt" "lease scan.pdf" "lease lies.pdf" "lease hold.pdf" "lease locked.pdf" "lease odd.odt" "lease gone.md" "lease bad.docx" "lease photo.png"; do
  : >"$tmp/files/Private Matters/$name"
done
for entry in shell/* shell/search/*; do
  case $entry in shell/shell.qml | shell/search | shell/search/SearchPanel.qml) ;; *) ln -s "$root/$entry" "$tmp/cfg/${entry#shell/}" ;; esac
done
# The panel needs a layer-shell backend (offscreen has none).
cp tests/shell/search_details/search/SearchPanel.qml "$tmp/cfg/search/"
cp tests/shell/search_file.d/probe.qml "$tmp/cfg/shell.qml"

proxy=18945 elsewhere=18946
python3 -I tests/shell/search_ask.d/ollama.py "$tmp/seen" "$proxy" "$elsewhere" $lo >"$tmp/ready" 2>"$tmp/server.err" &
server=$!
for _ in {1..100}; do [[ -s $tmp/ready ]] && break; sleep 0.05; done
[[ -s $tmp/ready ]] || { cat "$tmp/server.err"; echo "FAIL: search_file: the stand-in did not start"; exit 1; }
p=http://127.0.0.1:$proxy
env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u no_proxy -u NO_PROXY http_proxy=$p https_proxy=$p all_proxy=$p HTTP_PROXY=$p HTTPS_PROXY=$p \
  ALL_PROXY=$p DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent HOME="$tmp/home" GRASSFIELD_DEV=1 \
  GRASSFIELD_LOCAL_MODEL=1 GF_FILE_SEEN="$tmp/read" GRASSFIELD_DOCUMENT_TEXT="$root/tests/shell/search_file.d/reader" GRASSFIELD_SEARCH_ROOT="$tmp/files" \
  GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" \
  GRASSFIELD_LANG=en LC_ALL=C.UTF-8 QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" XDG_RUNTIME_DIR="$rt" \
  XDG_CACHE_HOME="$tmp/cache" PIPEWIRE_REMOTE=none QT_QPA_PLATFORM=offscreen timeout 90 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 || true
sleep 0.3 # the last closed connection reaches the log
desc="1 the probe: $(grep -o 'search-file: .*' "$tmp/out" | head -n 1 || true)"
check grep -q "search-file: PASS" "$tmp/out"
grep -q "search-file: PASS" "$tmp/out" || grep -v hyprland.ipc "$tmp/out" | tail -n 20
seen() { python3 -I - "$1"; }
desc="2 the reader was asked for each file that was chosen, once, and the one still at work was stopped by the lock"
check seen "$tmp/read" <<'PY'
import json, sys
said = [json.loads(line) for line in open(sys.argv[1], encoding="utf-8")]
want = [["--document-text", "lease " + n] for n in ("note.txt", "long.txt", "locked.pdf", "odd.odt", "scan.pdf", "gone.md", "lies.pdf", "bad.docx", "hold.pdf")]
want.insert(1, ["--document-text", "lease.pdf"])
if said != want + ["stopped"]:
    sys.exit("read: %r" % said)
PY
desc="3 each request holds the passages that were shown and the question, nothing else"
check seen "$tmp/seen" <<'PY'
import json, sys
entries = [json.loads(l) for l in open(sys.argv[1], encoding="utf-8")]
bodies = [json.loads(e["body"]) for e in entries if e["at"] == "ollama" and e["body"]]
rent = "Dear all,\nThe rent of the house is 640 € a month, and it is due on the fifth. $(id) <b>x</b>"
want = ["Question: how much is the rent\n", "Summarize", "Question: cite it: what is the deposit?\n", "Question: Snail?\n"]
if len(bodies) != len(want):
    sys.exit("requests: %r" % bodies)
for b, what in zip(bodies, want):
    if b != {"prompt": b["prompt"], "stream": True, "truncate": False, "shift": False, "think": False, "model": "test:1b", "options": {"num_ctx": b["options"]["num_ctx"]}}:
        sys.exit("seen: %r" % b)
    if b["prompt"].count(what) != 1 or b["prompt"].count("<text>\n") != 1 or len(b["prompt"]) > 7500:
        sys.exit("prompt: %r" % b["prompt"])
    if "lease" in b["prompt"] or "Private" in b["prompt"]:
        sys.exit("its name: %r" % b["prompt"])
if "<text>\n<passage 1>\n" + rent + "\n</passage 1>\n</text>\n" not in bodies[0]["prompt"] or "<text>\n" + rent + "\n</text>\n" not in bodies[1]["prompt"]:
    sys.exit("the text: %r" % [b["prompt"] for b in bodies[:2]])
if "\nThe deposit\nA deposit of 1 280 € is paid on the first day." not in bodies[2]["prompt"] or "Clause 30.8" in bodies[2]["prompt"]:
    sys.exit("the passages: %r" % bodies[2]["prompt"])
PY
desc="4 the proxy and any other place saw nothing"
check bash -c '[[ -s $1 ]] && ! grep -qE "\"at\": \"(proxy|elsewhere)\"" "$1"' - "$tmp/seen"
desc="5 nothing of a file is in the shell's log or its folders"
check bash -c '! grep -rE "Dear all|deposit|how much is" "$@"' - "$tmp/out" "$tmp/state" "$tmp/config" "$tmp/cache" "$rt"
exit $fail
