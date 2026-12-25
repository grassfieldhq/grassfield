#!/usr/bin/env bash
# Direct build of Grassfield Terminal with g++ (see CMakeLists.txt; ADR-0078).
# Usage: apps/terminal/build-direct.sh [--install-paths]   (.dev/build/grassfield-terminal; --install-paths bakes /usr/share)
#        apps/terminal/build-direct.sh --tests [--asan]     (.dev/build/terminal-unit-tests, or -asan with
#                                                             -fsanitize=address,undefined)
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(git -C "$here" rev-parse --show-toplevel)
out=$root/.dev/build
mkdir -p "$out"

# GCC 16 warns inside Qt headers (-Wsfinae-incomplete); keep our own warnings visible.
cxxflags=(-std=c++17 -O2 -Wall -Wextra -Wno-sfinae-incomplete -fPIC "-DGRASSFIELD_VERSION=\"$(tr -d "[:space:]" <"$root/VERSION")\"")
suffix=""
if [[ " $* " == *" --asan "* ]]; then
  cxxflags+=(-g -fsanitize=address,undefined -fno-omit-frame-pointer)
  suffix="-asan"
fi
moc=/usr/lib/qt6/moc
[[ -x $moc ]] || moc=$(command -v moc-qt6 || command -v moc)
qtver=$(pkg-config --modversion Qt6Gui)
# windowchrome.h (ADR-0015), the key mapper, QRhi and the item for screen readers need Qt's private headers.
read -r -a cflags <<<"$(pkg-config --cflags Qt6Gui Qt6Qml Qt6Quick Qt6DBus wayland-client libghostty-vt)"
cflags+=(-I"$here/src" -I"$here/.." -I"$root/ui/i18n")
for module in QtCore QtGui QtQml QtQuick; do
  cflags+=(-I"/usr/include/qt6/$module/$qtver" -I"/usr/include/qt6/$module/$qtver/$module")
done
read -r -a libs <<<"$(pkg-config --libs Qt6Gui Qt6Qml Qt6Quick Qt6DBus wayland-client libghostty-vt)"
max_jobs=${GRASSFIELD_BUILD_JOBS:-$(($(nproc) / 2))}
((max_jobs >= 1)) || max_jobs=1

# Compiles each source into $1 in parallel, at most max_jobs at once; the object paths go to the global `objs`.
compile() {
  local objdir=$1 status=0 pids=() src obj pid
  shift
  mkdir -p "$objdir"
  for src in "$@"; do
    while (($(jobs -rp | wc -l) >= max_jobs)); do wait -n || status=1; done
    obj=$objdir/$(basename "${src%.cpp}").o
    objs+=("$obj")
    g++ "${cxxflags[@]}" "${defs[@]}" "${cflags[@]}" -c "$src" -o "$obj" &
    pids+=($!)
  done
  # 127: already reaped by `wait -n` above (a failure there is in status).
  for pid in "${pids[@]}"; do wait "$pid" || (($? == 127)) || status=1; done
  ((status == 0)) || { echo "build-direct: compilation failed" >&2; exit 1; }
}

objs=()
defs=()
core=()
for src in "$here"/src/*.cpp; do
  [[ $src == */main.cpp ]] || core+=("$src")
done
for header in $(grep -lE '^\s*Q_(OBJECT|GADGET)\b' "$here"/src/*.h) "$here/../ongoing.h"; do
  generated=$out/moc_terminal_$(basename "${header%.h}")$suffix.cpp
  "$moc" "$header" -o "$generated"
  core+=("$generated")
done
rcc=/usr/lib/qt6/rcc
[[ -x $rcc ]] || rcc=$(command -v rcc-qt6 || command -v rcc)
"$rcc" --name terminal "$here/shaders/terminal.qrc" -o "$out/qrc_terminal$suffix.cpp"
core+=("$out/qrc_terminal$suffix.cpp")

case ${1:-} in
  --tests)
    # A test file with an object of its own includes the moc of itself.
    for src in $(grep -lE '^#include "tst_[a-z]+\.moc"' "$root"/tests/unit/terminal/tst_*.cpp); do
      mkdir -p "$out/terminal-moc$suffix"
      "$moc" "$src" -o "$out/terminal-moc$suffix/$(basename "${src%.cpp}").moc"
    done
    cflags+=(-I"$out/terminal-moc$suffix")
    compile "$out/terminal-obj$suffix" "${core[@]}" "$root"/tests/unit/terminal/tst_*.cpp
    g++ "${cxxflags[@]}" "${objs[@]}" "${libs[@]}" -lgtest -pthread -o "$out/terminal-unit-tests$suffix"
    echo "built $out/terminal-unit-tests$suffix"
    ;;
  "" | --install-paths)
    if [[ ${1:-} != "--install-paths" ]]; then
      defs+=("-DGRASSFIELD_TERMINAL_QML_DIR=\"$here/qml\"")
    fi
    compile "$out/terminal-obj" "${core[@]}" "$here/src/main.cpp"
    g++ "${cxxflags[@]}" "${objs[@]}" "${libs[@]}" -pthread -o "$out/grassfield-terminal"
    echo "built $out/grassfield-terminal"
    # A dev session (scripts/dev/devenv.sh puts .dev/share first in XDG_DATA_DIRS) finds the entry and the icon here, so the
    # menu bar and Apps name it and Apps starts this build. Only under .dev/share, never in the owner's data directories.
    if [[ ${1:-} != "--install-paths" ]]; then
      share=$root/.dev/share
      mkdir -p "$share/applications" "$share/icons/hicolor/scalable/apps"
      sed "s|^\(Try\)\?Exec=grassfield-terminal|\1Exec=$out/grassfield-terminal|" "$here/org.grassfield.Terminal.desktop" \
        >"$share/applications/org.grassfield.Terminal.desktop"
      cp "$root/branding/icons/apps/org.grassfield.Terminal.svg" "$share/icons/hicolor/scalable/apps/"
    fi
    ;;
  *)
    echo "usage: apps/terminal/build-direct.sh [--install-paths] | --tests [--asan]" >&2
    exit 2
    ;;
esac
