#!/usr/bin/env bash
# Say and the menus of the application in front, end to end (ADR-0094 D-14; docs/specs/say.md section 5): the real Search and José, her models, the real curl and the
# real MenuBridge, offscreen, against stand-ins for Ollama (search_say.d/ollama.py) and for the menu bridge (search_menu.d/bridge.py). search_say_menu.d/probe.qml
# says sentences and runs one; then what each stand-in got is read: the menus went to the model only when the closed list had nothing, or a place for the window in
# front, and one choice reached the application. The model is offered the menus by the owner's decision (Q-187, `Say.MENUS_OFFERED`): a first run with that list empty, in a
# copy of Say.js, must send no menu at all.
# In a network namespace of its own when the machine allows one, so that the owner's Ollama is never asked; else on the machine's
# loopback when the port is free, else SKIP. No bus and no compositor. Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs curl python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: search_say_menu: $tool is not installed"; exit 0; }
done
lo=""
if [[ ${1:-} == inside ]]; then
  lo=lo
elif unshare --user --map-current-user --net true 2>/dev/null; then
  exec unshare --user --map-current-user --net --keep-caps bash "$0" inside
elif ! python3 -c 'import socket; socket.create_server(("127.0.0.1", 11434)).close()' 2>/dev/null; then
  echo "SKIP: search_say_menu: port 11434 is in use here and no network namespace is allowed"
  exit 0
fi
fail=0
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/search-say-menu.XXXXXX")
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
servers=""
cleanup() {
  for pid in $servers; do kill "$pid" 2>/dev/null || true; done
  rm -rf "$tmp" "$rt"
}
trap cleanup EXIT
mkdir -p "$tmp/cfg/search" "$tmp/home" "$tmp/config" "$tmp/state" "$tmp/data"
mkdir -m 700 "$tmp/cache"
for entry in shell/* shell/search/*; do
  case $entry in shell/shell.qml | shell/search | shell/search/SearchPanel.qml) ;; *) ln -s "$root/$entry" "$tmp/cfg/${entry#shell/}" ;; esac
done
# The panel needs a layer-shell backend (offscreen has none).
cp tests/shell/search_details/search/SearchPanel.qml "$tmp/cfg/search/"
cp tests/shell/search_say_menu.d/probe.qml "$tmp/cfg/shell.qml"

cat >"$tmp/answers.json" <<'J'
{
  "stop the snails": {"possible": false, "actions": []},
  "in the menus: stop the snails": {"command": "Edit > Snail Mode"},
  "dark and quit": {"possible": false, "actions": []},
  "in the menus: dark and quit": {"command": "none"},
  "leave the garden": {"possible": false, "actions": []},
  "in the menus: leave the garden": {"command": "File > Quit"},
  "open the letter": {"possible": false, "actions": []},
  "in the menus: open the letter": {"command": "File > Open Recent > secret divorce letter.odt"},
  "at work: dark mode please": {"possible": true, "actions": [{"action": "appearance", "value": "dark"}]},
  "two tabs side by side": {"possible": true, "actions": [{"action": "arrange", "value": "left-right", "app": ""}]},
  "in the menus: two tabs side by side": {"command": "Tabs > Rename Tab"},
  "at work: this window on the left": {"possible": true, "actions": [{"action": "place", "value": "left", "app": ""}]},
  "in the menus: at work: this window on the left": {"command": "none"},
  "zqx on the left": {"possible": true, "actions": [{"action": "place", "value": "left", "app": "zqx"}]},
  "never answered in menus": {"possible": false, "actions": []},
  "close the tab": {"possible": false, "actions": []},
  "in the menus: close the tab": {"command": "Tabs > Close Tab"},
  "rename the tab": {"possible": false, "actions": []},
  "in the menus: rename the tab": {"command": "Tabs > Rename Tab"}
}
J
python3 -I tests/shell/search_say.d/ollama.py "$tmp/seen" "$tmp/answers.json" $lo >"$tmp/ready1" 2>"$tmp/server.err" &
servers=$!
python3 -I tests/shell/search_menu.d/bridge.py "$rt/bridge.sock" "$tmp/told" >"$tmp/ready2" 2>>"$tmp/server.err" &
servers+=" $!"
for _ in {1..100}; do [[ -s $tmp/ready1 && -s $tmp/ready2 ]] && break; sleep 0.05; done
[[ -s $tmp/ready1 && -s $tmp/ready2 ]] || { cat "$tmp/server.err"; echo "FAIL: search_say_menu: a stand-in did not start"; exit 1; }

run() { # run OUT [VAR=VALUE]: the probe, its log in OUT
  local out=$1
  shift
  env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
    HOME="$tmp/home" GRASSFIELD_DEV=1 GRASSFIELD_LOCAL_MODEL=1 GRASSFIELD_MENU_BRIDGE_SOCKET="$rt/bridge.sock" GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" \
    GRASSFIELD_LANG=en LC_ALL=C.UTF-8 QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" XDG_RUNTIME_DIR="$rt" \
    XDG_CACHE_HOME="$tmp/cache" XDG_CONFIG_HOME="$tmp/config" XDG_STATE_HOME="$tmp/state" XDG_DATA_HOME="$tmp/data" XDG_DATA_DIRS="$tmp/data" PIPEWIRE_REMOTE=none \
    QT_QPA_PLATFORM=offscreen "$@" timeout 60 qs -p "$tmp/cfg" --no-color >"$out" 2>&1 || true
}
rm "$tmp/cfg/search/Say.js"
sed 's/^const MENUS_OFFERED = .*/const MENUS_OFFERED = [];/' shell/search/Say.js >"$tmp/cfg/search/Say.js"
! cmp -s shell/search/Say.js "$tmp/cfg/search/Say.js" || { echo "FAIL: search_say_menu: MENUS_OFFERED is not where it is looked for"; exit 1; }
run "$tmp/closed" SAY_MENU_CLOSED=1
if grep -q "search-say-menu: PASS" "$tmp/closed" && [[ $(grep -c . "$tmp/seen") == 1 ]] && ! grep -q "The menus:" "$tmp/seen"; then
  echo "PASS: search_say_menu: with the list closed, no menu is sent"
