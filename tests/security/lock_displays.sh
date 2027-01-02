#!/usr/bin/env bash
# The password typed at the lock is one, whatever the display (docs/specs/security.md, "Several displays"; visual audit of January 2027,
# VQ-060): lock_displays.d/displays.qml shows the lock's real view twice, in two windows offscreen, and moves the keyboard between them. Then
# the wiring of Lock.qml, which holds the session lock and is never loaded here, and mutants of the three files, each of which must fail.
# Plain shell test: PASS/FAIL lines, non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"
unset QT_QPA_PLATFORMTHEME
command -v qs >/dev/null || { echo "SKIP: lock_displays needs Quickshell (qs)"; exit 0; }
mkdir -p .dev
tmp=$(mktemp -d "$root/.dev/lock-displays.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
pass() { echo "PASS: lock displays $*"; }
bad() { echo "FAIL: lock displays $*"; fail=1; }

# tree <dir> [<file> <find> <replace>]: a configuration with the scene as shell.qml; with a mutation, on copies of shell/ and ui/.
tree() {
  local dir=$1
  mkdir -p "$dir"/{runtime,home/config}
  chmod 700 "$dir/runtime"
  cp -a shell "$dir/cfg"
  cp -a ui "$dir/ui"
  ln -s "$root/branding" "$dir/branding"
  rm -f "$dir/cfg/security.qml"
  cp tests/security/lock_displays.d/displays.qml "$dir/cfg/shell.qml"
  [[ $# -eq 1 ]] || python3 -I - "$dir/$2" "$3" "$4" <<'PY'
import sys
path, old, new = sys.argv[1:4]
text = open(path).read()
if text.count(old) != 1:
    sys.exit(3)
open(path, "w").write(text.replace(old, new))
PY
}

run() { # <dir>
  env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u DISPLAY -u DBUS_SESSION_BUS_ADDRESS -u GRASSFIELD_SESSION \
    -u GRASSFIELD_VISUAL_FIXTURES GRASSFIELD_DEV=1 HOME="$1/home" XDG_RUNTIME_DIR="$1/runtime" XDG_CACHE_HOME="$1/home/.cache" \
    XDG_CONFIG_HOME="$1/home/.config" XDG_DATA_HOME="$1/home/.local/share" XDG_STATE_HOME="$1/home/.local/state" \
    GRASSFIELD_STATE_HOME="$1/home/state" GRASSFIELD_CONFIG_HOME="$1/home/config" QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
    QML_IMPORT_PATH="$1/ui:$root/.dev/build/qml" GRASSFIELD_LANG=en timeout 60 qs -p "$1/cfg" --no-color >"$1/log" 2>&1 || true
}

tree "$tmp/real"
run "$tmp/real"
while IFS= read -r line; do
  if [[ $line == PASS* ]]; then pass "${line#PASS }"; else bad "${line#FAIL }"; fi
done < <(grep -oE 'displays: (PASS|FAIL) .*' "$tmp/real/log" | cut -d' ' -f2-)
grep -q 'displays: DONE' "$tmp/real/log" || { bad "the scene did not finish"; sed -n '1,30p' "$tmp/real/log"; }
if python3 -I tests/ci/qml_warnings.py <"$tmp/real/log"; then pass "no QML runtime error"; else bad "QML runtime errors"; fi

# Lock.qml: one LockTyping, given to the view of every surface and told when a view goes.
lock=shell/security/lock/Lock.qml
if [[ $(grep -cE '^    LockTyping \{' $lock) == 1 ]] && grep -qE '^ +typing: lockTyping$' $lock && grep -qE '^ +lockTyping\.gone\(view\);$' $lock; then
  pass "every surface of the lock has the one LockTyping"
else
  bad "Lock.qml does not give its surfaces the one LockTyping"
fi

mutant() { # <name> <file> <find> <replace>
  local dir=$tmp/$1
  tree "$dir" "$2" "$3" "$4" || { bad "mutant $1 does not apply (stale)"; return; }
  run "$dir"
  if grep -q 'displays: FAIL' "$dir/log"; then pass "mutant $1 caught"; else bad "mutant $1 survived"; fi
  rm -rf "$dir"
}
pids=()
( fail=0; mutant stays cfg/security/lock/LockTyping.qml "            before.handTyped(view);" "            root.view = view;"; exit $fail ) & pids+=($!)
( fail=0; mutant kept-in-both ui/Grassfield/Ui/PasswordField.qml $'        input.clear();\n        field.receive(secret);' "        field.receive(secret);"; exit $fail ) & pids+=($!)
( fail=0; mutant disabled-field ui/Grassfield/Ui/PasswordField.qml "field === root || !field.enabled || field.busy" "field === root"; exit $fail ) & pids+=($!)
( fail=0; mutant wake-letter cfg/security/lock/LockView.qml "            view.awaitAfterWake();" "            view.focusField();"; exit $fail ) & pids+=($!)
( fail=0; mutant wake-key cfg/security/lock/LockView.qml "            view.wakeKeySeen(root.wakeKey);" "            view.clear();"; exit $fail ) & pids+=($!)
for pid in "${pids[@]}"; do wait "$pid" || fail=1; done
pids=()
( fail=0; mutant focus cfg/security/lock/LockView.qml $'            return;\n        // Return is the field\'s again, whatever control of that view had the focus before.\n        view.focusField();' "            return;"; exit $fail ) & pids+=($!)
( fail=0; mutant refused-letter cfg/security/lock/LockView.qml "        if (!field.moveTo(view.passwordField))" $'        const woke = wakeLetter.running;\n        wakeLetter.stop();\n        if (!field.moveTo(view.passwordField) && !woke)'; exit $fail ) & pids+=($!)
( fail=0; mutant never-forgotten cfg/security/lock/LockTyping.qml $'        if (root.view === view)\n            root.view = null;' "        return;"; exit $fail ) & pids+=($!)
for pid in "${pids[@]}"; do wait "$pid" || fail=1; done
exit $fail
