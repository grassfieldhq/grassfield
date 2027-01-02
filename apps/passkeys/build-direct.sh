#!/usr/bin/env bash
# Direct build of Grassfield's passkeys with g++ (see CMakeLists.txt). Output: .dev/build/grassfield-passkeys, -broker and -window.
# Usage: apps/passkeys/build-direct.sh
#        apps/passkeys/build-direct.sh --tests [--asan]   (.dev/build/passkeys-unit-tests, or -asan with
#                                                           -fsanitize=address,undefined)
#        apps/passkeys/build-direct.sh --asan             (the three programs, each with -asan at its end)
#        apps/passkeys/build-direct.sh --out DIR          (into DIR instead of .dev/build)
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(git -C "$here" rev-parse --show-toplevel)
out=$root/.dev/build
tests=0
suffix=""
# GCC 16 warns inside Qt headers (-Wsfinae-incomplete); keep our own warnings visible.
cxxflags=(-std=c++20 -O2 -Wall -Wextra -Wno-sfinae-incomplete -fPIC)
while (($#)); do
  case $1 in
    --tests) tests=1 ;;
    --asan) cxxflags+=(-O1 -g -fsanitize=address,undefined -fno-omit-frame-pointer); suffix="-asan" ;;
    --out) out=$2; shift ;;
    *) echo "usage: $0 [--tests] [--asan] [--out DIR]" >&2; exit 2 ;;
  esac
  shift
done
obj=$out/passkeys-obj$suffix
mkdir -p "$obj"

moc=$(pkg-config --variable=libexecdir Qt6Core)/moc
[[ -x $moc ]] || moc=/usr/lib/qt6/moc
for header in person consent link daemon; do
  "$moc" "$here/src/$header.h" -o "$obj/moc_$header.cpp"
done

# shellcheck disable=SC2207
flags=("${cxxflags[@]}" -I"$here/src" -I"$here/broker" -I"$here/.." $(pkg-config --cflags Qt6Core Qt6DBus libsecret-1 libcrypto libsystemd))
# shellcheck disable=SC2207
libs=($(pkg-config --libs Qt6Core Qt6DBus libsecret-1 libcrypto libsystemd))
session=("$here"/src/{cbor,ctaphid,keys,authenticator,shown,vault,person,consent,link,daemon,control}.cpp "$obj"/moc_{person,consent,link,daemon}.cpp)
sources=("${session[@]}" "$here/broker/broker.cpp")
if ((tests)); then
  sources+=("$root"/tests/unit/passkeys/tst_*.cpp)
else
  sources+=("$here/src/main.cpp")
fi
# Two compilers at a time: Qt's D-Bus headers and gtest make each of them heavy.
objects=() status=0
for source in "${sources[@]}"; do
  object=$obj/$(basename "$source" .cpp).o
  objects+=("$object")
  while (($(jobs -rp | wc -l) >= 2)); do wait -n || status=1; done
  g++ "${flags[@]}" -c "$source" -o "$object" &
done
while (($(jobs -rp | wc -l))); do wait -n || status=1; done
((status == 0)) || { echo "build-direct: compilation failed" >&2; exit 1; }

if ((tests)); then
  g++ "${cxxflags[@]}" "${objects[@]}" "${libs[@]}" -lgtest -lgtest_main -pthread -o "$out/passkeys-unit-tests$suffix"
  echo "built $out/passkeys-unit-tests$suffix"
  exit 0
fi
g++ "${cxxflags[@]}" "${objects[@]}" "${libs[@]}" -o "$out/grassfield-passkeys$suffix"
echo "built $out/grassfield-passkeys$suffix"
# shellcheck disable=SC2046
g++ "${cxxflags[@]}" "$here/broker/main.cpp" "$obj/broker.o" $(pkg-config --cflags --libs libsystemd) -o "$out/grassfield-passkeys-broker$suffix"
echo "built $out/grassfield-passkeys-broker$suffix"
qtver=$(pkg-config --modversion Qt6Gui)
"$moc" "$here/window/main.cpp" -o "$obj/main.moc"
"$moc" "$root/apps/screenshot/src/appearance.h" -o "$obj/moc_appearance.cpp"
# shellcheck disable=SC2046
g++ "${cxxflags[@]}" "-DGRASSFIELD_PASSKEYS_QML_DIR=\"$here/qml\"" -I"$obj" -I"$here/.." -I"$root/apps/screenshot/src" -I"$root/ui/i18n" \
  $(pkg-config --cflags Qt6Gui Qt6Qml Qt6Quick wayland-client) \
  -I"/usr/include/qt6/QtGui/$qtver" -I"/usr/include/qt6/QtGui/$qtver/QtGui" -I"/usr/include/qt6/QtCore/$qtver" \
  "$here/window/main.cpp" "$root/apps/screenshot/src/appearance.cpp" "$obj/moc_appearance.cpp" $(pkg-config --libs Qt6Gui Qt6Qml Qt6Quick wayland-client) -o "$out/grassfield-passkeys-window$suffix"
echo "built $out/grassfield-passkeys-window$suffix"
