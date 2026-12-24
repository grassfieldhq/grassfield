#!/usr/bin/env bash
# R7-OMA-01 and R7-FUN-04 (owner decisions 2026-11-08): Chromium and Google Chrome draw Grassfield's traffic lights in the
# Grassfield session only (and, owner decision Q-43, on their own frame: the system title bar option Omarchy checks is
# turned off in the profile opened, while the browser is not running; OD-4: the GTK appearance in every profile). The stand-in packaging/session-bin/chromium seeds a NEW profile with the GTK appearance and masks
# Omarchy's colour policy (only color.json, with --ro-bind /dev/null) from the browser; nothing is installed machine-wide, so
# the Omarchy session runs the browser as shipped. Logic with a fake browser and a fake bubblewrap, runtime checks with the
# real bubblewrap (a scratch policy directory) and the real Chromium (scratch profile, its own sandbox on, no --no-sandbox),
# and static checks of the package that must agree. A runtime check that cannot start is NOT VERIFIED (the Claude sandbox
# forbids user namespaces and Chromium's singleton socket): run this script bare.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/browser-session.XXXXXX")
cleanup() { pkill -f -- "--user-data-dir=$tmp" 2>/dev/null || true; rm -rf "$tmp"; }
trap cleanup EXIT
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }
unset GRASSFIELD_SESSION QT_QPA_PLATFORMTHEME CHROME_CONFIG_HOME
pk=$root/packaging
stand=$pk/session-bin/chromium

# --- static: the package -------------------------------------------------------------------------------------------------
body=$(grep -vE '^[[:space:]]*#' "$pk/arch/PKGBUILD")
desc="the package installs nothing under /etc/chromium or /etc/opt/chrome (the Omarchy session keeps its browsers as shipped)"
check bash -c '! grep -qE "etc/(chromium|opt/chrome|opt/edge|brave)|policies/managed|zz-grassfield-gtk" <<<"$1"' _ "$body"
desc="no backup= entry (nothing in /etc since the SDDM drop-in went with Q-30; a removed file is not kept as a config file)"
check bash -c '! grep -qE "^[[:space:]]*backup=" "$1/arch/PKGBUILD"' _ "$pk"
desc="the stand-in is an executable regular file in session-bin, and the PKGBUILD links google-chrome-stable to it"
lnline='ln -s chromium "$pkgdir/usr/lib/grassfield/session-bin/google-chrome-stable"'
check bash -c '[[ -f $1 && -x $1 ]] && grep -qF "$3" "$2/arch/PKGBUILD"' _ "$stand" "$pk" "$lnline"
desc="grassfield-desktop depends on bubblewrap (the stand-in needs it where Omarchy's colour policy exists)"
check bash -c 'sed -n "/^package_grassfield-desktop()/,/^}/p" "$1/arch/PKGBUILD" | grep -qE "^  depends=\(.*[( ]bubblewrap[ )]"' _ "$pk"
desc="Google Chrome's session entry is installed under the session-only XDG directory, names the stand-in, and hides itself without Chrome"
check bash -c 'f=$1/xdg/applications/google-chrome.desktop; grep -qF "usr/share/grassfield/xdg/applications/google-chrome.desktop" "$1/arch/PKGBUILD" \
  && [[ $(grep -c "^Exec=/usr/lib/grassfield/session-bin/google-chrome-stable" "$f") == 3 ]] && grep -q "^TryExec=/usr/bin/google-chrome-stable$" "$f" && ! grep -q "^Exec=/usr/bin/" "$f"' _ "$pk"
desc="the other file managers are named apart from Files in the session, and hide themselves when they are not installed"
check bash -c 'grep -qF "\"\$root/packaging/xdg/applications/folio.desktop\"" "$1/arch/PKGBUILD" || exit 1; for f in org.gnome.Nautilus folio; do e=$1/xdg/applications/$f.desktop; grep -qE "^Name=Files \((GNOME|Folio)\)$" "$e" && grep -qE "^Name\[fr\]=Fichiers \((GNOME|Folio)\)$" "$e" && grep -q "^TryExec=/usr/bin/" "$e" && grep -q "^MimeType=inode/directory;" "$e" || exit 1; done' _ "$pk"
desc="that directory comes first in XDG_DATA_DIRS and the stand-ins first in PATH in the Grassfield session's environment"
check bash -c 'grep -qF "/usr/share/grassfield/xdg:\${XDG_DATA_DIRS" "$1/uwsm/env-grassfield" && grep -qF "/usr/lib/grassfield/session-bin:\$PATH" "$1/uwsm/env-grassfield"' _ "$pk"
desc="nothing the package installs changes the Omarchy session's browser launch: no chromium-flags.conf, no wrapper outside session-bin"
check bash -c '! grep -qE "chromium-flags|usr/bin/(chromium|google-chrome)|/etc/chromium" <<<"$1"' _ "$body"
desc="the stand-in runs the browser and bubblewrap by absolute path, masks only color.json, and has no tmpfs over a policy directory"
check bash -c 'f=$1; grep -q "^real=/usr/bin/\$name$" "$f" && grep -q "^bwrap=/usr/bin/bwrap$" "$f" && grep -qF -- "--ro-bind /dev/null \"\$dir/color.json\"" "$f" && ! grep -qE "^[^#]*--tmpfs" "$f"' _ "$stand"
desc="the scriptlet never deletes an administrator's file: it only names the .pacsave and what to do (rc7 upgrade)"
check bash -c 'i=$1/arch/grassfield-desktop.install; grep -q "zz-grassfield-gtk.json" "$i" && grep -q "pacsave" "$i" && ! grep -vE "^[[:space:]]*#" "$i" | grep -qE "(^|[^a-z])rm[[:space:]]+(-[a-z]+[[:space:]]+)*[^\"]*(policies|zz-grassfield)" ' _ "$pk"
# The rc7 package held both files in backup=; with that in the OLD package and neither in the new one, pacman deletes an
# unmodified file on upgrade and keeps an edited one as .pacsave. Read from the history when it is present.
old=$(git -C "$root" show 64debeef:packaging/arch/PKGBUILD 2>/dev/null || true)
if [[ -n $old ]]; then
  desc="upgrade from rc7: the old package tracked both policy files in backup=, the new one holds neither"
  check bash -c 'o=$(sed -n "/^  backup=(/,/)/p" <<<"$1" | tr "()\n" "   "); [[ $o == *etc/chromium/policies/managed/zz-grassfield-gtk.json* && $o == *etc/opt/chrome/policies/managed/zz-grassfield-gtk.json* ]]' _ "$old"
