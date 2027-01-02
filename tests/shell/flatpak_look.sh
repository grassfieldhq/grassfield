#!/usr/bin/env bash
# The Grassfield look in Flatpak applications (ADR-0130, docs/specs/system-dialogs.md AP4c): packaging/bin/grassfield-flatpak-look on a made-up
# home folder, runtime directory and Flatpak installations (Flatpak itself is not needed: its folders are made by hand, and only its
# own variables say where they are), the extensions the PKGBUILD makes, and the units that must agree. What a real Flatpak does with
# it is tests/integration/flatpak_look.sh.
set -uo pipefail
export LC_ALL=C
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/flatpak-look.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }
same() { [[ $1 == "$2" ]] || { diff <(echo "$1") <(echo "$2") | head -20; return 1; }; }

# --- the package's extensions -------------------------------------------------------------------------------------------
pkg=$tmp/pkg
mkdir -p "$tmp/src" "$pkg/usr/share/themes"
python3 -I "$root/ui/tools/gen-gtk-themes.py" "$tmp/src/gtk-themes" >/dev/null || { echo "FAIL: the themes are generated"; exit 1; }
# The very lines of the PKGBUILD, from the themes' copy to the end of their loop.
sed -n '/^  cp -r --no-preserve=ownership "$srcdir\/gtk-themes\/\."/,/^  done$/p' "$root/packaging/arch/PKGBUILD" >"$tmp/lines"
# shellcheck disable=SC2034 # the PKGBUILD's lines read them
(eval "make() { $(cat "$tmp/lines"); }"; srcdir=$tmp/src pkgdir=$pkg; make) || { echo "FAIL: the PKGBUILD's lines run"; exit 1; }
ext=$pkg/var/lib/flatpak/extension
desc="package: an extension for each of the 36 themes, a link to its GTK 3 part, and one for the GTK 4 parts of all of them"
check bash -c 'n=0; for t in "$1"/usr/share/themes/*; do t=${t##*/}; [[ $(readlink "$2/org.gtk.Gtk3theme.$t/x86_64/3.22") == "/usr/share/themes/$t/gtk-3.0" && -f $1/usr/share/themes/$t/gtk-3.0/gtk.css ]] || exit 1; n=$((n + 1)); done
  [[ $n == 36 && $(ls "$2" | wc -l) == 37 && $(readlink "$2/org.gtk.Gtk3theme.Grassfield/x86_64/3.22") == /usr/share/grassfield/flatpak-themes ]]' _ "$pkg" "$ext"
desc="package: the sandboxes' GTK 4 folder holds the gtk-4.0 folder of each theme, whole, and nothing else"
check bash -c 'cd "$1/usr/share" && [[ $(ls grassfield/flatpak-themes | wc -l) == 36 ]] && for t in grassfield/flatpak-themes/*; do [[ $(ls "$t") == gtk-4.0 ]] && diff -r "$t/gtk-4.0" "themes/${t##*/}/gtk-4.0" || exit 1; done' _ "$pkg"