else
  echo "FAIL: search_say_menu: with the list closed: $(grep -o 'search-say-menu: .*' "$tmp/closed" | head -n 1 || true)"
  fail=1
fi
: >"$tmp/seen"
rm "$tmp/cfg/search/Say.js"
ln -s "$root/shell/search/Say.js" "$tmp/cfg/search/Say.js"
run "$tmp/out"
sleep 0.3 # the last closed connection reaches the log
if grep -q "search-say-menu: PASS" "$tmp/out"; then
  echo "PASS: search_say_menu: from the sentence to the command of the menus, and to the application"
else
  echo "FAIL: search_say_menu: $(grep -o 'search-say-menu: .*' "$tmp/out" | head -n 1 || true)"
  grep -v hyprland "$tmp/out" | tail -n 20
  fail=1
fi
if python3 -I - "$tmp/seen" shell/search/Say.js <<'PY'; then
import json, re, sys
seen = open(sys.argv[1], encoding="utf-8").read().splitlines()
bodies = [json.loads(line) for line in seen if line != "closed"]
first = [b for b in bodies if not b["prompt"].startswith("The menus:")]
menus = [b for b in bodies if b["prompt"].startswith("The menus:")]
start = re.search(r"MENU_INSTRUCTIONS = `([^`]*)`", open(sys.argv[2], encoding="utf-8").read()).group(1)
problems = []
asked = [b["prompt"].rsplit("The request: ", 1)[1] for b in menus]
said = ["stop the snails"] * 3 + ["dark and quit", "leave the garden", "open the letter", "two tabs side by side", "at work: this window on the left", "never answered in menus", "rename the tab", "close the tab", "close the tab", "rename the tab"]
if asked != said:
    problems.append("the sentences asked over the menus: %r" % asked)
if [b["prompt"] for b in first] != said[:6] + ["at work: dark mode please"] + said[6:8] + ["zqx on the left"] + said[8:] + ["stop the snails"]:
    problems.append("the sentences: %r" % [b["prompt"] for b in first])
if re.search("snail mode|divorce|tab", json.dumps([{k: v for k, v in b.items() if k != "prompt"} for b in first]), re.I):
    problems.append("a label is in the first request")
lines = ["File > New Snail", "File > Open Recent > secret divorce letter.odt", "Edit > Find Snail…", "Edit > Snail Mode", "Edit > Lock the Snails", "Tabs > Rename Tab", "Tabs > Close Tab"]
if menus[0]["prompt"] != "The menus:\n" + "\n".join(lines) + "\n\nThe request: stop the snails":
    problems.append("the menus: %r" % menus[0]["prompt"])
if any(b["system"] != start or b["model"] != "qwen3.5:4b" for b in menus) or any(b["format"]["properties"]["command"]["enum"] != ["none"] + lines for b in [menus[0]] + menus[3:7]):
    problems.append("not the request of Say.js")
if seen.count("closed") != 1:
    problems.append("Stop did not close the connection")
sys.exit("; ".join(problems) or 0)
PY
  echo "PASS: search_say_menu: the menus went to the model only when the closed list left room for them"
else
  echo "FAIL: search_say_menu: what Ollama got"
  fail=1
fi
if python3 -I - "$tmp/told" <<'PY'; then
import json, sys
told = [json.loads(line) for line in open(sys.argv[1], encoding="utf-8")]
chosen = [(m["window"], m["id"]) for m in told if m["type"] == "activate"]
sys.exit(0 if chosen == [("1a", 12)] else "chosen: %r" % chosen)
PY
  echo "PASS: search_say_menu: one choice reached the application, the one that was run"
else
  echo "FAIL: search_say_menu: what the application was told"
  fail=1
fi
if ! grep -rniE "divorce|snail|the tab" <(grep -v "search-say-menu: FAIL" "$tmp/out" "$tmp/closed") "$tmp/state" "$tmp/config" "$tmp/cache" "$rt"; then
  echo "PASS: search_say_menu: no label and no sentence is in the shell's log or in what it keeps"
else
  echo "FAIL: search_say_menu: a label or a sentence is kept"
  fail=1
fi
exit $fail
