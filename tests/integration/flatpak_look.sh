#!/usr/bin/env bash
# The Grassfield look in a real sandbox of Flatpak (ADR-0130, docs/specs/system-dialogs.md AP4c): a runtime and an application made here
# of a shell and its libraries, installed in a scratch folder from a scratch repository, with the package's extensions in a scratch
# system installation. What GTK would read is read from inside. Nothing of the computer's own Flatpak is read or written, and the
# network is not used. GTK itself on the same files: tests/integration/gtk_themes.sh and libadwaita_sheet.sh.
# Needs flatpak and unprivileged user namespaces; without them, SKIP.
set -uo pipefail
export LC_ALL=C
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for tool in flatpak bwrap python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: flatpak_look needs $tool"; exit 0; }
done
bwrap --unshare-user --unshare-pid --ro-bind / / --proc /proc true 2>/dev/null || { echo "SKIP: flatpak_look: no sandbox here (bubblewrap cannot make one)"; exit 0; }
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/flatpak-real.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }

# --- the runtime and the application -----------------------------------------------------------------------------------------
mkdir -p "$tmp/rt/files/bin" "$tmp/rt/files/lib" "$tmp/rt/files/share/runtime/share/themes" "$tmp/app/files/bin" "$tmp/app/export" "$tmp/home" "$tmp/run" "$tmp/src" "$tmp/pkg/usr/share/themes"
chmod 700 "$tmp/run"
ln -s lib "$tmp/rt/files/lib64"
for bin in bash cat ls touch; do
  cp -L "$(command -v "$bin")" "$tmp/rt/files/bin/"
  ldd "$(command -v "$bin")" | grep -oE '/[^ ]+\.so[^ ]*' | while read -r lib; do cp -Ln "$lib" "$tmp/rt/files/lib/"; done
done
ln -s bash "$tmp/rt/files/bin/sh"
: >"$tmp/rt/files/lib/libgtk-4.so.1.2400.2" # what says that this runtime has GTK 4.24
arch=$(flatpak --default-arch)
[[ $arch == x86_64 ]] || { echo "SKIP: flatpak_look: the package is for x86_64"; exit 0; }
cat >"$tmp/rt/metadata" <<'EOF'
[Runtime]
name=org.example.Platform
runtime=org.example.Platform/x86_64/1
sdk=org.example.Platform/x86_64/1

[Environment]
XDG_DATA_DIRS=/app/share:/usr/share:/usr/share/runtime/share

