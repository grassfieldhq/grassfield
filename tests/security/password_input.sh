#!/usr/bin/env bash
# What an input method is told about the fields that hold a secret (docs/specs/security.md, "Password fields"; ui/i18n/inputsecrets.h).
# A client with the product's own fields runs under a small compositor that speaks text-input-v3 (password_input.d), Qt asked for the
# Wayland input method as in the session (packaging/uwsm/env-grassfield), and its protocol trace is read:
#   - an ordinary field gives its text (the positive control: the trace shows what is looked for);
#   - a password field, with dots or shown as typed, and a sheet's own field give no text, no position, a caret that does not move, and
#     the content type "hidden, sensitive";
#   - without the native module the same fields give their text: the filter is what keeps it.
# Then every program of the tree that makes a QML engine calls the filter. SKIP without qml6 or Qt's compositor module.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
here=$root/tests/security/password_input.d
fail=0
pass() { echo "PASS: password input $*"; }
bad() { echo "FAIL: password input $*"; fail=1; }

# Every main() that shows QML, and the shell's plugin.
while IFS= read -r file; do
  if grep -q 'GrassfieldInput::keepSecrets()' "$root/$file"; then pass "$file keeps the secrets"; else bad "$file makes a QML engine without GrassfieldInput::keepSecrets()"; fi
done < <(cd "$root" && { grep -rlE 'QQmlApplicationEngine|QQuickView|QQmlEngine>? *\(' --include=main.cpp apps bridges packaging; echo ui/i18n/plugin.cpp; } | sort -u)

qml=$(command -v qml6 || echo /usr/lib/qt6/bin/qml)
if [[ ! -x $qml || ! -d /usr/lib/qt6/qml/QtWayland/Compositor ]]; then
  echo "SKIP: password input needs qml6 and QtWayland.Compositor"
  exit $fail
fi
"$root/ui/i18n/build-direct.sh" >/dev/null || { bad "the native module did not build"; exit 1; }

tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/password-input.XXXXXX")
pid=
trap '[[ -z $pid ]] || kill "$pid" 2>/dev/null; rm -rf "$tmp"' EXIT
mkdir -m 700 "$tmp/run"
export XDG_RUNTIME_DIR=$tmp/run QT_QUICK_BACKEND=software QML_DISABLE_DISK_CACHE=1
unset WAYLAND_DISPLAY WAYLAND_SOCKET DISPLAY
QT_QPA_PLATFORM=offscreen "$qml" "$here/compositor.qml" >"$tmp/compositor.log" 2>&1 &
pid=$!
for _ in $(seq 1 150); do [[ -S $tmp/run/gf-password-input ]] && break; sleep 0.1; done
[[ -S $tmp/run/gf-password-input ]] || { bad "the compositor did not start: $(tail -3 "$tmp/compositor.log")"; exit 1; }

# run <client.qml> <trace>
run() {
  QT_FORCE_STDERR_LOGGING=1 QT_IM_MODULES='wayland;fcitx' QT_IM_MODULE=fcitx WAYLAND_DEBUG=1 QT_QPA_PLATFORM=wayland WAYLAND_DISPLAY=gf-password-input \
    timeout 60 "$qml" -I "$root/.dev/build/qml" -I "$root/ui" "$1" 2>&1 | grep -aE 'STEP |zwp_text_input_v3' >"$2"
}
# read.py <trace>: for each step, what the client said: texts, content types, caret rectangles.
cat >"$tmp/read.py" <<'PY'
import json, re, sys
steps, now = {}, None
for line in open(sys.argv[1], encoding="utf-8", errors="replace"):
    if m := re.search(r"STEP (\w+)", line):
        now = steps.setdefault(m.group(1), {"texts": [], "types": [], "carets": [], "opened": []})
    elif now is None:
        continue
    elif m := re.search(r'set_surrounding_text\("(.*)", (-?\d+), (-?\d+)\)', line):
        now["texts"].append([m.group(1), int(m.group(2)), int(m.group(3))])
    elif m := re.search(r"set_content_type\((\d+), (\d+)\)", line):
        now["types"].append(int(m.group(1)))
        now["opened"] = [o + ["type"] for o in now["opened"]]
    elif "enable()" in line:
        now["opened"].append([])
    elif re.search(r"zwp_text_input_v3\S*\.commit\(\)", line):
        now["opened"] = [o + ["commit"] for o in now["opened"]]
    elif m := re.search(r"set_cursor_rectangle\(([^)]*)\)", line):
        now["carets"].append(m.group(1))
print(json.dumps(steps))
PY
ask() { python3 -I -c "import json,sys; s=json.load(open(sys.argv[1])); sys.exit(0 if ($2) else 1)" "$1"; }

run "$here/client.qml" "$tmp/trace"
python3 -I "$tmp/read.py" "$tmp/trace" >"$tmp/steps.json"
ask "$tmp/steps.json" "'end' in s" && pass "the client went through every field" || bad "the client did not finish: $(tail -3 "$tmp/trace")"
ask "$tmp/steps.json" "s['ordinary']['texts'][-1] == ['bonjour', 7, 7] and s['again']['texts'][-1] == ['bonjoursoir', 11, 11]" \
  && pass "an ordinary field gives its text, before and after a password" || bad "an ordinary field: $(<"$tmp/steps.json")"
for step in password shown settings checked back; do
  ask "$tmp/steps.json" "all(t == ['', 0, 0] for t in s['$step']['texts'])" && pass "$step: no text and no position" || bad "$step: $(<"$tmp/steps.json")"
  # One place at most: the field's own, when it takes the focus.
  ask "$tmp/steps.json" "len(set(s['$step']['carets'])) <= 1" && pass "$step: the caret does not move" || bad "$step: the caret moves: $(<"$tmp/steps.json")"
done
# The protocol forgets a field that closes: each time one opens, it is said to be a password before anything is committed. Hidden text (64)
# and sensitive data (128), no completion, spell check or capitals (1, 2, 4).
for step in password shown settings closing checked back; do
  ask "$tmp/steps.json" "all(o[:2] == ['type', 'commit'] for o in s['$step']['opened']) and all(t & 199 == 192 for t in s['$step']['types'])" \
    && pass "$step: a field that opens says that it is a password" || bad "$step: $(<"$tmp/steps.json")"
done
ask "$tmp/steps.json" "sum(len(s[k]['opened']) for k in ('password', 'shown', 'settings', 'closing', 'back')) >= 5" \
  && pass "every one of these fields opened" || bad "fields opened: $(<"$tmp/steps.json")"

grep -v '^import Grassfield.I18n$' "$here/client.qml" >"$tmp/client.qml"
run "$tmp/client.qml" "$tmp/trace"
python3 -I "$tmp/read.py" "$tmp/trace" >"$tmp/steps.json"
ask "$tmp/steps.json" "s['password']['texts'][-1][0] == 'mot2passe'" && pass "control: without the filter the trace shows the text" \
  || bad "control: the trace shows no text without the filter: $(<"$tmp/steps.json")"
exit $fail
