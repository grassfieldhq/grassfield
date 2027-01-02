#!/usr/bin/env bash
# The component gallery: Grassfield.Ui's controls in their states (tests/visual/components.qml), one picture for each of light, dark and
# Increase Contrast, at 1, 1.25, 1.5, 1.75 and 2. In an X server of its own (Xvfb), so it touches no session; it compares nothing, a person looks.
#   tests/visual/components.sh [OUTPUT FOLDER] [SCALE…]     default: .dev/visual/components, the five scales
# Exits non-zero when a picture is not made, or when a control warns (a binding loop, an unknown property).
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"
out=${1:-$root/.dev/visual/components}
shift || true
scales=("$@")
((${#scales[@]})) || scales=(1 1.25 1.5 1.75 2)
for tool in qml6 xvfb-run; do command -v "$tool" >/dev/null || { echo "SKIP: components: $tool is not installed"; exit 0; }; done
mkdir -p "$out"
fail=0
for scale in "${scales[@]}"; do
  for look in light dark "light hc" "dark hc"; do
    file=$out/${look// /-}-$scale.png
    rm -f "$file"
    # shellcheck disable=SC2086 # two words on purpose
    log=$(env -u WAYLAND_DISPLAY -u QT_QPA_PLATFORMTHEME QT_QPA_PLATFORM=xcb QT_SCALE_FACTOR="$scale" QT_SCALE_FACTOR_ROUNDING_POLICY=PassThrough \
      QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml" timeout 60 xvfb-run -a -s "-screen 0 2800x1600x24" \
      qml6 tests/visual/components.qml -- $look out="$file" 2>&1)
    if [[ ! -s $file ]]; then echo "FAIL: components: $look at $scale: no picture"; tail -5 <<<"$log"; fail=1
    elif grep -qE "Binding loop|non-existent property|ReferenceError|TypeError" <<<"$log"; then echo "FAIL: components: $look at $scale warns"; grep -E "Binding loop|property|Error" <<<"$log" | head -3; fail=1
    else echo "PASS: components: $look at $scale: $file"; fi
  done
done
exit $fail