# --- a made-up computer -------------------------------------------------------------------------------------------------
# The package's extensions are in the system installation; the folder they lead to is the package's, here.
helper=$root/packaging/bin/grassfield-flatpak-look
mount=/usr/share/runtime/share/themes/Grassfield/gtk-3.0
computer() { # computer <name>: $h (home), $r (runtime directory), $u and $s (the two installations), $e (a third one)
  c=$tmp/$1 h=$tmp/$1/home r=$tmp/$1/run u=$tmp/$1/home/.local/share/flatpak s=$tmp/$1/system e=$tmp/$1/extra
  mkdir -p "$h" "$r/grassfield-libadwaita" "$u" "$s/extension/org.gtk.Gtk3theme.Grassfield/x86_64" "$e" "$c/etc/installations.d" "$c/bin"
  ln -s "$pkg/usr/share/grassfield/flatpak-themes" "$s/extension/org.gtk.Gtk3theme.Grassfield/x86_64/3.22"
  printf '[Installation "extra"]\nPath=%s\nDisplayName=Extra\n' "$e" >"$c/etc/installations.d/extra.conf"
  printf '#!/bin/sh\necho "flatpak $*" >>"%s/calls"\n' "$c" >"$c/bin/flatpak"; chmod +x "$c/bin/flatpak"
  accent blue
}
accent() { ln -sfn "/usr/share/themes/Grassfield-$1/gtk-4.0/libadwaita.css" "$r/grassfield-libadwaita/gtk.css"; }
runtime() { # runtime <installation> <name> <branch> <a library's file name>
  mkdir -p "$1/runtime/$2/x86_64/$3/0/files/lib/x86_64-linux-gnu"; ln -sfn 0 "$1/runtime/$2/x86_64/$3/active"
  : >"$1/runtime/$2/x86_64/$3/0/files/lib/x86_64-linux-gnu/$4"
}
app() { # app <installation> <id> <runtime> [a library of its own]
  mkdir -p "$1/app/$2/x86_64/stable/0/files/lib"; ln -sfn 0 "$1/app/$2/x86_64/stable/active"; ln -sfn x86_64/stable "$1/app/$2/current"
  printf '[Application]\nname=%s\nruntime=%s\ncommand=x\n\n[Context]\nsockets=wayland;\n' "$2" "$3" >"$1/app/$2/x86_64/stable/0/metadata"
  printf 'deploy' >"$1/app/$2/x86_64/stable/0/deploy"
  [[ -z ${4:-} ]] || : >"$1/app/$2/x86_64/stable/0/files/lib/$4"
}
look() { env -u FLATPAK_USER_DIR -i PATH="$c/bin:/usr/bin" HOME="$h" XDG_RUNTIME_DIR="$r" FLATPAK_SYSTEM_DIR="$s" FLATPAK_CONFIG_DIR="$c/etc" GRASSFIELD_SESSION="${SESSION-1}" "$helper" "$@"; }
tree() { (cd "$1" 2>/dev/null && find . -printf '%p %y %s %l %T@ %i\n' | sort); } # every name, its kind, size, target, time and inode
shape() { (cd "$1" 2>/dev/null && find . -printf '%p %y %l\n' | sort); }
dressed() { # dressed <id> [accent]: the sheet, the 36 links and the link of the accent
  local d=$h/.var/app/$1
  [[ -f $d/config/gtk-4.0/gtk.css && ! -L $d/config/gtk-4.0/gtk.css && -d $d/data/themes && ! -L $d/data/themes ]] &&
    grep -qxF "@import url(\"file:///run/flatpak/app/$1/grassfield-gtk4/libadwaita.css\");" "$d/config/gtk-4.0/gtk.css" &&
    [[ $(find "$d/data/themes" -type l -lname "$mount/Grassfield-*" | wc -l) == 36 ]] &&
    [[ $(readlink "$d/data/themes/Grassfield-blue-hc-dark") == "$mount/Grassfield-blue-hc-dark" ]] &&
    [[ $(readlink "$r/app/$1/grassfield-gtk4") == "$d/data/themes/Grassfield-${2:-blue}/gtk-4.0" ]]
}
bare() { [[ ! -e $h/.var/app/$1/config/gtk-4.0 && ! -L $r/app/$1/grassfield-gtk4 && -z $(find "$h/.var/app/$1" -lname "$mount/*" 2>/dev/null) ]]; }