else
  echo "SKIP: upgrade from rc7 (commit 64debeef not in this clone)"
fi
# The notice, run for real (post_upgrade of the scriptlet, with a fake root): an edited rc7 file as .pacsave is named, nothing is deleted.
inst=$pk/arch/grassfield-desktop.install
mkdir -p "$tmp/fakeroot"
sed -e "s|/etc/chromium|$tmp/fakeroot/etc/chromium|g" -e "s|/etc/opt/chrome|$tmp/fakeroot/etc/opt/chrome|g" "$inst" >"$tmp/install.sh"
mkdir -p "$tmp/fakeroot/etc/chromium/policies/managed" "$tmp/fakeroot/etc/opt/chrome/policies/managed"
printf '{"HomepageLocation": "https://example.org"}\n' >"$tmp/fakeroot/etc/chromium/policies/managed/zz-grassfield-gtk.json.pacsave"
notice=$(bash -c '. "$1"; post_upgrade 1.0.0rc8-1 1.0.0rc7-1' _ "$tmp/install.sh" 2>&1 | grep -F "pacsave" || true)
desc="post_upgrade names the kept .pacsave, says it still applies to the Omarchy session, and leaves the file in place"
check bash -c '[[ $1 == *"zz-grassfield-gtk.json.pacsave"* && $1 == *"Omarchy"* && -f $2/fakeroot/etc/chromium/policies/managed/zz-grassfield-gtk.json.pacsave ]]' _ "$notice" "$tmp"
desc="post_upgrade says nothing when no file is left (the unmodified case)"
rm -f "$tmp/fakeroot/etc/chromium/policies/managed/zz-grassfield-gtk.json.pacsave"
quiet=$(bash -c '. "$1"; post_upgrade 1.0.0rc8-1 1.0.0rc7-1' _ "$tmp/install.sh" 2>&1 | grep -cF "pacsave" || true)
check bash -c '[[ $1 == 0 ]]' _ "$quiet"

# --- logic: the stand-in with a fake browser and a fake bubblewrap ----------------------------------------------------------
mkdir -p "$tmp/bin" "$tmp/root/etc/chromium/policies/managed" "$tmp/root/etc/opt/chrome/policies/managed"
printf '#!/bin/sh\n[ "$1" = --version ] && { echo "Chromium 155.0.8059.84 Arch Linux"; exit 0; }\necho "real $*" >>"$FAKE_LOG"\n' >"$tmp/bin/real"
printf '#!/bin/sh\necho "bwrap $*" >>"$FAKE_LOG"\n[ "$1 $2 $3 $4" = "--dev-bind / / true" ] && exit "${FAKE_BWRAP_PROBE:-0}"\nexit 0\n' >"$tmp/bin/bwrap"
chmod +x "$tmp/bin/real" "$tmp/bin/bwrap"
export FAKE_LOG=$tmp/log
run() { # <name> <args...>: the stand-in as `<name>`, in a clean scratch home, as a dev run
  local n=$1; shift
  : >"$FAKE_LOG"
  mkdir -p "$tmp/link"; ln -sf "$stand" "$tmp/link/$n"
  env -u CHROME_CONFIG_HOME GRASSFIELD_DEV=1 XDG_CONFIG_HOME="$tmp/cfg" HOME="$tmp/home" GRASSFIELD_BROWSER_REAL="$tmp/bin/real" \
    GRASSFIELD_BROWSER_BWRAP="$tmp/bin/bwrap" GRASSFIELD_BROWSER_POLICY_ROOT="$tmp/root" bash "$tmp/link/$n" "$@"
}
seed='{"profile":{"created_by_version":"155.0.8059.84"},"browser":{"custom_chrome_frame":true},"extensions":{"theme":{"system_theme":1}}}'

