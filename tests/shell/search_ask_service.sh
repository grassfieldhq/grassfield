#!/usr/bin/env bash
# A question to a service, end to end (ADR-0094 D-2 and D-3, docs/specs/ask-services.md): the real Search and the real grassfield-ask, offscreen, against
# stand-ins for the agent, systemd-run, systemctl and bubblewrap (ask_agent.d/). Then what the agent got is read:
#   1 the probe's own checks (off, the account, the row and where it goes, the answer, Stop, a lock, a limit, an agent with a tool: search_ask_service.d/probe.qml);
#   2 while it is off, the agent is not run at all;
#   3 the questions that were sent are those of the rows that were chosen, each on standard input and in no argument;
#   4 no agent is left after Stop and after a lock;
#   5 nothing of a question is in the shell's log.
# No real agent and no network: prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: search_ask_service: $tool is not installed"; exit 0; }
done
fail=0
check() { if "$@"; then echo "PASS: search_ask_service: $desc"; else echo "FAIL: search_ask_service: $desc"; fail=1; fi; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/search-ask-service.XXXXXX")
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
trap 'rm -rf "$tmp" "$rt"' EXIT
mkdir -p "$tmp/cfg/search" "$tmp/home" "$tmp/state" "$tmp/config" "$tmp/bin" "$tmp/managed"
mkdir -m 700 "$tmp/cache"
for entry in shell/* shell/search/*; do
  case $entry in shell/shell.qml | shell/search | shell/search/SearchPanel.qml) ;; *) ln -s "$root/$entry" "$tmp/cfg/${entry#shell/}" ;; esac
done
# The panel needs a layer-shell backend (offscreen has none).
cp tests/shell/search_details/search/SearchPanel.qml "$tmp/cfg/search/"
cp tests/shell/search_ask_service.d/probe.qml "$tmp/cfg/shell.qml"
cp tests/shell/ask_agent.d/{systemd-run,systemctl,bwrap} "$tmp/bin/"
for name in claude codex; do cp tests/shell/ask_agent.d/agent "$tmp/bin/$name"; done
python3 -I - "$root" "$tmp" <<'PY'
import json, os, re, sys
root, tmp = sys.argv[1:]
text = open(root + "/packaging/bin/grassfield-ask", encoding="utf-8").read()
for name, value in (("SYSTEMD_RUN", tmp + "/bin/systemd-run"), ("SYSTEMCTL", tmp + "/bin/systemctl"), ("BWRAP", tmp + "/bin/bwrap"), ("PLACES", (tmp + "/bin",)), ("MANAGED", {"claude": tmp + "/managed", "codex": tmp + "/managed"})):
    text, n = re.subn(r"(?m)^%s = .*$" % name, lambda _: "%s = %r" % (name, value), text)
    assert n == 1, name
with open(tmp + "/grassfield-ask", "w", encoding="utf-8") as f:
    f.write(text)
os.chmod(tmp + "/grassfield-ask", 0o755)
init = {"type": "system", "subtype": "init", "tools": [], "mcp_servers": []}
words = lambda t: {"type": "stream_event", "event": {"type": "content_block_delta", "delta": {"type": "text_delta", "text": t}}}
done = {"type": "result", "subtype": "success", "is_error": False, "result": ""}
claude, codex = (re.findall(r'"(--[a-z-]+)"', o) for o in re.findall(r"(?ms)^    options = \[.*?\]$", text))
off = re.findall(r'"([a-z_]+)"', re.search(r"(?ms)^    off = \[.*?\]$", text).group())
said = lambda t: {"type": "item.completed", "item": {"type": "agent_message", "text": t}}
json.dump({"told": {"exec --help": " ".join(codex + ["--disable"]), "login status": "Logged in using ChatGPT", "features list": "\n".join(n + " stable false" for n in off)},
           "events": [said("It is **grey**."), {"type": "turn.completed"}]}, open(tmp + "/bin/says-codex", "w", encoding="utf-8"))
json.dump({"told": {"--help": " ".join(claude), "auth status": json.dumps({"loggedIn": True, "apiProvider": "firstParty", "email": "a@b.example", "subscriptionType": "max"})},
           "events": [init, words("The **sky** "), words("is blue."), done],
           "by": {"slow one": {"events": [init, words("The")], "wait": 60},
                  "SAY": {"events": [init, words("```json\n"), words(json.dumps({"possible": True, "actions": [{"action": "appearance", "value": "dark"}, {"action": "folder", "value": "downloads"}]})), words("\n```"), done]},
                  "limit me": {"events": [init, {**done, "is_error": True, "result": "canary: your limit", "api_error_status": 429}], "code": 1},
                  "give it a tool": {"events": [{**init, "tools": ["Read"]}, words("x"), done]}}}, open(tmp + "/bin/says-claude", "w", encoding="utf-8"))
PY
: >"$tmp/bin/got"
# What José was told to keep never goes to a service (ADR-0127 D-5): what the agents got is read whole below.
echo '{"v":1,"items":[{"id":1,"text":"My sister is called Zqawa","at":1}]}' >"$tmp/state/jose-kept.json"
echo '{"version": 1, "jose": {"answersWith": "codex"}}' >"$tmp/config/grassfield.json"
env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u DBUS_SESSION_BUS_ADDRESS HOME="$tmp/home" \
  GRASSFIELD_DEV=1 GRASSFIELD_ASK_AGENT="$tmp/grassfield-ask" GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" GRASSFIELD_LANG=en \
  GRASSFIELD_TRANSLATIONS_DIR="$root/.dev/translations" QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" \
  XDG_RUNTIME_DIR="$rt" XDG_CACHE_HOME="$tmp/cache" QT_QPA_PLATFORM=offscreen timeout 90 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 || true
sleep 0.5
desc="1 the probe: $(grep -o 'search-ask-service: .*' "$tmp/out" | head -n 1 || true)"
check grep -q "search-ask-service: PASS" "$tmp/out"
grep -q "search-ask-service: PASS" "$tmp/out" || tail -n 20 "$tmp/out"
got() { python3 -I - "$tmp/bin/got" "$1"; }
desc="2 the agent is asked how it is once it is on, not before"
check bash -c 'grep -q "ask: claude: found" "$1" && [[ $(grep -c "auth" "$2") -ge 1 ]] && awk "/ask: claude: found/&&!f{f=NR} /ask: claude: ready/&&!r{r=NR} END{exit !(f && r > f)}" "$1"' - "$tmp/out" "$tmp/bin/got"
desc="3 the questions of the rows that were chosen, on standard input only"
check got questions <<'PY'
import json, re, sys
# Jose.js `about`: the text the person gave, marked, then the request.
ABOUT = "".join(re.findall(r'"((?:[^"\\]|\\.)*)"', re.search(r"(?ms)^function about.*?^}", open("shell/jose/Jose.js", encoding="utf-8").read()).group())).replace("\\n", "\n")
ABOUT = ABOUT.replace("<text>\n", "<text>\nSome selected words").replace("The request: ", "The request: translate it")
got = [json.loads(l) for l in open(sys.argv[1], encoding="utf-8")]
sent = [g["text"] for g in got if "text" in g]
# What José's request for actions holds: the closed list, the sentence and nothing of this computer.
says = [t for t in sent if "The request: get everything dark and show my downloads" in t]
if len(says) != 1 or not says[0].startswith("\nYou turn") or "\n- folder, " not in says[0] or re.search("/home|zqx|menus:", says[0]):
    sys.exit("the request for actions: %r" % says)
sent = ["\nSAY" if t in says else t for t in sent]
want = ["\n" + t for t in ("why is it blue?", "first line\nthe rest of it", ABOUT, "slow one", "slow one", "slow one", "limit me", "SAY", "give it a tool", "and now?")]
if sent != want or [g["name"] for g in got if "text" in g] != ["claude"] * 9 + ["codex"] or any(w.strip()[:60] in " ".join(g["args"]) for g in got for w in want + ["get everything dark and show my downloads"]):
    sys.exit("got: %r" % sent)
PY
desc="4 no agent is left"
left=$(pgrep -f "^/usr/bin/python3 -I $tmp/bin/c" || true)
check test -z "$left"
desc="5 nothing of a question is in the shell's log"
check bash -c '! grep -E "why is it blue|slow one|limit me|give it a tool|and now|Zqawa" "$1"' - "$tmp/out"
exit $fail