computer one
runtime "$s" org.gnome.Platform 51 libgtk-4.so.1.2400.2
runtime "$s" org.gnome.Platform 48 libgtk-4.so.1.1800.6
runtime "$s" org.freedesktop.Platform 26.08 libgtk-3.so.0.2420.32
runtime "$e" org.gnome.Platform 49 libgtk-4.so.1.2000.4
app "$u" org.example.Mine org.gnome.Platform/x86_64/51
app "$s" org.example.System org.gnome.Platform/x86_64/51
app "$e" org.example.Extra org.gnome.Platform/x86_64/49
app "$u" org.example.Own org.freedesktop.Platform/x86_64/26.08 libgtk-4.so.1.2200.0
app "$u" org.example.OwnOld org.gnome.Platform/x86_64/51 libgtk-4.so.1.1600.0
app "$u" org.example.Old org.gnome.Platform/x86_64/48
app "$u" org.example.Three org.freedesktop.Platform/x86_64/26.08
app "$u" org.example.Renamed org.gnome.Platform/x86_64/51
printf 'previous-ids org.example.Before' >>"$u/app/org.example.Renamed/current/active/deploy"
mkdir -p "$h/.var/app/org.example.Before/data"
start=$(shape "$h")
before=$(tree "$u"; tree "$s"; tree "$e")
look place
desc="an application of each installation, and one that brings its own GTK 4, get the sheet, the themes and the link of the accent"
check bash -c "$(declare -f dressed); h=$h r=$r mount=$mount; dressed org.example.Mine && dressed org.example.System && dressed org.example.Extra && dressed org.example.Own"
desc="GTK 4 before 4.20 (its runtime's or its own) and no GTK 4 at all: nothing is put there"
check bash -c '[[ ! -e $1/.var/app/org.example.Old && ! -e $1/.var/app/org.example.OwnOld && ! -e $1/.var/app/org.example.Three ]]' _ "$h"
desc="an application that changed its name waits until Flatpak has moved its data: no folder is made under the new name"
check bash -c '[[ ! -e $1/.var/app/org.example.Renamed && -d $1/.var/app/org.example.Before/data ]]' _ "$h"
desc="Flatpak's installations are as they were: no override, no permission, and the flatpak program is not run"
check bash -c '[[ $1 == "$2" && ! -e $3/calls && ! -e $4/overrides && ! -e $5/overrides ]]' _ "$before" "$(tree "$u"; tree "$s"; tree "$e")" "$c" "$u" "$s"
before=$(tree "$h"; tree "$r")
look place
desc="a second start changes nothing, not a time nor an inode"
check same "$before" "$(tree "$h"; tree "$r")"

mkdir "$h/.var/app/org.example.Renamed"; look place
desc="...and gets the look once the new name has its folder"
check bash -c "$(declare -f dressed); h=$h r=$r mount=$mount; dressed org.example.Renamed"
before=$(tree "$h"); accent orange; look place
desc="another accent: the link in the runtime directory alone changes"
check bash -c "$(declare -f dressed); h=$h r=$r mount=$mount; dressed org.example.Mine orange && dressed org.example.Extra orange && [[ \$1 == \"\$2\" ]]" _ "$before" "$(tree "$h")"

look leave
desc="the session ends: the home folder is as it was before it, and the runtime directory has no link of ours"
check same "$start" "$(shape "$h")"
check bash -c '[[ -z $(find "$1/app" -type l) ]]' _ "$r"
rm "$r/grassfield-libadwaita/gtk.css"; look place
desc="no sheet from the Settings backend (it is not running): none for the Flatpak applications either"
check bash -c '[[ -z $(find "$1/app" -type l) ]]' _ "$r"
accent blue; look place
rm -rf "$r/app"; look leave
desc="a computer that lost its power: what the last session left goes at the end of the next one"
check same "$start" "$(shape "$h")"

# --- what is the person's -------------------------------------------------------------------------------------------------
computer two
runtime "$u" org.gnome.Platform 51 libgtk-4.so.1.2400.2
for id in Css Empty Link Dir Themes Theme Edited Gone Data; do app "$u" "org.example.$id" org.gnome.Platform/x86_64/51; done
d=$h/.var/app
mkdir -p "$d"/org.example.{Css,Empty,Link}/config/gtk-4.0 "$d/org.example.Dir/config" "$d/org.example.Themes/data" "$d/org.example.Theme/data/themes/Grassfield-blue/gtk-4.0" \
  "$d"/org.example.Data/{config,data,cache} "$h/mine/gtk-4.0" "$h/mine/themes" "$u/overrides"
