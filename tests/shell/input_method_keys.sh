#!/usr/bin/env bash
# The input method opens no surface of its own on a key in the Grassfield session (audit A13-04): the session's fcitx5 settings
# (packaging/xdg-config/fcitx5/conf) empty the keys of its quick phrases and of its clipboard list, they are packaged where the
# session's XDG_CONFIG_DIRS reads them, and Super+; opens Emoji & Characters.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
fail=0
check() { # <name> <command...>
  local name=$1
  shift
  if "$@"; then echo "PASS input-method-keys: $name"; else echo "FAIL input-method-keys: $name"; fail=1; fi
}
for addon in quickphrase clipboard; do
  check "$addon has no key" grep -qx "TriggerKey=" "$root/packaging/xdg-config/fcitx5/conf/$addon.conf"
  # The name of the setting is the add-on's own (a renamed one would bring its keys back in silence). Its first eight letters: the compiler
  # may store so short a text in two pieces.
  lib=/usr/lib/fcitx5/lib$addon.so
  if [[ -r $lib ]]; then check "fcitx5's $addon still reads TriggerKey" grep -aq "TriggerK" "$lib"; else echo "SKIP input-method-keys: $lib is not installed"; fi
done
# shellcheck disable=SC2016 # the PKGBUILD's own words
check "packaged in the session's configuration folder" grep -qF 'install -Dm644 -t "$pkgdir/usr/share/grassfield/xdg-config/fcitx5/conf" "$root"/packaging/xdg-config/fcitx5/conf/*.conf' "$root/packaging/arch/PKGBUILD"
check "Super+; opens Emoji & Characters" grep -qF 'also("SUPER + semicolon", "SUPER + CTRL + SPACE", "Emoji & Characters", shell("emoji", "toggle"))' "$root/config/hypr/grassfield/bindings.lua"
exit "$fail"