rm -rf "$tmp/cfg"; run chromium --foo >/dev/null
desc="a fresh Chromium profile gets the GTK appearance and the installed version as created_by_version; the browser gets its arguments unchanged"
check bash -c '[[ $(cat "$1/cfg/chromium/Default/Preferences") == "$2" ]] && grep -qx "real --foo" "$3"' _ "$tmp" "$seed" "$FAKE_LOG"
rm -rf "$tmp/cfg"; run google-chrome-stable >/dev/null
desc="a fresh Google Chrome profile is seeded under google-chrome"
check bash -c '[[ $(cat "$1/cfg/google-chrome/Default/Preferences") == "$2" ]]' _ "$tmp" "$seed"
rm -rf "$tmp/cfg" "$tmp/data"; mkdir -p "$tmp/data/Default" "$tmp/victim"
ln -s "$tmp/victim/target" "$tmp/data/Default/Preferences"
run chromium --user-data-dir="$tmp/data" >/dev/null
desc="a planted link named Preferences is not followed (nothing is written through it)"
check bash -c '[[ ! -e $1/victim/target ]]' _ "$tmp"
rm -rf "$tmp/data"; mkdir -p "$tmp/data/Default"
for p in 1 2 3; do ln -s "$tmp/victim/t$p" "$tmp/data/Default/.Preferences.grassfield.$p"; done
run chromium --user-data-dir="$tmp/data" >/dev/null
desc="a planted link where the temporary file would be is not followed either"
check bash -c '[[ -z $(ls "$1/victim") ]]' _ "$tmp"
rm -rf "$tmp/cfg" "$tmp/data"; run chromium --user-data-dir="$tmp/data" --profile-directory="Profile 2" >/dev/null
desc="--user-data-dir and --profile-directory (joined form) are the profile that is seeded, nothing under the default directory"
check bash -c '[[ $(cat "$1/data/Profile 2/Preferences") == "$2" && ! -e $1/cfg ]]' _ "$tmp" "$seed"
rm -rf "$tmp/data"; run chromium --user-data-dir "$tmp/data" >/dev/null
desc="--user-data-dir as two words is read too"
check bash -c '[[ $(cat "$1/data/Default/Preferences") == "$2" ]]' _ "$tmp" "$seed"
rm -rf "$tmp/cfg"; run chromium --profile-directory=../x >/dev/null
desc="a profile directory that leaves the data directory is not seeded"
check bash -c '[[ ! -e $1/cfg/x && ! -e $1/cfg/chromium/../x/Preferences ]]' _ "$tmp"
rm -rf "$tmp/cfg"; env -u CHROME_CONFIG_HOME GRASSFIELD_DEV=1 CHROME_CONFIG_HOME="$tmp/ch" XDG_CONFIG_HOME="$tmp/cfg" HOME="$tmp/home" GRASSFIELD_BROWSER_REAL="$tmp/bin/real" bash "$tmp/link/chromium" >/dev/null
desc="CHROME_CONFIG_HOME moves the default data directory, as in Chromium"
check bash -c '[[ -f $1/ch/chromium/Default/Preferences && ! -e $1/cfg ]]' _ "$tmp"