[Extension org.gtk.Gtk3theme]
directory=share/runtime/share/themes
subdirectories=true
subdirectory-suffix=gtk-3.0
no-autodownload=true
version=3.22
EOF
printf '[Application]\nname=org.example.App\nruntime=org.example.Platform/x86_64/1\nsdk=org.example.Platform/x86_64/1\ncommand=sh\n' >"$tmp/app/metadata"
fp() { env -i PATH=/usr/bin HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" FLATPAK_SYSTEM_DIR="$tmp/system" FLATPAK_CONFIG_DIR="$tmp/etc" GRASSFIELD_SESSION=1 "$@"; }
{
  flatpak build-export --runtime --files=files "$tmp/repo" "$tmp/rt" 1 && flatpak build-export "$tmp/repo" "$tmp/app" 1 &&
    fp flatpak remote-add --user --no-gpg-verify here "$tmp/repo" && fp flatpak install --user -y --noninteractive here org.example.App
} >"$tmp/log" 2>&1 || { echo "FAIL: the application of this test is installed"; tail -n 5 "$tmp/log"; exit 1; }
inside() { fp flatpak run org.example.App -c "$1" 2>&1; }
inside true >"$tmp/log" || { echo "SKIP: flatpak_look: Flatpak cannot run an application here [$(tail -n 1 "$tmp/log")]"; exit 0; }

# --- the package's part --------------------------------------------------------------------------------------------------------
python3 -I "$root/ui/tools/gen-gtk-themes.py" "$tmp/src/gtk-themes" >/dev/null || { echo "FAIL: the themes are generated"; exit 1; }
# shellcheck disable=SC2016  # the PKGBUILD's own text
sed -n '/^  cp -r --no-preserve=ownership "$srcdir\/gtk-themes\/\."/,/^  done$/p' "$root/packaging/arch/PKGBUILD" >"$tmp/lines"
# shellcheck disable=SC2034  # read by the PKGBUILD's lines
(eval "make() { $(cat "$tmp/lines"); }"; srcdir=$tmp/src pkgdir=$tmp/pkg; make) || { echo "FAIL: the PKGBUILD's lines run"; exit 1; }
mkdir -p "$tmp/system"; mv "$tmp/pkg/var/lib/flatpak/extension" "$tmp/system/"
for link in "$tmp"/system/extension/*/x86_64/3.22; do ln -sfn "$tmp/pkg$(readlink "$link")" "$link"; done # the package is not at / here

gtk3='cd /usr/share/runtime/share/themes && for t in Grassfield-*; do [ -f $t/gtk-3.0/gtk.css ] && echo $t; done'
desc="GTK 3: the 36 themes are where GTK 3 looks in the sandbox, with nothing put in the application's folder and no permission"
check bash -c '[[ $(grep -c "^Grassfield-" <<<"$1") == 36 && ! -e $2/config/gtk-4.0 && ! -e $2/data/themes ]]' _ "$(inside "$gtk3")" "$tmp/home/.var/app/org.example.App"
desc="...whole, and read-only"
inside 'cat /usr/share/runtime/share/themes/Grassfield-blue-dark/gtk-3.0/gtk.css' >"$tmp/seen"; check cmp "$tmp/seen" "$tmp/pkg/usr/share/themes/Grassfield-blue-dark/gtk-3.0/gtk.css"
check bash -c '[[ $1 == *Read-only* ]]' _ "$(inside 'touch /usr/share/runtime/share/themes/Grassfield-blue/gtk-3.0/x')"

mkdir -p "$tmp/run/grassfield-libadwaita"; ln -s /usr/share/themes/Grassfield-blue/gtk-4.0/libadwaita.css "$tmp/run/grassfield-libadwaita/gtk.css"
fp "$root/packaging/bin/grassfield-flatpak-look" place
# What GTK 4 does: the person's stylesheet, in the application's configuration folder, and the file its @import names.
sheet='read -r _ < $XDG_CONFIG_HOME/gtk-4.0/gtk.css && while read -r l; do case $l in "@import url(\"file://"*) l=${l#*file://}; cat "${l%%\"*}";; esac; done < $XDG_CONFIG_HOME/gtk-4.0/gtk.css'
desc="GTK 4: the sheet of the accent is what the application's gtk.css imports"
inside "$sheet" >"$tmp/seen"; check cmp "$tmp/seen" "$tmp/pkg/usr/share/themes/Grassfield-blue/gtk-4.0/libadwaita.css"
desc="GTK 4: the themes are where GTK 4 looks, the application's data folder"
inside 'cat $XDG_DATA_HOME/themes/Grassfield-blue-hc-dark/gtk-4.0/gtk.css' >"$tmp/seen"; check cmp "$tmp/seen" "$tmp/pkg/usr/share/themes/Grassfield-blue-hc-dark/gtk-4.0/gtk.css"
desc="no override is written and the application's permissions are the ones its author asked for"
check bash -c '[[ -z $1 && -z $2 && ! -e $3/overrides ]]' _ "$(fp flatpak override --user --show)" "$(fp flatpak info --show-permissions org.example.App)" "$tmp/home/.local/share/flatpak"

# The person's own overrides: bubblewrap mounts them over what is ours, and refuses to mount over a link.
mkdir -p "$tmp/home/.local/share/themes/Mine" "$tmp/home/.config/gtk-4.0"; echo '/* mine */' >"$tmp/home/.config/gtk-4.0/gtk.css"
for what in xdg-data/themes:ro xdg-config/gtk-4.0:ro xdg-config/gtk-4.0/gtk.css:ro; do
  fp flatpak override --user --filesystem="$what" org.example.App
  desc="with the person's override $what the application starts, and sees what the person gives it"
  case $what in
    xdg-data/*) check bash -c '[[ $1 == Mine ]]' _ "$(inside 'ls $XDG_DATA_HOME/themes')"
      desc="...and the sheet does not come without the themes"
      check bash -c '[[ $1 == *"No such file"* ]]' _ "$(inside "$sheet")" ;;
    *) check bash -c '[[ $1 == "/* mine */" ]]' _ "$(inside 'cat $XDG_CONFIG_HOME/gtk-4.0/gtk.css')" ;;
  esac
  fp flatpak override --user --reset org.example.App
done

fp "$root/packaging/bin/grassfield-flatpak-look" leave
desc="the session ends: nothing of it is left in the application"
check bash -c '[[ $1 == *"No such file"* && ! -e $2/config/gtk-4.0 && ! -e $2/data/themes && -d $2/config ]]' _ "$(inside "$sheet")" "$tmp/home/.var/app/org.example.App"
desc="Flatpak's own commands see nothing to list, clean or repair in the extensions"
check bash -c '[[ $1 != *Gtk3theme* && $(find "$2" -type l | wc -l) == 37 ]]' _ "$(fp flatpak list --all; fp flatpak uninstall --user --unused -y 2>&1)" "$tmp/system/extension"
exit "$fail"
