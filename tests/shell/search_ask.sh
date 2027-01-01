#!/usr/bin/env bash
# Ask end to end (ADR-0094, docs/specs/command-palette.md A2): the real Search, its LocalModel and the real curl, offscreen, against
# a stand-in for Ollama (search_ask.d/ollama.py) on the only port the shell knows, 11434. Then what the servers saw is read:
#   1 the probe's own checks (the row, José's answer as it comes, a question that follows another, Stop, folding, a lock, errors: search_ask.d/probe.qml);
#   2 each question reached Ollama as the model's name, the text, what was said before in that conversation, the fixed instruction (ADR-0123 D-12) and that it answers without reasoning first, and nothing else;
#   3 a proxy named by http_proxy, https_proxy, all_proxy and ~/.curlrc saw nothing;
#   4 a redirect was not followed: the place it named saw nothing;
#   5 Stop, a new conversation and a lock each closed the connection, which is what makes Ollama stop; folding José's panel did not;
#   10 chosen in Search, a question is answered there, beside the results, and goes on in José's panel (shell/jose/InSearch.qml);
#   9 without a choice of the person's, the model is one that passed Say's measure (docs/specs/say.md section 3), whatever its name.
# In a network namespace of its own when the machine allows one, so that the owner's Ollama is never asked; else on the machine's
# loopback when the port is free, else SKIP. Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs curl python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: search_ask: $tool is not installed"; exit 0; }
done
lo=""
if [[ ${1:-} == inside ]]; then
  lo=lo
elif unshare --user --map-current-user --net true 2>/dev/null; then
  exec unshare --user --map-current-user --net --keep-caps bash "$0" inside
elif ! python3 -c 'import socket; socket.create_server(("127.0.0.1", 11434)).close()' 2>/dev/null; then
  echo "SKIP: search_ask: port 11434 is in use here and no network namespace is allowed"
  exit 0