# Q-43 and OD-4 (2026-12-14): Grassfield's appearance in every profile (frame, GTK appearance, colour theme cleared), while
# the browser is not running, only those keys, a backup beside the file, never through a link, nothing on a doubt.
# jq is Omarchy's; without it nothing changes.
if [[ -x /usr/bin/jq ]]; then
  cd_=$tmp/cfg/chromium
  pf=$cd_/Default/Preferences
  jqc() { /usr/bin/jq -c "$@"; }
  rm -rf "$tmp/cfg"; mkdir -p "$cd_/Default"
  printf '{"browser":{"custom_chrome_frame":false,"window_placement":{"left":10}},"extensions":{"theme":{"system_theme":0}}}\n' >"$pf"
  chmod 600 "$pf"
  run chromium >/dev/null
  desc="Q-43: an existing profile gets the frame and the GTK appearance; every other key is kept, the mode too"
  check bash -c '[[ $(/usr/bin/jq -c . "$1") == "{\"browser\":{\"custom_chrome_frame\":true,\"window_placement\":{\"left\":10}},\"extensions\":{\"theme\":{\"system_theme\":1}}}" && $(stat -c %a "$1") == 600 ]]' _ "$pf"
  desc="OD-4: the old file is kept beside it as Preferences.grassfield-backup, and no temp file is left"
  check bash -c '[[ $(/usr/bin/jq -c .browser.custom_chrome_frame "$1/Preferences.grassfield-backup") == false && -z $(ls -A "$1" | grep -vE "^Preferences(.grassfield-backup)?$") ]]' _ "$cd_/Default"
  cp -p "$pf" "$tmp/before"; rm -f "$cd_/Default/Preferences.grassfield-backup"
  run chromium >/dev/null
  desc="OD-4: a second run changes nothing (the file is byte-identical, no new backup)"
  check bash -c 'cmp -s "$1" "$2" && [[ ! -e $3/Preferences.grassfield-backup ]]' _ "$tmp/before" "$pf" "$cd_/Default"
  printf '{"extensions":{"theme":{"system_theme":0}}}\n' >"$pf"
  run chromium >/dev/null
  desc="Q-43: a profile that never set the frame option gets it, and the GTK appearance"
  check bash -c '[[ $(/usr/bin/jq -c "[.browser.custom_chrome_frame,.extensions.theme.system_theme]" "$1") == "[true,1]" ]]' _ "$pf"

  # OD-4: a user colour theme is replaced by Grassfield's appearance (and kept in the backup).
  printf '{"browser":{"custom_chrome_frame":false,"theme":{"user_color2":-12345,"color_variant2":1,"is_grayscale2":false,"color_scheme2":2}},"extensions":{"theme":{"id":"user_color_theme_id","system_theme":0}}}\n' >"$pf"
  run chromium >/dev/null
  desc="OD-4: a user colour theme is cleared (id, user_color2, color_variant2, is_grayscale2), the light or dark choice is kept, the GTK appearance set"
  check bash -c '[[ $(/usr/bin/jq -c . "$1") == "{\"browser\":{\"custom_chrome_frame\":true,\"theme\":{\"color_scheme2\":2}},\"extensions\":{\"theme\":{\"id\":\"\",\"system_theme\":1}}}" ]]' _ "$pf"
  desc="OD-4: the theme is still in the backup, so the user can restore it"
  check bash -c '[[ $(/usr/bin/jq -r ".extensions.theme.id" "$1/Preferences.grassfield-backup") == user_color_theme_id ]]' _ "$cd_/Default"

  # GF-RQ-402: the profile Chromium opens is Local State's profile.last_used, and every listed profile is changed.
  rm -rf "$tmp/cfg"; mkdir -p "$cd_/Default" "$cd_/Profile 1" "$cd_/Profile 2" "$cd_/Profile 3" "$cd_/Unlisted"
  for d in Default "Profile 1" "Profile 2" "Profile 3" Unlisted; do
    printf '{"browser":{"custom_chrome_frame":false},"extensions":{"theme":{"id":"abc","system_theme":0}}}\n' >"$cd_/$d/Preferences"
  done
  printf '{"profile":{"last_used":"Profile 2","info_cache":{"Default":{},"Profile 1":{},"Profile 2":{}},"profiles_order":["Default","Profile 3","Profile 2"]}}\n' >"$cd_/Local State"
  run chromium >/dev/null
  desc="GF-RQ-402 (two profiles, last_used is not Default): the last-used profile gets the appearance, and the others Local State lists"
  check bash -c 'for d in Default "Profile 1" "Profile 2" "Profile 3"; do [[ $(/usr/bin/jq -c "[.browser.custom_chrome_frame,.extensions.theme.system_theme,.extensions.theme.id]" "$1/$d/Preferences") == "[true,1,\"\"]" && -f "$1/$d/Preferences.grassfield-backup" ]] || exit 1; done' _ "$cd_"
  desc="a profile directory Local State does not list is left alone"
  check bash -c '[[ $(/usr/bin/jq -c .browser.custom_chrome_frame "$1/Unlisted/Preferences") == false && ! -e "$1/Unlisted/Preferences.grassfield-backup" ]]' _ "$cd_"
  desc="Local State itself is never written"
  check bash -c '[[ $(cat "$1/Local State") == *"\"last_used\":\"Profile 2\""* && $(wc -l <"$1/Local State") == 1 ]]' _ "$cd_"
  printf '{"browser":{"custom_chrome_frame":false}}\n' >"$cd_/Profile 2/Preferences"; rm -f "$cd_/Default/Preferences.grassfield-backup"
  printf '{"browser":{"custom_chrome_frame":false}}\n' >"$cd_/Default/Preferences"
  run chromium --profile-directory=Default >/dev/null
  desc="--profile-directory names the profile that opens (Default), and the other listed profiles follow it"
  check bash -c '[[ $(/usr/bin/jq -c .browser.custom_chrome_frame "$1/Default/Preferences") == true && $(/usr/bin/jq -c .browser.custom_chrome_frame "$1/Profile 2/Preferences") == true ]]' _ "$cd_"
  # last_used names a profile that has no file yet: it is seeded as a new profile.
  printf '{"profile":{"last_used":"Profile 9"}}\n' >"$cd_/Local State"
  run chromium >/dev/null
  desc="a last_used profile with no Preferences yet is seeded like a new profile (GTK appearance and frame), not Default"
  check bash -c '[[ $(/usr/bin/jq -c "[.browser.custom_chrome_frame,.extensions.theme.system_theme]" "$1/Profile 9/Preferences") == "[true,1]" ]]' _ "$cd_"
  printf '{"profile":{"last_used":"../evil"}}\n' >"$cd_/Local State"
  run chromium >/dev/null
  desc="a last_used that leaves the data directory is ignored (Default)"
  check bash -c '[[ ! -e $1/../evil && ! -e $2/evil ]]' _ "$cd_" "$tmp/cfg"

  # A Preferences that does not parse, or has a value of another type where a key goes, is left untouched, and said so.
  rm -rf "$tmp/cfg"; mkdir -p "$cd_/Default" "$cd_/Profile 1" "$cd_/Profile 2"
  printf '{"browser":{"custom_chrome_frame":false' >"$cd_/Default/Preferences"
  printf '{"browser":"text","extensions":[]}\n' >"$cd_/Profile 1/Preferences"
  printf '{"browser":{"custom_chrome_frame":false}}\n' >"$cd_/Profile 2/Preferences"
  printf '{"profile":{"last_used":"Default","profiles_order":["Default","Profile 1","Profile 2"]}}\n' >"$cd_/Local State"
  cp -p "$cd_/Default/Preferences" "$tmp/c0"; cp -p "$cd_/Profile 1/Preferences" "$tmp/c1"
  run chromium >/dev/null 2>"$tmp/err"
  desc="a corrupt Preferences, and one holding values of another type, are byte-identical afterwards, with no backup and no temp file, and the log says so"
  check bash -c 'cmp -s "$2" "$1/Default/Preferences" && cmp -s "$3" "$1/Profile 1/Preferences" && [[ -z $(find "$1/Default" "$1/Profile 1" -type f ! -name Preferences) ]] && grep -q "Default.*left untouched" "$4" && grep -q "Profile 1.*left untouched" "$4"' _ "$cd_" "$tmp/c0" "$tmp/c1" "$tmp/err"
  desc="and a healthy profile beside them is still changed"
  check bash -c '[[ $(/usr/bin/jq -c .browser.custom_chrome_frame "$1/Profile 2/Preferences") == true ]]' _ "$cd_"
  printf 'not json' >"$cd_/Local State"
  printf '{"browser":{"custom_chrome_frame":false}}\n' >"$cd_/Default/Preferences"
  run chromium >/dev/null 2>&1
  desc="a Local State that does not parse is a doubt about the list only: the profile Chromium opens (Default) is still handled"
  check bash -c '[[ $(/usr/bin/jq -c .browser.custom_chrome_frame "$1/Default/Preferences") == true ]]' _ "$cd_"

  # The browser running: nothing is written, whatever the profile.
  printf '{"profile":{"last_used":"Profile 2","info_cache":{"Default":{},"Profile 2":{}}}}\n' >"$cd_/Local State"
  printf '{"browser":{"custom_chrome_frame":false},"extensions":{"theme":{"id":"abc"}}}\n' >"$cd_/Default/Preferences"
  printf '{"browser":{"custom_chrome_frame":false},"extensions":{"theme":{"id":"abc"}}}\n' >"$cd_/Profile 2/Preferences"
  rm -f "$cd_"/*/Preferences.grassfield-backup
  cp -p "$cd_/Default/Preferences" "$tmp/r0"; cp -p "$cd_/Profile 2/Preferences" "$tmp/r2"
  ln -sfn "$(uname -n)-$$" "$cd_/SingletonLock"
  run chromium >/dev/null
  desc="the browser running (its SingletonLock names a live process of this host): no profile is written, no backup made"
  check bash -c 'cmp -s "$2" "$1/Default/Preferences" && cmp -s "$3" "$1/Profile 2/Preferences" && [[ ! -e "$1/Default/Preferences.grassfield-backup" && ! -e "$1/Profile 2/Preferences.grassfield-backup" ]]' _ "$cd_" "$tmp/r0" "$tmp/r2"
  ln -sfn "other-host-$$" "$cd_/SingletonLock"
  run chromium >/dev/null
  desc="a lock of another machine (a shared home) is never edited under"
  check bash -c 'cmp -s "$2" "$1/Profile 2/Preferences"' _ "$cd_" "$tmp/r2"
  ln -sfn "$(uname -n)-999999999" "$cd_/SingletonLock"
  run chromium >/dev/null
  desc="a stale lock (no such process) does not stop it"
  check bash -c '[[ $(/usr/bin/jq -c .browser.custom_chrome_frame "$1/Profile 2/Preferences") == true ]]' _ "$cd_"
  rm -f "$cd_/SingletonLock"

  # Links: never followed.
  rm -rf "$tmp/cfg" "$tmp/victim"; mkdir -p "$cd_/Default" "$tmp/victim"
  printf '{"browser":{"custom_chrome_frame":false}}\n' >"$tmp/victim/prefs"
  ln -s "$tmp/victim/prefs" "$cd_/Default/Preferences"
  run chromium >/dev/null 2>&1
  desc="Q-43: a Preferences that is a link is never edited through"
  check bash -c '[[ $(cat "$1") == "{\"browser\":{\"custom_chrome_frame\":false}}" && $(ls "$2") == prefs ]]' _ "$tmp/victim/prefs" "$tmp/victim"
  # A run whose temp name is planted: the stand-in is exec'd from a shell of the same pid, so a link is put at the name the
  # old code guessed (.Preferences.grassfield.<pid>) and at the next ones.
  run_planted() { # <dir> <target>: plants links in <dir>, then runs the stand-in (same pid)
    : >"$FAKE_LOG"
    env -u CHROME_CONFIG_HOME GRASSFIELD_DEV=1 XDG_CONFIG_HOME="$tmp/cfg" HOME="$tmp/home" GRASSFIELD_BROWSER_REAL="$tmp/bin/real" \
      GRASSFIELD_BROWSER_BWRAP="$tmp/bin/bwrap" GRASSFIELD_BROWSER_POLICY_ROOT="$tmp/root" \
      bash -c 'for i in 0 1 2 3 4 5 6 7 8 9; do ln -sfn "$2" "$1/.Preferences.grassfield.$(($$+i))"; done; exec bash "$3"' _ "$1" "$2" "$tmp/link/chromium" >/dev/null 2>&1
  }
  rm -rf "$tmp/cfg" "$tmp/victim"; mkdir -p "$cd_/Default" "$tmp/victim"
  printf '{"browser":{"custom_chrome_frame":false}}\n' >"$cd_/Default/Preferences"
  printf 'precious\n' >"$tmp/victim/target"
  run_planted "$cd_/Default" "$tmp/victim/target"
  desc="a link planted at the temp name (the pid-guessed one) leaves its target intact; the profile is still changed"
  check bash -c '[[ $(cat "$1/target") == precious && $(/usr/bin/jq -c .browser.custom_chrome_frame "$2/Default/Preferences") == true ]]' _ "$tmp/victim" "$cd_"
  rm -rf "$tmp/cfg"; mkdir -p "$cd_/Default"
  printf '{"browser":{"custom_chrome_frame":false}}\n' >"$cd_/Default/Preferences"
  ln -s "$tmp/victim/bak" "$cd_/Default/Preferences.grassfield-backup"
  run chromium >/dev/null 2>&1
  desc="OD-4: a link as the backup name is never written through; the profile is left untouched and the log says so"
  check bash -c '[[ ! -e $1/bak && $(/usr/bin/jq -c .browser.custom_chrome_frame "$2/Default/Preferences") == false ]]' _ "$tmp/victim" "$cd_"
  rm -f "$cd_/Default/Preferences.grassfield-backup"; mkdir "$cd_/Default/Preferences.grassfield-backup"
  run chromium >/dev/null 2>&1
  desc="a directory as the backup name: nothing is moved into it, the profile is left untouched"
  check bash -c '[[ -z $(ls -A "$1/Default/Preferences.grassfield-backup") && $(/usr/bin/jq -c .browser.custom_chrome_frame "$1/Default/Preferences") == false ]]' _ "$cd_"

  # The mode of the old file is the mode of the new one (never widened).
  rm -rf "$tmp/cfg"; mkdir -p "$cd_/Default"
  printf '{"browser":{"custom_chrome_frame":false}}\n' >"$cd_/Default/Preferences"; chmod 640 "$cd_/Default/Preferences"
  run chromium >/dev/null 2>&1
  desc="the new Preferences keeps the old file's mode (640), the backup is not world-readable, no temp file is left"
  check bash -c '[[ $(stat -c %a "$1/Preferences") == 640 && $(stat -c %a "$1/Preferences.grassfield-backup") == 600 && -z $(ls -A "$1" | grep "^\.Preferences") ]]' _ "$cd_/Default"

  # A profile directory that is a link is never followed.
  rm -rf "$tmp/cfg" "$tmp/victim"; mkdir -p "$cd_" "$tmp/victim/real"
  printf '{"browser":{"custom_chrome_frame":false}}\n' >"$tmp/victim/real/Preferences"
  ln -s "$tmp/victim/real" "$cd_/Default"
  printf '{"profile":{"last_used":"Default","profiles_order":["Default"]}}\n' >"$cd_/Local State"
  run chromium >/dev/null 2>"$tmp/err"
  desc="a profile directory that is a link is not followed: its target is untouched, no backup there, and the log says so"
  check bash -c '[[ $(cat "$1/real/Preferences") == "{\"browser\":{\"custom_chrome_frame\":false}}" && $(ls -A "$1/real") == Preferences ]] && grep -q "directory is a link" "$2"' _ "$tmp/victim" "$tmp/err"

  # A name with a newline in info_cache is one name (here no profile), never two.
  rm -rf "$tmp/cfg" "$tmp/victim"; mkdir -p "$cd_/Default" "$cd_/Evil" "$cd_/X"
  printf '{"browser":{"custom_chrome_frame":false}}\n' >"$cd_/Evil/Preferences"
  printf '{"browser":{"custom_chrome_frame":false}}\n' >"$cd_/X/Preferences"
  printf '{"profile":{"last_used":"Default","info_cache":{"Evil\\nX":{}}}}\n' >"$cd_/Local State"
  run chromium >/dev/null 2>&1
  desc="an info_cache key holding a newline is one name, refused: neither Evil nor X (its two halves) is changed"
  check bash -c '[[ $(/usr/bin/jq -c .browser.custom_chrome_frame "$1/Evil/Preferences") == false && $(/usr/bin/jq -c .browser.custom_chrome_frame "$1/X/Preferences") == false ]]' _ "$cd_"

  # Two JSON documents in one file: not an object, left untouched.
  rm -rf "$tmp/cfg"; mkdir -p "$cd_/Default"
  printf '{"browser":{"custom_chrome_frame":false}}{"a":1}\n' >"$cd_/Default/Preferences"
  cp -p "$cd_/Default/Preferences" "$tmp/two"
  run chromium >/dev/null 2>"$tmp/err"
  desc="a Preferences holding two JSON documents is left byte-identical, with no backup, and the log says so"
  check bash -c 'cmp -s "$2" "$1/Default/Preferences" && [[ ! -e "$1/Default/Preferences.grassfield-backup" ]] && grep -q "left untouched" "$3"' _ "$cd_" "$tmp/two" "$tmp/err"

  # The backup keeps the user's original theme across launches (a second change does not overwrite a theme by nothing).
  rm -rf "$tmp/cfg"; mkdir -p "$cd_/Default"
  printf '{"extensions":{"theme":{"id":"user_color_theme_id"}},"browser":{"theme":{"user_color2":-1},"custom_chrome_frame":false}}\n' >"$cd_/Default/Preferences"
  run chromium >/dev/null 2>&1
  run chromium >/dev/null 2>&1
  run chromium >/dev/null 2>&1
  desc="the original theme survives in the backup across three launches (the later, unchanged launches do not touch it)"
  check bash -c '[[ $(/usr/bin/jq -r .extensions.theme.id "$1/Preferences.grassfield-backup") == user_color_theme_id && $(/usr/bin/jq -r .extensions.theme.id "$1/Preferences") == "" ]]' _ "$cd_/Default"
  rm -rf "$tmp/cfg" "$tmp/victim"
else
  echo "SKIP: Q-43 and OD-4 profile edits (no /usr/bin/jq here)"
fi

rm -rf "$tmp/cfg"
d=$tmp/root/etc/chromium/policies/managed
printf '{"BrowserThemeColor": "#1a1b26"}\n' >"$d/color.json"
printf '{"X": 1}\n' >"$d/other.json"; printf '{"Y": 1}\n' >"$d/.corp.json"
run chromium --x >/dev/null
desc="with Omarchy's color.json present the browser runs in bubblewrap with that one file bound to /dev/null: no tmpfs, no other file named"
check bash -c 'grep -qxF "bwrap --dev-bind / / --ro-bind /dev/null $1/color.json -- $2 --x" "$3" && ! grep -qE "tmpfs|other.json|corp" "$3"' _ "$d" "$tmp/bin/real" "$FAKE_LOG"
desc="the files on disk are left as they were"
check bash -c '[[ $(cat $1/color.json) == "{\"BrowserThemeColor\": \"#1a1b26\"}" && -f $1/.corp.json ]]' _ "$d"
printf '{"BrowserThemeColor": "#1a1b26"}\n' >"$tmp/root/etc/opt/chrome/policies/managed/color.json"
run google-chrome-stable >/dev/null
desc="both policy directories are handled (Chrome's too), the real binary is the one named like the stand-in"
check bash -c 'grep -q -- "--ro-bind /dev/null $1/etc/chromium/policies/managed/color.json" "$2" && grep -q -- "--ro-bind /dev/null $1/etc/opt/chrome/policies/managed/color.json" "$2" && grep -q -- "-- .*/real$" "$2"' _ "$tmp/root" "$FAKE_LOG"
FAKE_BWRAP_PROBE=1 run chromium --y >/dev/null || true
desc="where bubblewrap cannot run (user namespaces off), the browser starts as it is: only the probe ran, then the real browser"
check bash -c '[[ $(wc -l <"$1") == 2 ]] && sed -n 1p "$1" | grep -qx "bwrap --dev-bind / / true" && sed -n 2p "$1" | grep -qx "real --y"' _ "$FAKE_LOG"
rm -f "$d/color.json" "$tmp/root/etc/opt/chrome/policies/managed/color.json"
run chromium --z >/dev/null
desc="without color.json there is nothing to hide: bubblewrap (and its no_new_privs) is not started, not even probed"
check bash -c '[[ $(cat "$1") == "real --z" ]]' _ "$FAKE_LOG"
printf '{"BrowserThemeColor": "#1a1b26"}\n' >"$d/color.json"
: >"$FAKE_LOG"
env GRASSFIELD_DEV=1 XDG_CONFIG_HOME="$tmp/cfg" HOME="$tmp/home" GRASSFIELD_BROWSER_REAL="$tmp/bin/real" GRASSFIELD_BROWSER_BWRAP="$tmp/bin/nope" GRASSFIELD_BROWSER_POLICY_ROOT="$tmp/root" bash "$tmp/link/chromium" --w >/dev/null
desc="a missing bubblewrap binary degrades the same way"
check bash -c '[[ $(cat "$1") == "real --w" ]]' _ "$FAKE_LOG"
# In a real session (GRASSFIELD_SESSION=1) or without GRASSFIELD_DEV the overrides are ignored: the absolute paths run.
: >"$FAKE_LOG"
env GRASSFIELD_SESSION=1 GRASSFIELD_DEV=1 XDG_CONFIG_HOME="$tmp/cfg" HOME="$tmp/home" GRASSFIELD_BROWSER_REAL="$tmp/bin/real" GRASSFIELD_BROWSER_BWRAP="$tmp/bin/bwrap" GRASSFIELD_BROWSER_POLICY_ROOT="$tmp/root" bash "$tmp/link/chromium" --version >/dev/null 2>&1 || true
desc="the test variables are inert in a real session: the real /usr/bin/chromium answered, not the fake"
check bash -c '[[ ! -s $1 ]]' _ "$FAKE_LOG"
env -u GRASSFIELD_DEV GRASSFIELD_BROWSER_REAL="$tmp/bin/real" XDG_CONFIG_HOME="$tmp/cfg" HOME="$tmp/home" bash "$tmp/link/chromium" --version >/dev/null 2>&1 || true
desc="and without GRASSFIELD_DEV as well"
check bash -c '[[ ! -s $1 ]]' _ "$FAKE_LOG"
ln -sf "$stand" "$tmp/link/firefox"
desc="the stand-in refuses a name it does not know"
check bash -c '! GRASSFIELD_DEV=1 bash "$1" 2>/dev/null' _ "$tmp/link/firefox"

