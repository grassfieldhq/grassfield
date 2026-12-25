#!/usr/bin/env bash
# scripts/dev/nested-up.sh keeps the nested Hyprland out of the owner's user manager: it starts it with HYPRLAND_NO_SD_VARS=1
# so that Hyprland's shouldManageSdEnv() does not import the nested environment into systemd --user (the real session's
# portals then opened on the nested output), start hyprland-session.target, or stop graphical-session.target on exit.
# Behaviour, not source text: a throwaway repository holds copies of the script with stub icons.sh, Hyprland and hyprctl, and
# the fake Hyprland records the environment it received. Host-namespace cases skip inside the Claude Code sandbox.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"
# shellcheck source=../../scripts/dev/pidfile.sh
. "$root/scripts/dev/pidfile.sh"

if ! dev_host_namespace; then
  echo "SKIP: dev_nested_env: host-namespace case (sandboxed)"
  exit 0
fi

tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/nested-env.XXXXXX")
fake_pid=""
cleanup() {
  if [[ -n $fake_pid && $(cat "/proc/$fake_pid/comm" 2>/dev/null) == sleep ]]; then
    kill "$fake_pid" 2>/dev/null
  fi
  rm -rf "$tmp"
}
trap cleanup EXIT

repo=$tmp/repo
bin=$tmp/bin
home=$tmp/home
run=$tmp/run
mkdir -p "$repo/scripts/dev" "$repo/config/hypr" "$bin" "$home" "$run"
git init -q "$repo"
cp "$root/scripts/dev/nested-up.sh" "$root/scripts/dev/pidfile.sh" "$root/scripts/dev/devenv.sh" "$repo/scripts/dev/"
chmod +x "$repo/scripts/dev/nested-up.sh"
printf '#!/bin/sh\nexit 0\n' >"$repo/scripts/dev/icons.sh"
chmod +x "$repo/scripts/dev/icons.sh"

# Fake Hyprland: records its environment and its PID (as hyprctl publishes it), then stays alive as a plain sleep.
cat >"$bin/Hyprland" <<'EOF'
#!/bin/sh
printf '%s\n' "$$" >"$FAKE_NESTED_PIDFILE"
env >"$FAKE_NESTED_ENV"
exec sleep 60
EOF
cat >"$bin/hyprctl" <<'EOF'
#!/bin/sh
if [ "$1" = "instances" ]; then
  pid=$(cat "$FAKE_NESTED_PIDFILE")
  printf '[{"instance":"fake-nested-1","time":1,"pid":%s,"wl_socket":"wayland-fake"}]\n' "$pid"
  exit 0
fi
exit 1
EOF
chmod +x "$bin/Hyprland" "$bin/hyprctl"

fails=0
pass() { echo "PASS: dev_nested_env: $1"; }
fail() { echo "FAIL: dev_nested_env: $1"; fails=$((fails + 1)); }

if out=$(env -i PATH="$bin:/usr/local/bin:/usr/bin:/bin" HOME="$home" XDG_RUNTIME_DIR="$run" \
    HYPRLAND_INSTANCE_SIGNATURE=owner-main WAYLAND_DISPLAY=wayland-main \
    FAKE_NESTED_PIDFILE="$tmp/nested.pid" FAKE_NESTED_ENV="$tmp/nested.env" \
    bash "$repo/scripts/dev/nested-up.sh" 2>&1); then
  pass "nested-up.sh starts the stub compositor"
else
  fail "nested-up.sh failed: $out"
fi

if [[ -s $tmp/nested.env ]] && grep -qx 'HYPRLAND_NO_SD_VARS=1' "$tmp/nested.env"; then
  pass "the nested Hyprland is started with HYPRLAND_NO_SD_VARS=1"
else
  fail "the nested Hyprland does not have HYPRLAND_NO_SD_VARS=1"
fi

if [[ -s $tmp/nested.pid ]]; then
  fake_pid=$(<"$tmp/nested.pid")
  if [[ $fake_pid =~ ^[0-9]+$ ]] && [[ $(cat "/proc/$fake_pid/comm" 2>/dev/null) == sleep ]]; then
    pass "the stub Hyprland is running for the cleanup"
  else
    fail "the stub Hyprland PID is not a live sleep"
    fake_pid=""
  fi
fi

exit $((fails > 0))
