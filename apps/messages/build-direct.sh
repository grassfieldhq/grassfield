#!/usr/bin/env bash
# Direct build of Grassfield Messages with g++ (see CMakeLists.txt; ADR-0093 lot C6).
# Usage: apps/messages/build-direct.sh [--install-paths]   (.dev/build/grassfield-messages; --install-paths bakes /usr/share)
#        apps/messages/build-direct.sh --tests [--asan]     (.dev/build/messages-unit-tests, or -asan with
#                                                         -fsanitize=address,undefined)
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
core=("$here"/src/messagelogic.cpp "$here"/src/messagesapp.cpp "$here"/src/rowmodel.cpp "$root"/apps/screenshot/src/appearance.cpp)
includes=(-I"$here/src" -I"$here/.." -I"$root/apps/screenshot/src" -I"$root/ui/i18n")
moc=/usr/lib/qt6/moc
[[ -x $moc ]] || moc=$(command -v moc-qt6 || command -v moc)
generated=()
for m in "$here/src/messagesapp" "$here/src/rowmodel" "$root/apps/screenshot/src/appearance"; do
  "$moc" "$m.h" -o "$out/moc_messages_${m##*/}$suffix.cpp"
  generated+=("$out/moc_messages_${m##*/}$suffix.cpp")
done

case ${1:-} in
  --tests)
    "$moc" "$root/tests/unit/messages/tst_messagesapp.cpp" -o "$out/tst_messagesapp.moc"
    # shellcheck disable=SC2046
    g++ "${cxxflags[@]}" "${includes[@]}" -I"$out" $(pkg-config --cflags Qt6Core Qt6Gui Qt6DBus) \
      "${core[@]}" "${generated[@]}" "$root"/tests/unit/messages/tst_*.cpp \
      $(pkg-config --libs Qt6Core Qt6Gui Qt6DBus) -lgtest -pthread -o "$out/messages-unit-tests$suffix"
    echo "built $out/messages-unit-tests$suffix"
    ;;
  "" | --install-paths)
    defs=()
    if [[ ${1:-} != "--install-paths" ]]; then
      defs+=("-DGRASSFIELD_MESSAGES_QML_DIR=\"$here/qml\"")
    fi
    "$moc" "$here/src/messagesinstance.h" -o "$out/moc_messages_messagesinstance.cpp"
    generated+=("$out/moc_messages_messagesinstance.cpp")
    qtver=$(pkg-config --modversion Qt6Gui)
    # windowchrome.h (ADR-0015) needs one Qt private header and libwayland-client.
    # shellcheck disable=SC2046
    g++ "${cxxflags[@]}" "${defs[@]}" "${includes[@]}" \
      $(pkg-config --cflags Qt6Gui Qt6Qml Qt6Quick Qt6DBus wayland-client) \
      -I"/usr/include/qt6/QtGui/$qtver" -I"/usr/include/qt6/QtGui/$qtver/QtGui" -I"/usr/include/qt6/QtCore/$qtver" \
      "${core[@]}" "${generated[@]}" "$here/src/main.cpp" \
      $(pkg-config --libs Qt6Gui Qt6Qml Qt6Quick Qt6DBus) -lwayland-client -pthread -o "$out/grassfield-messages"
    echo "built $out/grassfield-messages"
    # A dev session (scripts/dev/devenv.sh puts .dev/share first in XDG_DATA_DIRS) finds the entry and the icon here, so the
    # menu bar and Apps name it and Apps starts this build. Only under .dev/share, never in the owner's data directories.
    if [[ ${1:-} != "--install-paths" ]]; then
      share=$root/.dev/share
      mkdir -p "$share/applications" "$share/icons/hicolor/scalable/apps"
      sed "s|^Exec=grassfield-messages$|Exec=$out/grassfield-messages|" "$here/org.grassfield.Messages.desktop" \
        >"$share/applications/org.grassfield.Messages.desktop"
      cp "$root/branding/icons/apps/org.grassfield.Messages.svg" "$share/icons/hicolor/scalable/apps/"
    fi
    ;;
  *)
    echo "usage: apps/messages/build-direct.sh [--install-paths] | --tests [--asan]" >&2
    exit 2
    ;;
esac
