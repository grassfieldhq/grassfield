#!/usr/bin/env bash
# The sentences of the security process and of the login screen are in the language of the session whoever calls the function that
# writes them (audit of 2026-12-24, A1-05: in a French session the Vault's sheet said "Password strength: none" and "The passwords do
# not match…"). Quickshell loads them by qs:@/… addresses, which qsTr() cannot use as a context: in a function called by a control of
# Grassfield.Ui (a local address) the sentence was looked up in the control's context, where it is not. Each file names its own context
# (`pragma Translator`), which Qt 6.12 keeps only beside a property bound to a qsTr(): the static check below holds every file to both.
# Offscreen, this tree's Grassfield.I18n plugin and French catalog, the real SecretSheetModel.qml and a file of its own, called from the
# config itself and from a Button of Grassfield.Ui.
# SKIP without lrelease. Plain shell test: PASS/FAIL lines, non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"
unset QT_QPA_PLATFORMTHEME
if [[ ! -x /usr/lib/qt6/bin/lrelease ]]; then
  echo "SKIP: translation context: lrelease missing: NOT VERIFIED"
  exit 0
fi
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/translation-context.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir -p -m 700 "$tmp/runtime" "$tmp/cache"
mkdir -p "$tmp/home" "$tmp/cfg"
ui/i18n/build-direct.sh >/dev/null
scripts/dev/i18n-build.sh "$tmp/translations" >/dev/null
cp tests/security/translation_context.d/probe.qml "$tmp/cfg/shell.qml"
# The context of a sentence is its file's name: a copy of the real names, a sentence of the real catalog.
cp tests/security/translation_context.d/SecretSheet.qml "$tmp/cfg/"
for d in security lib; do ln -s "$root/shell/$d" "$tmp/cfg/$d"; done

fail=0
out=$(env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u DISPLAY -u DBUS_SESSION_BUS_ADDRESS -u GRASSFIELD_SESSION GRASSFIELD_DEV=1 \
  HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/runtime" XDG_CACHE_HOME="$tmp/cache" QT_QPA_PLATFORM=offscreen GRASSFIELD_LANG=fr \
  QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml" GRASSFIELD_TRANSLATIONS_DIR="$tmp/translations" \
  timeout 60 qs -p "$tmp/cfg" --no-color 2>&1) || true
check() { # <label> <expected line>
  if grep -qF "context: $2" <<<"$out"; then echo "PASS: translation context: $1"; else echo "FAIL: translation context: $1: $(grep -o 'context: .*' <<<"$out" | tr '\n' ' ') $(grep -E 'ERROR|TypeError' <<<"$out" | head -n 2)"; fail=1; fi
}
check "a sentence of a binding" "bound=Robustesse du mot de passe"
check "a function called from the config" "direct=Robustesse du mot de passe"
check "a function called by a button of Grassfield.Ui" "button=Robustesse du mot de passe"
check "the real sheet's error, called by a button of Grassfield.Ui" "model=Les mots de passe"

# Static: every file of the security process and of the login screen that writes a sentence names its context and has a bound one.
# SleepInhibitor's sentences are written by its own timers only, never by a control.
while IFS= read -r f; do
  name=$(basename "$f" .qml)
  [[ $f == shell/security/idle/SleepInhibitor.qml ]] && continue
  grep -qE '^[^/]*qsTr\(' "$f" || continue
  if ! grep -q "^pragma Translator: \"$name\"" "$f"; then
    echo "FAIL: translation context: $f has sentences and no \`pragma Translator: \"$name\"\`"
    fail=1
  elif ! grep -qE '^ *(readonly property string [A-Za-z]+|property string [A-Za-z]+|[A-Za-z][A-Za-z.]*): qsTr\("[^"]*"\)$' "$f"; then
    echo "FAIL: translation context: $f: no property bound to a qsTr(), so Qt drops its \`pragma Translator\`"
    fail=1
  else
    echo "PASS: translation context: $name names its context"
  fi
done < <(find shell/security packaging/greetd/ui -name '*.qml' | sort)
exit $fail
