#!/usr/bin/env bash
# Say end to end (ADR-0094 D-10; docs/specs/say.md): the real Search and José, her models, the real curl and the real services, offscreen, in a session
# that is not a dev one, over files, apps and a mixer of the test's own, against a stand-in for Ollama (search_say.d/ollama.py) on the only port
# the shell knows. search_say.d/probe.qml says sentences, reads the lists, runs one, undoes it and keeps another; then what Ollama got is read: the
# very request of Say.js with the sentence in it, and nothing of this computer.
# In a network namespace of its own when the machine allows one, so that the owner's Ollama is never asked; else on the machine's
# loopback when the port is free, else SKIP. No bus and no compositor. Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs curl python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: search_say: $tool is not installed"; exit 0; }
done
lo=""
if [[ ${1:-} == inside ]]; then
  lo=lo
elif unshare --user --map-current-user --net true 2>/dev/null; then
  exec unshare --user --map-current-user --net --keep-caps bash "$0" inside
elif ! python3 -c 'import socket; socket.create_server(("127.0.0.1", 11434)).close()' 2>/dev/null; then
  echo "SKIP: search_say: port 11434 is in use here and no network namespace is allowed"
  exit 0
fi
fail=0
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/search-say.XXXXXX")
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
server=""
cleanup() {
  [[ -z $server ]] || kill "$server" 2>/dev/null || true
  rm -rf "$tmp" "$rt"
}
trap cleanup EXIT
mkdir -p "$tmp/cfg/search" "$tmp/bin" "$tmp/home" "$tmp/config" "$tmp/state" "$tmp/data/applications"
mkdir -m 700 "$tmp/cache"
for entry in shell/* shell/search/*; do
  case $entry in shell/shell.qml | shell/search | shell/search/SearchPanel.qml) ;; *) ln -s "$root/$entry" "$tmp/cfg/${entry#shell/}" ;; esac
done
# The panel needs a layer-shell backend (offscreen has none).
cp tests/shell/search_details/search/SearchPanel.qml "$tmp/cfg/search/"
cp tests/shell/search_say.d/probe.qml "$tmp/cfg/shell.qml"
for tool in wpctl pactl pw-play gsettings hyprsunset hyprctl systemd-run systemctl nmcli bluetoothctl grassfield-nightshift localsearch plocate; do
  printf '#!/bin/sh\necho "%s $*" >>"%s/ran"\n' "$tool" "$tmp" >"$tmp/bin/$tool"
done
for app in Paper Papaya; do
  printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s/bin/open-%s\n' "$app" "$tmp" "$app" >"$tmp/data/applications/org.test.$app.desktop"
  printf '#!/bin/sh\necho "opened %s" >>"%s/ran"\n' "$app" "$tmp" >"$tmp/bin/open-$app"
done
chmod +x "$tmp"/bin/*
printf '{"version": 1, "appearance": "light"}\n' >"$tmp/config/grassfield.json"

cat >"$tmp/answers.json" <<'J'
{
  "at work: dark, louder and paper left": {"possible": true, "actions": [{"action": "appearance", "value": "dark"}, {"action": "volume", "value": "up"},
    {"action": "place", "value": "left", "app": "Paper"}]},
  "at work: open paper then this window left": {"possible": true, "actions": [{"action": "open", "value": "paper"}, {"action": "place", "value": "left", "app": ""}]},
  "two apps": {"possible": true, "actions": [{"action": "open", "value": "Zebra"}, {"action": "open", "value": "Pap"}, {"action": "arrange", "value": "left-right", "app": "Paper"}]},
  "at work: empty the trash": {"possible": false, "actions": []},
  "an unknown action": {"possible": true, "actions": [{"action": "appearance", "value": "dark"}, {"action": "shutdown", "value": "on"}]},
  "no json here": "Sure! Dark mode is on.",
  "work mode: dark": {"possible": true, "actions": [{"action": "appearance", "value": "dark"}]},
  "work mode: light": {"possible": true, "actions": [{"action": "appearance", "value": "light"}]}
}
J
python3 -I tests/shell/search_say.d/ollama.py "$tmp/seen" "$tmp/answers.json" $lo >"$tmp/ready" 2>"$tmp/server.err" &
server=$!
for _ in {1..100}; do [[ -s $tmp/ready ]] && break; sleep 0.05; done
[[ -s $tmp/ready ]] || { cat "$tmp/server.err"; echo "FAIL: search_say: the stand-in did not start"; exit 1; }

env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
  PATH="$tmp/bin:$PATH" HOME="$tmp/home" GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" GRASSFIELD_LANG=en LC_ALL=C.UTF-8 \
  QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" XDG_RUNTIME_DIR="$rt" XDG_CACHE_HOME="$tmp/cache" \
  XDG_CONFIG_HOME="$tmp/config" XDG_STATE_HOME="$tmp/state" XDG_DATA_HOME="$tmp/data" XDG_DATA_DIRS="$tmp/data" PIPEWIRE_REMOTE=none QT_QPA_PLATFORM=offscreen \
  timeout 60 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 || true
sleep 0.3 # the last closed connection reaches the log
if grep -q "search-say: PASS" "$tmp/out"; then
  echo "PASS: search_say: from the sentence to the list, Run, Undo All and Keep"
else
  echo "FAIL: search_say: $(grep -o 'search-say: .*' "$tmp/out" | head -n 1 || true)"
  grep -v hyprland "$tmp/out" | tail -n 20
  fail=1
fi
if python3 -I - "$tmp/seen" "$tmp/answers.json" shell/search/Say.js <<'PY'; then
import json, re, sys
seen = open(sys.argv[1], encoding="utf-8").read().splitlines()
bodies = [json.loads(line) for line in seen if line != "closed"]
says = [b for b in bodies if "format" in b]
known = set(json.load(open(sys.argv[2], encoding="utf-8"))) | {"never answered"}
start = re.search(r"INSTRUCTIONS = `([^$]*)", open(sys.argv[3], encoding="utf-8").read()).group(1)
problems = []
if {b["prompt"] for b in says} != known:
    problems.append("the sentences: %r" % sorted(b["prompt"] for b in says))
# Two requests: the first one, and the one with the actions in Grassfield's apps for a sentence that may be about them (Say.js `forApps`).
longer = [b for b in says if "\n- folder, " in b["system"]]
if {b["prompt"] for b in says if b not in longer} != {"at work: dark, louder and paper left", "at work: open paper then this window left", "work mode: dark", "work mode: light"}:
    problems.append("the sentences of the longer request: %r" % sorted({b["prompt"] for b in longer}))
for which in (longer, [b for b in says if b not in longer]):
    if len({json.dumps({k: v for k, v in b.items() if k != "prompt"}, sort_keys=True) for b in which}) != 1:
        problems.append("something else than the sentence changes from one request to the next")
if not says[0]["system"].startswith(start) or says[0]["model"] != "qwen3.5:4b" or "format" not in says[0]:
    problems.append("not the request of Say.js")
if re.search("papaya|a1|a2|/home|org[.]test", json.dumps([{k: v for k, v in b.items()} for b in says]), re.I):
    problems.append("something of this computer is in it")
brief = next(l for l in open("shell/search/LocalModel.js", encoding="utf-8") if l.startswith("const BRIEF = ")).split('"')[1]
if [b for b in bodies if "format" not in b] != [{"model": "qwen3.5:4b", "prompt": "no json here", "system": brief, "stream": True, "truncate": False, "shift": False, "think": False, "options": {"num_batch": 128}}]:
    problems.append("a question asked by itself")
if seen.count("closed") != 1:
    problems.append("Stop did not close the connection")
sys.exit("; ".join(problems) or 0)
PY
  echo "PASS: search_say: Ollama got the sentence and the closed list, nothing of this computer"
else
  echo "FAIL: search_say: what Ollama got"
  fail=1
fi
# The one list that opens an app was never run.
if ! grep -q "open-Pap\|opened" "$tmp/ran" 2>/dev/null; then
  echo "PASS: search_say: nothing ran that the person did not run"
else
  echo "FAIL: search_say: $(cat "$tmp/ran")"
  fail=1
fi
if ! grep -q "paper left\|work mode\|empty the trash" "$tmp/out"; then
  echo "PASS: search_say: no sentence is in the shell's log"
else
  echo "FAIL: search_say: a sentence is in the shell's log"
  fail=1
fi
exit $fail
