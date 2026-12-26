#!/usr/bin/env bash
# Sticky Keys (A8-18, ADR-0083): the xkb option grassfield:sticky_keys, compiled by the libxkbcommon that Hyprland uses from the
# folder the package installs (packaging/xkb/grassfield, an extension of xkeyboard-config). A modifier key pressed and let go holds
# for the next key, two presses hold it until a third, and held down it works as always: with a French and an American keyboard, on
# both sides, AltGr included, beside the options of Omarchy.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
if ! python3 -I -c 'import ctypes; ctypes.CDLL("libxkbcommon.so.0").xkb_utf32_to_keysym; ctypes.CDLL("libxkbcommon.so.0").xkb_context_new' 2>/dev/null; then
  echo "SKIP: no libxkbcommon"; exit 0
fi
XKB_CONFIG_UNVERSIONED_EXTENSIONS_PATH="$root/packaging/xkb" python3 -I "$root/tests/shell/sticky_keys.d/type.py"