fi
fail=0
check() { if "$@"; then echo "PASS: search_ask: $desc"; else echo "FAIL: search_ask: $desc"; fail=1; fi; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/search-ask.XXXXXX")
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
server=""
cleanup() {
  [[ -z $server ]] || kill "$server" 2>/dev/null || true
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
cp tests/shell/search_ask.d/probe.qml "$tmp/cfg/shell.qml"
proxy=18935 elsewhere=18936
echo "proxy = \"http://127.0.0.1:$proxy\"" >"$tmp/home/.curlrc"
echo "location" >>"$tmp/home/.curlrc"
stand_in() { # NAME LOG: the stand-in for Ollama, under the name of a program
  : >"$tmp/ready"
  OLLAMA_STAND_IN=$1 python3 -I tests/shell/search_ask.d/ollama.py "$tmp/$2" "$proxy" "$elsewhere" $lo >"$tmp/ready" 2>"$tmp/server.err" &
  server=$!
  for _ in {1..100}; do [[ -s $tmp/ready ]] && return; sleep 0.05; done
  cat "$tmp/server.err"
  echo "FAIL: search_ask: the stand-in did not start"
  exit 1
}

p=http://127.0.0.1:$proxy
probe() { # PART OUT
  env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u DBUS_SESSION_BUS_ADDRESS -u no_proxy -u NO_PROXY \
    http_proxy=$p https_proxy=$p all_proxy=$p HTTP_PROXY=$p HTTPS_PROXY=$p ALL_PROXY=$p HOME="$tmp/home" \
    GRASSFIELD_DEV=1 GRASSFIELD_LOCAL_MODEL=1 GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" GRASSFIELD_LANG=en \
    GRASSFIELD_TRANSLATIONS_DIR="$root/.dev/translations" QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" \
    XDG_RUNTIME_DIR="$rt" XDG_CACHE_HOME="$tmp/cache" QT_QPA_PLATFORM=offscreen ASK_PART=$1 timeout 60 qs -p "$tmp/cfg" --no-color >"$tmp/$2" 2>&1 || true
}
# What José was told to keep (ADR-0127 D-5): it goes with a question to Ollama itself, and nowhere else.
echo '{"v":1,"items":[{"id":1,"text":"My sister is called Zqawa","at":1}]}' >"$tmp/state/jose-kept.json"
stand_in ollama seen
probe all out
sleep 0.3 # the last closed connection reaches the log
desc="1 the probe: $(grep -o 'search-ask: .*' "$tmp/out" | head -n 1 || true)"
check grep -q "search-ask: PASS" "$tmp/out"
grep -q "search-ask: PASS" "$tmp/out" || tail -n 20 "$tmp/out"
seen() { python3 -I - "$tmp/seen" "$1"; }
desc="2 each question is the model's name, the text, what was said before to that same model, the fixed instruction with what José was told to keep, and that it answers without reasoning first, nothing else"
check seen questions <<'PY'
import json, sys
entries = [json.loads(l) for l in open(sys.argv[1], encoding="utf-8")]
bodies = [json.loads(e["body"]) for e in entries if e["at"] == "ollama" and e["body"]]
text = lambda name: json.loads('"' + next(l for l in open("shell/search/LocalModel.js", encoding="utf-8") if l.startswith("const " + name + " = ")).split('"')[1] + '"')
brief = text("BRIEF") + text("KEPT") + "\n- My sister is called Zqawa"
want = ["what is a lake?", "slow one", "slow one", "slow two", "slow three", "redirect me", "memory please", "cut here", "reason about a lake", "never stops reasoning", "a tale of a lake"]
# The one that follows another takes what was said before along, and goes to the other address.
later = [(e["path"], json.loads(e["body"])) for e in entries if e["at"] == "ollama" and '"messages"' in e["body"]]
bodies = [b for b in bodies if "messages" not in b]
said = [("system", brief), ("user", "what is a lake?"), ("assistant", "Un lac est une étendue d’eau."), ("user", "and what is a river?")]
if later != [("/api/chat", {"model": "test:1b", "messages": [{"role": r, "content": c} for r, c in said], "stream": True, "truncate": False, "shift": False, "think": False, "options": {"num_batch": 128}})]:
    sys.exit("later: %r" % later)
if bodies != [{"model": "test:1b", "prompt": t, "system": brief, "stream": True, "truncate": False, "shift": False, "think": False, "options": {"num_batch": 128}} for t in want]:
    sys.exit("seen: %r" % bodies)
PY
desc="3 the proxy saw nothing"
check bash -c '[[ -s $1 ]] && ! grep -q "\"at\": \"proxy\"" "$1"' - "$tmp/seen"
desc="4 the place a redirect named saw nothing"
check bash -c '[[ -s $1 ]] && ! grep -q "\"at\": \"elsewhere\"" "$1"' - "$tmp/seen"
desc="5 Stop, a new conversation and a lock closed the connection"
check test "$(grep -c '"at": "closed"' "$tmp/seen")" = 4
desc="6 nothing of a question is in the shell's log"
check bash -c '! grep -E "what is a lake|slow (one|two|three)|cut here|Zqawa" "$1"' - "$tmp/out"
kill "$server" && wait "$server" 2>/dev/null || true
stand_in ollama seen-here
probe here out-here
kill "$server" && wait "$server" 2>/dev/null || true
desc="10 her answer in Search: $(grep -o 'search-ask: .*' "$tmp/out-here" | head -n 1 || true)"
check grep -q "search-ask: PASS" "$tmp/out-here"
grep -q "search-ask: PASS" "$tmp/out-here" || tail -n 20 "$tmp/out-here"
stand_in ssh seen-passed
probe passed out-passed
desc="7 a program that is not Ollama's and passes the questions on is named: $(grep -o 'search-ask: .*' "$tmp/out-passed" | head -n 1 || true)"
check grep -q "search-ask: PASS" "$tmp/out-passed"
grep -q "search-ask: PASS" "$tmp/out-passed" || tail -n 20 "$tmp/out-passed"
desc="8 what went through it: each question once, when it was chosen, and none that would have gone another way than was said"
check python3 -I - "$tmp/seen-passed" <<'PY'
import json, sys
bodies = [json.loads(e["body"]) for e in map(json.loads, open(sys.argv[1], encoding="utf-8")) if e["body"]]
seen = [b["prompt"] if "prompt" in b else b["messages"][-1]["content"] for b in bodies]
if "Zqawa" in json.dumps(bodies):
    sys.exit("what José keeps went through another program")
long = "a long question " + "that goes on " * 20 + "to its end"
# The summary and the question about the screen hold Grassfield's own words too: their text is looked for.
want = [long, "turn into socat", "a short one", "turn into ssh"]
if seen[:4] != want or len(seen) != 7 or "x x x x" not in seen[4] or seen[5] != "turn into socat" or long not in seen[6] or "Words of the screen" not in seen[6]:
    sys.exit("seen: %r" % seen)
PY
kill "$server" && wait "$server" 2>/dev/null || true
OLLAMA_STAND_IN_ALSO=able:1b,qwen3.5:4b stand_in ollama seen-measured
probe measured out-measured
desc="9 the model without a choice: $(grep -o 'search-ask: .*' "$tmp/out-measured" | head -n 1 || true)"
check grep -q "search-ask: PASS" "$tmp/out-measured"
grep -q "search-ask: PASS" "$tmp/out-measured" || tail -n 20 "$tmp/out-measured"
exit $fail
