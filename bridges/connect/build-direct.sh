#!/usr/bin/env bash
# Direct build of grassfield-connect with g++ + pkg-config (same sources and flags as CMakeLists.txt).
# Usage: bridges/connect/build-direct.sh                    the service: .dev/build/grassfield-connect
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
for unit in Policy Grants EngineConfig Device Engine Notices PhoneNotes Activities Transfers Sender Telephony Bluetooth MediaPause Calls AlertProtocol AlertSession Advertisement PhoneAlerts Peer Shown Sessions ShellLink Shell Service; do
  logic+=("$here/src/$unit.cpp")
done

moc=/usr/lib/qt6/moc
[[ -x $moc ]] || moc=$(command -v moc-qt6 || command -v moc)
for class in Engine Notices PhoneNotes Activities Transfers Sender Telephony Bluetooth MediaPause Calls AlertSession Advertisement PhoneAlerts Shown Sessions ShellLink Shell Service; do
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
  g++ "${cxxflags[@]}" "${extra[@]}" -I"$here/src" -I"$bridge" -DGRASSFIELD_CONNECT_DBUS_XML="\"$here/dbus/org.grassfield.Connect1.xml\"" \
    "$root/tests/unit/connect/tst_connect.cpp" "$root/tests/unit/connect/tst_alerts.cpp" "${logic[@]}" "${qt[@]}" -lgtest -pthread -o "$out/connect-unit-tests$suffix"
  echo "built $out/connect-unit-tests$suffix"
  exit 0
fi

"$moc" "$here/src/Wake.h" -o "$out/connect-moc/moc_Wake.cpp"
"$moc" "$bridge/BusLoss.h" -o "$out/connect-moc/moc_BusLoss.cpp"
g++ "${cxxflags[@]}" -I"$here/src" -I"$bridge" -I"$root/ui/i18n" "$here/src/main.cpp" "${logic[@]}" \
  "$out/connect-moc/moc_Wake.cpp" "$out/connect-moc/moc_BusLoss.cpp" "${qt[@]}" -o "$out/grassfield-connect"
echo "built $out/grassfield-connect"

# The plugin without code by which Grassfield computers know each other (marker/Marker.cpp).
mkdir -p "$out/connect-plugins/kdeconnect"
"$moc" "$here/marker/Marker.cpp" -o "$out/connect-moc/Marker.moc"
g++ "${cxxflags[@]}" -shared -I"$out/connect-moc" "$here/marker/Marker.cpp" "${qt[@]}" -o "$out/connect-plugins/kdeconnect/grassfield_connect.so"
echo "built $out/connect-plugins/kdeconnect/grassfield_connect.so"