echo 'window { color: red; }' | tee "$d/org.example.Css/config/gtk-4.0/gtk.css" >"$h/mine/gtk-4.0/gtk.css"
: >"$d/org.example.Empty/config/gtk-4.0/gtk.css"
ln -s "$h/mine/gtk-4.0/gtk.css" "$d/org.example.Link/config/gtk-4.0/gtk.css"
ln -s "$h/mine/gtk-4.0" "$d/org.example.Dir/config/gtk-4.0"
ln -s "$h/mine/themes" "$d/org.example.Themes/data/themes"
echo 'mine' >"$d/org.example.Theme/data/themes/Grassfield-blue/gtk-4.0/gtk.css"
echo 'note' >"$d/org.example.Data/data/note"
printf '[Context]\nfilesystems=xdg-config/gtk-4.0:ro;!home;\n' | tee "$u/overrides/global" >"$u/overrides/org.example.Css"
start=$(shape "$h" | grep -v flatpak/app); files() { (cd "$h" && md5sum "$d"/org.example.{Css,Empty}/config/gtk-4.0/gtk.css mine/gtk-4.0/gtk.css "$d/org.example.Theme/data/themes/Grassfield-blue/gtk-4.0/gtk.css" \
  "$d/org.example.Data/data/note" "$u"/overrides/*); }
sums=$(files)
look place
desc="a gtk.css that is the person's (rules, an empty file, a link, a link of its folder) stays, and the accent's link is not made for it"
check bash -c 'same() { [[ $1 == "$2" ]]; }; same "$1" "$2" && [[ -L $3/org.example.Link/config/gtk-4.0/gtk.css && -L $3/org.example.Dir/config/gtk-4.0 && -z $(ls "$4/mine/themes") && $(ls "$4/mine/gtk-4.0") == gtk.css ]] &&
  for id in Css Empty Link Dir; do [[ ! -L $5/app/org.example.$id/grassfield-gtk4 ]] || exit 1; done' _ "$sums" "$(files)" "$d" "$h" "$r"
desc="...and it has the themes, as the applications outside Flatpak do"
check bash -c '[[ $(find "$1/org.example.Css/data/themes" -type l | wc -l) == 36 ]]' _ "$d"
desc="a themes folder that is the person's link: nothing at all is put in that application, the sheet without the themes breaks GTK 4's own look"
check bash -c '[[ -L $1/org.example.Themes/data/themes && ! -e $1/org.example.Themes/config && ! -L $2/app/org.example.Themes/grassfield-gtk4 ]]' _ "$d" "$r"
desc="a theme of the person's with the name of one of ours stays"
check bash -c '[[ ! -L $1/org.example.Theme/data/themes/Grassfield-blue && $(find "$1/org.example.Theme/data/themes" -type l | wc -l) == 35 ]]' _ "$d"
desc="the person's Flatpak overrides are as they were"
check bash -c '[[ $(cat "$1/overrides/global") == $'"'"'[Context]\nfilesystems=xdg-config/gtk-4.0:ro;!home;'"'"' ]]' _ "$u"

echo 'label { color: blue; }' >>"$d/org.example.Edited/config/gtk-4.0/gtk.css"; edited=$(cat "$d/org.example.Edited/config/gtk-4.0/gtk.css")
rm "$d/org.example.Gone/config/gtk-4.0/gtk.css"
look place; look leave; look place
desc="our gtk.css with a rule of the person's in it is the person's from then on"
check bash -c '[[ $(cat "$1/org.example.Edited/config/gtk-4.0/gtk.css") == "$2" && ! -L $3/app/org.example.Edited/grassfield-gtk4 ]]' _ "$d" "$edited" "$r"
desc="our gtk.css deleted by the person is not put back, in this session or the next"
check bash -c '[[ ! -e $1/org.example.Gone/config/gtk-4.0/gtk.css && ! -L $2/app/org.example.Gone/grassfield-gtk4 ]]' _ "$d" "$r"

# --- an application goes, everything goes -----------------------------------------------------------------------------------
app "$u" org.example.Never org.gnome.Platform/x86_64/51; look place
desc="an application installed since then is ready before its first start"
check bash -c "$(declare -f dressed); h=$h r=$r mount=$mount; dressed org.example.Never"
look leave
desc="...and at the end of a session in which it did not run, nothing of it is left"
check test ! -e "$d/org.example.Never"
look place; rm -rf "$u/app/org.example.Never" "$u/app/org.example.Data"; look place
desc="an application removed before it ever ran leaves no folder; one that ran keeps its data, without our files"
check bash -c "$(declare -f bare); h=$h r=$r mount=$mount; [[ ! -e \$1/org.example.Never && -f \$1/org.example.Data/data/note && -d \$1/org.example.Data/cache ]] && bare org.example.Data" _ "$d"
app "$u" org.example.Data org.gnome.Platform/x86_64/51; look place
rm "$d/org.example.Edited/config/gtk-4.0/gtk.css"
look leave
desc="the session ends: one link stays where the person deleted our gtk.css, to know it in the next one; of everything else of ours, nothing"
check same "$(printf '%s\n' Edited Gone | sed "s#.*#./.var/app/org.example.&/data/themes/Grassfield-blue l $mount/Grassfield-blue#")" "$(shape "$h" | grep -F "$mount")"
check bash -c '[[ -z $(find "$1" -name gtk.css -exec grep -l grassfield-gtk4 {} +) ]]' _ "$d"
desc="...and every file and link of the person's is there, with its content"
check same "$start" "$(shape "$h" | grep -vE '/org\.example\.(Edited|Gone)( |/)|flatpak/app')"
check same "$sums" "$(files)"
look place; look off
desc="off: taken away, and a later session or the path unit puts nothing back"
off="$(declare -f bare); h=$h r=$r mount=$mount; bare org.example.Gone && bare org.example.Edited && bare org.example.Data && [[ -f $h/.config/grassfield/flatpak-look.off ]]"
check bash -c "$off"
look place
check bash -c "$off"
look on
desc="on: back at once, also where the person had deleted gtk.css"
check bash -c "$(declare -f dressed); h=$h r=$r mount=$mount; dressed org.example.Gone && dressed org.example.Data && [[ ! -e $h/.config/grassfield/flatpak-look.off ]]"

# --- where it must do nothing -------------------------------------------------------------------------------------------------
computer three; before=$(shape "$h"; shape "$r")
look place
desc="Flatpak without an application: its folder ~/.var/app is there for the first one, and nothing else"
check same "$( (echo "$before"; echo './.var d '; echo './.var/app d ') | sort)" "$( (shape "$h"; shape "$r") | sort)"
computer four; rm "$c/bin/flatpak"; before=$(shape "$h"; shape "$r")
env -i PATH="$c/bin" HOME="$h" XDG_RUNTIME_DIR="$r" FLATPAK_SYSTEM_DIR="$s" FLATPAK_CONFIG_DIR="$c/etc" GRASSFIELD_SESSION=1 "$helper" place; rc=$?
desc="no Flatpak on the computer: nothing is made, and it is not an error"
check bash -c '[[ $1 == 0 && $2 == "$3" ]]' _ "$rc" "$before" "$(shape "$h"; shape "$r")"
computer five; runtime "$u" org.gnome.Platform 51 libgtk-4.so.1.2400.2; app "$u" org.example.Mine org.gnome.Platform/x86_64/51; before=$(shape "$h"; shape "$r")
SESSION='' look place
desc="outside the Grassfield session (the Omarchy session of the same account): nothing"
check same "$before" "$(shape "$h"; shape "$r")"
rm "$s/extension/org.gtk.Gtk3theme.Grassfield/x86_64/3.22"; look place
desc="without the package's themes in Flatpak: nothing"
check same "$before" "$(shape "$h"; shape "$r")"
computer nobody; mkdir -p "$h/.var/app/org.example.Mine/data/themes"; ln -s "$mount/Grassfield-blue" "$h/.var/app/org.example.Mine/data/themes/Grassfield-blue"
env -i PATH="$c/bin:/usr/bin" HOME="$h" XDG_RUNTIME_DIR="$c/gone" FLATPAK_SYSTEM_DIR="$s" FLATPAK_CONFIG_DIR="$c/etc" "$helper" off; rc=$?
desc="off works without an open session: what was left goes, and the choice is kept"
check bash -c '[[ $1 == 0 && ! -e $2/.var/app/org.example.Mine && -f $2/.config/grassfield/flatpak-look.off ]]' _ "$rc" "$h"
computer other; mkdir -p "$h/.var/app/org.example.Mine/data/themes"; ln -s "$mount/Grassfield-blue" "$h/.var/app/org.example.Mine/data/themes/Grassfield-blue"; : >"$c/file"
env -i PATH="$c/bin:/usr/bin" HOME="$h" XDG_RUNTIME_DIR="$c/file" FLATPAK_SYSTEM_DIR="$s" FLATPAK_CONFIG_DIR="$c/etc" "$helper" off 2>/dev/null; rc=$?
desc="...and with a runtime directory that cannot be opened (that of the account su was run from)"
check bash -c '[[ $1 == 0 && ! -e $2/.var/app/org.example.Mine && -f $2/.config/grassfield/flatpak-look.off ]]' _ "$rc" "$h"
look nonsense 2>/dev/null; rc=$?
desc="an unknown word is a usage error"
check test "$rc" = 2

# --- an application that lays traps ---------------------------------------------------------------------------------------------
# The applications write in their own folders: a link planted there must lead this program, which runs outside the sandbox, nowhere.
computer six; runtime "$u" org.gnome.Platform 51 libgtk-4.so.1.2400.2
d=$h/.var/app; mkdir -p "$d"/org.example.{Data,Config,Gtk,Run,RunDir}/{data,config} "$h/precious/themes" "$h/precious/gtk-4.0" "$r/app/org.example.RunDir/grassfield-gtk4"
for id in Data Config Gtk Run RunDir Whole; do app "$u" "org.example.$id" org.gnome.Platform/x86_64/51; done
echo precious | tee "$h/precious/gtk.css" >"$h/precious/gtk-4.0/gtk.css"; ln -s "$mount/Grassfield-blue" "$h/precious/themes/Grassfield-blue"
rmdir "$d/org.example.Data/data" "$d/org.example.Config/config"
ln -s "$h/precious" "$d/org.example.Data/data"; ln -s "$h/precious" "$d/org.example.Config/config"; ln -s "$h/precious" "$d/org.example.Gtk/config/gtk-4.0"
ln -s "$h/precious" "$d/org.example.Whole"; ln -s "$h/precious" "$r/app/org.example.Run"
before=$(tree "$h/precious")
look place; look leave; look off; look on
desc="a link planted in place of data, config, gtk-4.0, the application's folder or its runtime folder: nothing is written or removed where it leads"
check same "$before" "$(tree "$h/precious")"
desc="...and a folder in place of our link stays the application's"
check test -d "$r/app/org.example.RunDir/grassfield-gtk4"

# --- what happens while it runs -------------------------------------------------------------------------------------------------
# A .path unit does not see a change while the service it started runs: the program looks again before it leaves.
computer seven; runtime "$u" org.gnome.Platform 51 libgtk-4.so.1.2400.2; app "$u" org.example.Mine org.gnome.Platform/x86_64/51; : >"$u/.changed"
look place & pid=$!
for _ in $(seq 1 100); do [[ -L $r/app/org.example.Mine/grassfield-gtk4 ]] && break; sleep 0.05; done
app "$u" org.example.Later org.gnome.Platform/x86_64/51; touch "$u/.changed"; accent orange
wait "$pid"
desc="an application installed and an accent chosen while it runs are not missed"
check bash -c "$(declare -f dressed); h=$h r=$r mount=$mount; dressed org.example.Mine orange && dressed org.example.Later orange"

app "$u" org.example.Never org.gnome.Platform/x86_64/51
look place & pid=$!
for _ in $(seq 1 100); do [[ -L $r/app/org.example.Never/grassfield-gtk4 ]] && break; sleep 0.05; done
look off; wait "$pid"
desc="off while it runs: everything is taken away, and the run that was under way puts nothing back"
check bash -c "$(declare -f bare); h=$h r=$r mount=$mount; bare org.example.Mine && bare org.example.Later && bare org.example.Never && [[ ! -e $h/.var/app/org.example.Never ]]"

# A full disk: no file can be written, and links still can (a size limit of nothing stands for it).
computer eight; runtime "$u" org.gnome.Platform 51 libgtk-4.so.1.2400.2; app "$u" org.example.Mine org.gnome.Platform/x86_64/51; app "$u" org.example.Ran org.gnome.Platform/x86_64/51
mkdir -p "$h/.var/app/org.example.Ran"/{cache,config,data}; before=$(shape "$h/.var/app")
start=$SECONDS; (ulimit -f 0; look place); took=$((SECONDS - start))
desc="a disk that takes no file: it is tried once, not until the program gives up"
check test "$took" -lt 5
desc="a disk that takes no file: the application is left as it was, without the themes, which alone would say that the person deleted our gtk.css"
check same "$before" "$(shape "$h/.var/app")"
look place
desc="...and it gets the look once there is room"
check bash -c "$(declare -f dressed); h=$h r=$r mount=$mount; dressed org.example.Mine && dressed org.example.Ran"

# --- the units --------------------------------------------------------------------------------------------------------------------
pk=$root/packaging auto=$root/config/hypr/grassfield/autostart.lua
all=(grassfield-flatpak-look-session.service grassfield-flatpak-look.service grassfield-flatpak-look.path)
desc="units: for the Grassfield session only and for its length, installed by the PKGBUILD"
check bash -c 'cd "$1/systemd" && shift && for f in "$@"; do grep -qx "ConditionEnvironment=GRASSFIELD_SESSION=1" "$f" && grep -qx "PartOf=graphical-session.target" "$f" || exit 1; done' _ "$pk" "${all[@]}"
check bash -c 'grep -q "^  for unit in .* flatpak-look flatpak-look-session .*; do$" "$1" && grep -q "systemd/grassfield-flatpak-look.path\" \"\$pkgdir/usr/lib/systemd/user/grassfield-flatpak-look.path\"" "$1"' _ "$pk/arch/PKGBUILD"
desc="units: the session's one places at its start, before the shell opens windows, and takes it away at its end, after the other one has stopped; not without Flatpak, and from the other one's first run where Flatpak came since"
check bash -c 'grep -qx "ExecStart=/usr/lib/grassfield/grassfield-flatpak-look place" "$1" && grep -qx "ExecStop=/usr/lib/grassfield/grassfield-flatpak-look leave" "$1" && grep -qx "RemainAfterExit=yes" "$1" && ! grep -q "^RemainAfterExit" "${1/-session/}" &&
  grep -qx "Before=grassfield-flatpak-look.service" "$1" && grep -qx "ConditionPathExists=/usr/bin/flatpak" "$1" && grep -qx "Wants=grassfield-flatpak-look-session.service" "${1/-session/}" &&
  sed -n "/^  local units = /,/^  --/p" "$2" | grep -q " grassfield-flatpak-look-session.service "' _ "$pk/systemd/${all[0]}" "$auto"
desc="units: the path unit watches both installations, the applications' folders and the accent, and is started with the later ones"
check bash -c 'for p in /var/lib/flatpak/.changed %h/.local/share/flatpak/.changed %h/.var/app %t/grassfield-libadwaita; do grep -qxF "PathChanged=$p" "$1" || exit 1; done
  grep -qx "Unit=grassfield-flatpak-look.service" "$1" && sed -n "/^  local later = /,/^  --/p" "$2" | grep -q " grassfield-flatpak-look.path "' _ "$pk/systemd/${all[2]}" "$auto"
desc="units: no start limit that would stop the path unit, and hardened: the one that runs again and again writes in the applications' folders alone"
check bash -c 'grep -qx "StartLimitIntervalSec=0" "$1" && grep -qx "ProtectHome=read-only" "$1" && grep -qx "ReadWritePaths=-%h/.var/app %t" "$1" && for f in "$1" "$2"; do for l in NoNewPrivileges=yes ProtectSystem=strict PrivateNetwork=yes RestrictNamespaces=yes CapabilityBoundingSet=; do grep -qx "$l" "$f" || exit 1; done; done' \
  _ "$pk/systemd/${all[1]}" "$pk/systemd/${all[0]}"
desc="the package's removal: the user manager of each open session takes the look away, as the person, before the files go; the path unit, which would put it back, first"
mkdir -p "$tmp/rm/bin" "$tmp/rm/user"/{0,1000,1001}
printf '#!/bin/sh\n[ "$1" = -nu ] || exit 1\ncase $2 in 0) echo root ;; 1000) echo ana ;; *) exit 1 ;; esac\n' >"$tmp/rm/bin/id"
printf '#!/bin/sh\necho "$*"\n' >"$tmp/rm/bin/setsid"
chmod +x "$tmp"/rm/bin/*
sed -n "/^flatpak_look_leaves()/,/^}/p" "$pk/arch/grassfield-desktop.install" | sed "s#/run/user/#$tmp/rm/user/#; s#</dev/null >/dev/null 2>&1 || true##" >"$tmp/rm/lines"
check same "-w runuser -u ana -- env -i PATH=/usr/bin XDG_RUNTIME_DIR=$tmp/rm/user/1000 timeout 15 systemctl --user stop grassfield-flatpak-look.path grassfield-flatpak-look.service grassfield-flatpak-look-session.service" \
  "$(PATH="$tmp/rm/bin:$PATH" sh -c '. "$1"; flatpak_look_leaves' _ "$tmp/rm/lines")"
check bash -c 'sed -n "/^pre_remove()/,/^}/p" "$1" | grep -qx "    flatpak_look_leaves"' _ "$pk/arch/grassfield-desktop.install"
desc="the program runs no other program and never touches Flatpak's overrides"
check bash -c '[[ -x $1 ]] && ! grep -qE "subprocess|os\.(system|exec|spawn|popen)|override" <(sed -n "/^import/,\$p" "$1")' _ "$helper"
exit "$fail"
