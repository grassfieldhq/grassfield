#!/usr/bin/env bash
# Stability audit of 2026-11-30, G5, offscreen: a resume the sleep inhibitor's PrepareForSleep watcher never saw. The inhibitor
# is released before a sleep and taken again only when the resume is handled, so a missed PrepareForSleep(false) used to leave
# the session without it (and without a lock before the next sleep) for good. tests/security/sleep_resume.d/probe.qml starts
# the REAL SleepInhibitor and Lock (a dev session, stubs first on PATH, no compositor, no system bus):
#   gdbus    prints the subscription line, then PrepareForSleep(true), then nothing (the resume is missed)
#   busctl   answers logind's PreparingForSleep: "b true" for the first STUB_TRUE questions, then "b false"
#   setpriv  runs the command after "--"
# Cases:
#   missed   STUB_TRUE=1: the resume is handled from logind's answers (two "false" in a row, 5 s apart), once, and the module
#            no longer believes the computer sleeps
#   asleep   STUB_TRUE=1000 (logind still prepares for sleep): nothing is handled
#   control  a copy of SleepInhibitor.qml without the PreparingForSleep check (the code before G5) must stay asleep in `missed`
# Plain shell test: PASS/FAIL lines, non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"
unset QT_QPA_PLATFORMTHEME
command -v qs >/dev/null || { echo "SKIP: sleep_resume needs Quickshell (qs): NOT VERIFIED"; exit 0; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/sleep-resume.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
ui/i18n/build-direct.sh >/dev/null
scripts/dev/i18n-build.sh >/dev/null
fail=0
pass() { echo "PASS: sleep resume $*"; }
bad() { echo "FAIL: sleep resume $*"; fail=1; }

stubs=$tmp/stubs
mkdir -p "$stubs"
cat >"$stubs/gdbus" <<'SH'
#!/bin/sh
echo "Monitoring signals on object /org/freedesktop/login1 owned by org.freedesktop.login1"
echo "The name org.freedesktop.login1 is owned by :1.2"
sleep 1
echo "/org/freedesktop/login1: org.freedesktop.login1.Manager.PrepareForSleep (true,)"
exec sleep 600
SH
cat >"$stubs/busctl" <<'SH'
#!/bin/sh
case "$*" in
  *PreparingForSleep*)
    n=$(($(cat "$STUB_COUNT" 2>/dev/null || echo 0) + 1))
    echo "$n" >"$STUB_COUNT"
    if [ "$n" -le "$STUB_TRUE" ]; then echo "b true"; else echo "b false"; fi
    ;;
  *) exit 1 ;;
esac
SH
printf '#!/bin/sh\nwhile [ $# -gt 0 ] && [ "$1" != "--" ]; do shift; done\nshift\nexec "$@"\n' >"$stubs/setpriv"
chmod +x "$stubs"/*

make_cfg() { # <dir> [control]
  local dir=$1 entry name
  mkdir -p "$dir"
  for entry in shell/*; do
    name=$(basename "$entry")
    if [[ $name == shell.qml ]]; then
      continue
    elif [[ $name == security && ${2:-} == control ]]; then
      cp -a "$root/$entry" "$dir/security"
    else
      ln -s "$root/$entry" "$dir/$name"
    fi
  done
  cp tests/security/sleep_resume.d/probe.qml "$dir/shell.qml"
  if [[ ${2:-} == control ]]; then
    python3 -I - "$dir/security/idle/SleepInhibitor.qml" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = "            if (!preparingQuery.running)\n                preparingQuery.running = true;\n"
assert s.count(old) == 1
open(p, "w").write(s.replace(old, "            return;\n"))
PY
  fi
}

run() { # <name> <STUB_TRUE> <seconds> <cfg>: sets $out
  local work=$tmp/$1
  mkdir -p "$work/rt" "$work/home" "$work/state" "$work/config" "$work/cache"
  chmod 700 "$work/rt"
  out=$(env -u WAYLAND_DISPLAY -u DISPLAY -u DBUS_SESSION_BUS_ADDRESS -u GRASSFIELD_SESSION -u GRASSFIELD_DEV_ALLOW_PAM \
    -u GRASSFIELD_VISUAL_FIXTURES GRASSFIELD_DEV=1 PATH="$stubs:$PATH" HOME="$work/home" SLEEP_RESUME_SECONDS="$3" \
    STUB_TRUE="$2" STUB_COUNT="$work/count" GRASSFIELD_STATE_HOME="$work/state" GRASSFIELD_CONFIG_HOME="$work/config" \
    HYPRLAND_INSTANCE_SIGNATURE=gf-sleep-resume XDG_RUNTIME_DIR="$work/rt" XDG_CACHE_HOME="$work/cache" QT_QPA_PLATFORM=offscreen \
    QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml" GRASSFIELD_LANG=en GRASSFIELD_TRANSLATIONS_DIR="$root/.dev/translations" \
    timeout 60 qs -p "$4" --no-color 2>&1) || true
  printf '%s\n' "$out" >"$work/log"
}
slept() { grep -q "sleep-resume: sleeping true" <<<"$out"; }

make_cfg "$tmp/cfg"
make_cfg "$tmp/cfg-control" control

run missed 1 22 "$tmp/cfg"
if slept && grep -q "sleep-resume: done sleeping false resumed 1" <<<"$out" &&
  grep -q "logind no longer prepares for sleep, but no resume was seen" <<<"$out"; then
  pass "missed: a resume the watcher never saw is handled from logind's PreparingForSleep (two answers \"false\"), once"
else
  bad "missed: $(grep -E 'sleep-resume|grassfield-idle' <<<"$out" | head -n 8)"
fi
run asleep 1000 13 "$tmp/cfg"
if slept && grep -q "sleep-resume: done sleeping true resumed 0" <<<"$out" && [[ $(cat "$tmp/asleep/count" 2>/dev/null || echo 0) -ge 2 ]]; then
  pass "asleep: while logind still prepares for sleep, logind is asked and nothing is handled"
else
  bad "asleep: $(grep -E 'sleep-resume|grassfield-idle' <<<"$out" | head -n 8)"
fi
cat "$tmp"/missed/log "$tmp"/asleep/log | python3 -I tests/ci/qml_warnings.py && pass "no QML runtime error" || bad "QML runtime errors"
run control 1 22 "$tmp/cfg-control"
if slept && grep -q "sleep-resume: done sleeping true resumed 0" <<<"$out"; then
  pass "control (no PreparingForSleep check: the code before G5) stays asleep for good: caught"
else
  bad "control survived: $(grep -E 'sleep-resume|grassfield-idle' <<<"$out" | head -n 8)"
fi
exit "$fail"