# --- runtime with the real bubblewrap, a scratch policy directory ------------------------------------------------------------
# A fake browser that reports what it sees through the mask; bubblewrap is the real one (needs user namespaces).
if command -v bwrap >/dev/null && /usr/bin/bwrap --dev-bind / / true 2>/dev/null; then
  rd=$tmp/rroot/etc/chromium/policies/managed
  mkdir -p "$rd"
  printf '{"BrowserThemeColor": "#1a1b26"}\n' >"$rd/color.json"
  printf '{"A": 1}\n' >"$rd/.corp.json"
  printf '{"B": 1}\n' >"$rd/other.json"
  cat >"$tmp/bin/probe" <<EOF
#!/bin/sh
[ "\$1" = --version ] && { echo "Chromium 155.0.8059.84 Arch Linux"; exit 0; }
echo "colorsize=\$(stat -c %s "$rd/color.json")" >"$tmp/probe.out"
echo "dot=\$(cat "$rd/.corp.json")" >>"$tmp/probe.out"
echo "fstype=\$(stat -f -c %T "$rd")" >>"$tmp/probe.out"
echo "mounts=\$(grep -c " $rd" /proc/self/mountinfo)" >>"$tmp/probe.out"
echo "nnp=\$(sed -n 's/^NoNewPrivs:[[:space:]]*//p' /proc/self/status)" >>"$tmp/probe.out"
touch "$tmp/probe.ready"
while [ ! -e "$tmp/probe.go" ]; do sleep 0.1; done
echo "new=\$(cat "$rd/added.json" 2>&1)" >>"$tmp/probe.out"
echo "replaced=\$(cat "$rd/other.json")" >>"$tmp/probe.out"
EOF
  chmod +x "$tmp/bin/probe"
  rm -f "$tmp/probe.ready" "$tmp/probe.go"
  (env GRASSFIELD_DEV=1 XDG_CONFIG_HOME="$tmp/cfg" HOME="$tmp/home" GRASSFIELD_BROWSER_REAL="$tmp/bin/probe" GRASSFIELD_BROWSER_POLICY_ROOT="$tmp/rroot" \
    bash "$tmp/link/chromium" >/dev/null 2>&1) &
  for _ in $(seq 1 100); do [[ -e $tmp/probe.ready ]] && break; sleep 0.1; done
  printf '{"C": 1}\n' >"$rd/added.json"; printf '{"B": 2}\n' >"$rd/other.json"   # an administrator's change while the browser runs
  touch "$tmp/probe.go"; wait
  desc="real bubblewrap: color.json is empty to the browser, the real file on disk is not"
  check bash -c 'grep -qx "colorsize=0" "$1/probe.out" && [[ -s $2/color.json ]]' _ "$tmp" "$rd"
  desc="real bubblewrap: a dot-named admin policy is still visible to the browser"
  check grep -qxF 'dot={"A": 1}' "$tmp/probe.out"
  desc="real bubblewrap: a policy file added and one replaced while the browser runs are seen"
  check bash -c 'grep -qxF "new={\"C\": 1}" "$1" && grep -qxF "replaced={\"B\": 2}" "$1"' _ "$tmp/probe.out"
  # The test's policy root lives under $TMPDIR, which may itself be a tmpfs: compare with the type seen outside instead of
  # refusing tmpfs (in production the directory is /etc/chromium/policies/managed).
  outer_fs=$(stat -f -c %T "$rd")
  desc="real bubblewrap: the policy directory is the real one (same filesystem as outside, no tmpfs over it), and only color.json is a mount inside it"
  check bash -c 'grep -qx "fstype=$2" "$1" && grep -qx "mounts=1" "$1"' _ "$tmp/probe.out" "$outer_fs"
  echo "NOTE: no_new_privs in the browser under bubblewrap: $(grep '^nnp=' "$tmp/probe.out")"
  desc="real bubblewrap: no_new_privs is set (the documented limit)"
  check grep -qx 'nnp=1' "$tmp/probe.out"
