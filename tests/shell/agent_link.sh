#!/usr/bin/env bash
# The channel of Act end to end (ADR-0094 D-6, docs/specs/act.md): the real AgentLink under the real Quickshell, offscreen, asked by
# packaging/bin/grassfield-mcp through the real `qs ipc` and by peers that do not behave (agent_link.d/drive.py says what is checked);
# then grassfield-mcp as the MCP server an agent starts (mcp.py).
# Nothing here can reach a real shell: XDG_RUNTIME_DIR is the test's own. Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
command -v qs >/dev/null || { echo "SKIP: agent_link: Quickshell (qs) is not installed"; exit 0; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/agent-link.XXXXXX")
# Short: a Unix socket's path holds 107 bytes at most (<runtime>/grassfield/agent/<32 hex>.sock).
base=${TMPDIR:-/tmp}
((${#base} + 13 + 55 <= 107)) || base=/tmp
rt=$(mktemp -d "$base/gfagt.XXXXXX")
shell=""
cleanup() {
  [[ -z $shell ]] || kill "$shell" 2>/dev/null || true
  rm -rf "$tmp" "$rt"
}
trap cleanup EXIT
chmod 700 "$rt"
mkdir -p "$tmp/cfg" "$tmp/state" "$tmp/config"
mkdir -m 700 "$tmp/cache"
for entry in shell/*; do
  [[ $(basename "$entry") == shell.qml ]] || ln -s "$root/$entry" "$tmp/cfg/$(basename "$entry")"
done
cp tests/shell/agent_link.d/probe.qml "$tmp/cfg/shell.qml"
common=(-u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u DBUS_SESSION_BUS_ADDRESS GRASSFIELD_DEV=1 GRASSFIELD_STATE_HOME="$tmp/state"
  GRASSFIELD_CONFIG_HOME="$tmp/config" GRASSFIELD_LANG=en XDG_RUNTIME_DIR="$rt" XDG_CACHE_HOME="$tmp/cache" QT_QPA_PLATFORM=offscreen)
env "${common[@]}" QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" PIPEWIRE_REMOTE=none \
  timeout 170 qs -p "$tmp/cfg" --no-color >"$tmp/out" 2>&1 &
shell=$!
for _ in {1..150}; do grep -q "agent-probe: ready" "$tmp/out" && break; sleep 0.1; done
grep -q "agent-probe: ready, agents off" "$tmp/out" || { tail -n 20 "$tmp/out"; echo "FAIL: agent_link: the probe shell did not come up"; exit 1; }
fail=0
env "${common[@]}" GRASSFIELD_SHELL_DIR="$tmp/cfg" timeout 80 python3 -I tests/shell/agent_link.d/drive.py "$root/packaging/bin/grassfield-mcp" "$tmp/config/grassfield.json" "$tmp/cfg" || fail=1
env "${common[@]}" GRASSFIELD_SHELL_DIR="$tmp/cfg" timeout 80 python3 -I tests/shell/agent_link.d/mcp.py "$root/packaging/bin/grassfield-mcp" "$tmp/config/grassfield.json" "$tmp/cfg" || fail=1
if grep -qiE "zqx|open the door" "$tmp/out"; then
  echo "FAIL: agent_link: the log holds what was asked, or by whom"
  fail=1
else
  echo "PASS: agent_link: nothing of a request is in the shell's log"
fi
((fail == 0)) || grep -v hyprland.ipc "$tmp/out" | tail -n 15
exit $fail
