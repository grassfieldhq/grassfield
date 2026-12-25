#!/usr/bin/env bash
# The pictures applications send as raw pixels, through the menu bridge on a private session bus (A10-10, A4-40; docs/specs/menu-bridge.md
# MB19, MB20): see tests/shell/app_pictures.d/run.py. Builds the bridge when it is not built. SKIP without python-gobject.
# Plain shell test: prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"
python3 -c 'import gi' 2>/dev/null || { echo "SKIP app-pictures: needs python-gobject"; exit 0; }
bridge=$root/.dev/build/grassfield-menu-bridge
if [[ ! -x $bridge || -n $(find bridges/menu-bridge/src -newer "$bridge" -print -quit) ]]; then
  bridges/menu-bridge/build-direct.sh >/dev/null
fi
exec dbus-run-session -- python3 -I tests/shell/app_pictures.d/run.py "$bridge"