else
  echo "NOT VERIFIED: runtime with the real bubblewrap (user namespaces are not available here; run this script bare)"
fi

# --- runtime: the real Chromium, a scratch profile, launched through the stand-in ------------------------------------------
# Its own sandbox stays on (no --no-sandbox): a renderer must have seccomp 2. What it also proves: a new profile comes out of
# the run with the GTK appearance pref and created_by_version. The lights are a pixel measurement: tests/compositor/gtk_lights.sh.
if [[ -x /usr/bin/chromium ]]; then
  prof=$tmp/real-profile
  mkdir -p "$tmp/home"
  port=$(python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])')
  env -u WAYLAND_DISPLAY GRASSFIELD_DEV=1 HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/cfg2" XDG_CACHE_HOME="$tmp/cache" \
    bash "$stand" --headless=new --disable-gpu --disable-crash-reporter --no-first-run --disable-background-networking \
    --remote-debugging-port="$port" --user-data-dir="$prof" about:blank >"$tmp/real.out" 2>&1 &
  seccomp=
  for _ in $(seq 1 150); do
    for pid in $(pgrep -f -- "--user-data-dir=$prof" 2>/dev/null || true); do
      if tr '\0' ' ' <"/proc/$pid/cmdline" 2>/dev/null | grep -q -- "--type=renderer"; then
        seccomp=$(sed -n 's/^Seccomp:[[:space:]]*//p' "/proc/$pid/status" 2>/dev/null || true)
        [[ -n $seccomp ]] && break 2
      fi
    done
    sleep 0.2
  done
  if [[ -z $seccomp ]]; then
    echo "NOT VERIFIED: runtime (no Chromium renderer appeared: $(tail -n1 "$tmp/real.out" | cut -c1-160)); run this script bare"
  else
    desc="runtime: a renderer of the browser started through the stand-in has seccomp 2 (Chromium's own sandbox is on)"
    check test "$seccomp" = 2
    desc="runtime: the fresh scratch profile has the GTK appearance pref and created_by_version after a real run"
    check python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d["extensions"]["theme"]["system_theme"] == 1 and d["profile"]["created_by_version"] else 1)' "$prof/Default/Preferences"
  fi
  pkill -f -- "--user-data-dir=$prof" 2>/dev/null || true
else
  echo "NOT VERIFIED: runtime (chromium is not installed)"
fi

exit $fail
