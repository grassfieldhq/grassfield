#!/usr/bin/env bash
# Direct build of grassfield-connect with g++ + pkg-config (same sources and flags as CMakeLists.txt).
# Usage: bridges/connect/build-direct.sh                    the service and its programs: .dev/build/grassfield-connect, -input, -class
#        bridges/connect/build-direct.sh --tests [--asan]   the unit tests: .dev/build/connect-unit-tests[-asan]
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(git -C "$here" rev-parse --show-toplevel)
bridge=$root/bridges/menu-bridge/src
out=$root/.dev/build
mkdir -p "$out/connect-moc"

# GCC 16 warns inside Qt headers (-Wsfinae-incomplete); keep our own warnings visible.
cxxflags=(-std=c++20 -O2 -g -Wall -Wextra -Wno-sfinae-incomplete -fPIC "-DGRASSFIELD_VERSION=\"$(tr -d "[:space:]" <"$root/VERSION")\"") # VERSION: the one version source
logic=("$bridge/Safety.cpp")
for unit in Policy Grants EngineConfig Device Engine Notices PhoneNotes Activities Transfers Sender Telephony Bluetooth MediaPause Calls AlertProtocol AlertSession Advertisement PhoneAlerts TextProtocol TextSession Units PhoneTexts Peer Shown Sessions Helper SharedInput Folders People Texts ShellLink Shell Service; do
  logic+=("$here/src/$unit.cpp")
done

moc=/usr/lib/qt6/moc
[[ -x $moc ]] || moc=$(command -v moc-qt6 || command -v moc)
for class in Engine Notices PhoneNotes Activities Transfers Sender Telephony Bluetooth MediaPause Calls AlertSession Advertisement PhoneAlerts TextSession Units PhoneTexts Shown Sessions Helper SharedInput Folders Texts ShellLink Shell Service; do
  "$moc" "$here/src/$class.h" -o "$out/connect-moc/moc_$class.cpp"
  logic+=("$out/connect-moc/moc_$class.cpp")
done
# shellcheck disable=SC2207
qt=($(pkg-config --cflags --libs Qt6Core Qt6DBus Qt6Network))

if [[ ${1:-} == "--tests" ]]; then
  extra=()
  suffix=""
  if [[ ${2:-} == "--asan" ]]; then
    extra=(-fsanitize=address,undefined -fno-omit-frame-pointer)
    suffix="-asan"
  fi
  g++ "${cxxflags[@]}" "${extra[@]}" -I"$here/src" -I"$here/input" -I"$here/class" -I"$bridge" -DGRASSFIELD_CONNECT_DBUS_XML="\"$here/dbus/org.grassfield.Connect1.xml\"" \
    "$root/tests/unit/connect/tst_connect.cpp" "$root/tests/unit/connect/tst_alerts.cpp" "$root/tests/unit/connect/tst_shared.cpp" "$root/tests/unit/connect/tst_iphone.cpp" \
    "$here/input/Typist.cpp" "${logic[@]}" "${qt[@]}" -lxkbcommon -lgtest -pthread -o "$out/connect-unit-tests$suffix"
  echo "built $out/connect-unit-tests$suffix"
  exit 0
fi

"$moc" "$here/src/Wake.h" -o "$out/connect-moc/moc_Wake.cpp"
"$moc" "$bridge/BusLoss.h" -o "$out/connect-moc/moc_BusLoss.cpp"
g++ "${cxxflags[@]}" -I"$here/src" -I"$bridge" -I"$root/ui/i18n" "$here/src/main.cpp" "${logic[@]}" \
  "$out/connect-moc/moc_Wake.cpp" "$out/connect-moc/moc_BusLoss.cpp" "${qt[@]}" -o "$out/grassfield-connect"
echo "built $out/grassfield-connect"

# The plugins without code by which the engine tells what another computer can do (marker/*.cpp).
mkdir -p "$out/connect-plugins/kdeconnect"
for marker in connect pointer; do
  "$moc" "$here/marker/$marker.cpp" -o "$out/connect-moc/$marker.moc"
  g++ "${cxxflags[@]}" -shared -I"$out/connect-moc" "$here/marker/$marker.cpp" "${qt[@]}" -o "$out/connect-plugins/kdeconnect/grassfield_$marker.so"
  echo "built $out/connect-plugins/kdeconnect/grassfield_$marker.so"
done

# What kind of device this computer's Bluetooth says that it is (lot C7).
g++ "${cxxflags[@]}" "$here/class/main.cpp" -o "$out/grassfield-connect-class"
echo "built $out/grassfield-connect-class"

# What the engine forgets to tell Qt (engine/types.cpp), loaded by its start.
g++ "${cxxflags[@]}" -shared "$here/engine/types.cpp" "${qt[@]}" -o "$out/connect-plugins/engine-types.so"
echo "built $out/connect-plugins/engine-types.so"

# One pointer and keyboard for several devices: the only program that links libei, Wayland and xkbcommon.
gen=$out/connect-input
mkdir -p "$gen"
units=()
for protocol in virtual-keyboard-unstable-v1 wlr-virtual-pointer-unstable-v1 xdg-output-unstable-v1; do
  wayland-scanner client-header "$here/protocols/$protocol.xml" "$gen/$protocol-client-protocol.h"
  wayland-scanner private-code "$here/protocols/$protocol.xml" "$gen/$protocol-protocol.c"
  gcc -O2 -fPIC -c "$gen/$protocol-protocol.c" -o "$gen/$protocol.o"
  units+=("$gen/$protocol.o")
done
for class in InputServer VirtualInput RemoteDesktop PointerReturn; do
  "$moc" "$here/input/$class.h" -o "$gen/moc_$class.cpp"
  units+=("$gen/moc_$class.cpp")
done
# shellcheck disable=SC2207
input=($(pkg-config --cflags --libs libeis-1.0 wayland-client xkbcommon))
g++ "${cxxflags[@]}" -I"$here/input" -I"$here/src" -I"$gen" "$here"/input/*.cpp "${units[@]}" "${qt[@]}" "${input[@]}" -o "$out/grassfield-connect-input"
echo "built $out/grassfield-connect-input"
