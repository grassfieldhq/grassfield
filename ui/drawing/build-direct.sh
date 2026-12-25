#!/usr/bin/env bash
# Direct build of the Grassfield.Drawing QML module with g++ + moc + qmltyperegistrar (no CMake needed): the capture editor's
# drawing code (apps/screenshot/src) and its scene (apps/screenshot/qml/ShapeScene.qml) for Draw on Screen, see screendrawing.h.
# Output: .dev/build/qml/Grassfield/Drawing (put .dev/build/qml on QML_IMPORT_PATH). Skipped when up to date.
# Usage: ui/drawing/build-direct.sh                  the plugin
#        ui/drawing/build-direct.sh --tests [--asan]  the unit tests: .dev/build/drawing-unit-tests (or -asan)
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(git -C "$here" rev-parse --show-toplevel)
editor=$root/apps/screenshot
out=$root/.dev/build/qml/Grassfield/Drawing
obj=$root/.dev/build/drawing-obj
sources=("$here/screendrawing.cpp" "$editor"/src/{annotations,layermodel,layers,toolcontroller,undostack}.cpp)
moc=/usr/lib/qt6/moc
qtflags=$(pkg-config --cflags Qt6Core Qt6Gui Qt6Qml)
cxxflags=(-std=c++17 -O2 -Wall -Wextra -Wno-sfinae-incomplete -fPIC -I"$here" -I"$editor/src")

if [[ ${1:-} == "--tests" ]]; then
  suffix=""
  if [[ " $* " == *" --asan "* ]]; then
    cxxflags+=(-g -fsanitize=address,undefined -fno-omit-frame-pointer)
    suffix="-asan"
  fi
  tobj=$obj/tests$suffix
  mkdir -p "$tobj"
  # shellcheck disable=SC2086
  "$moc" $qtflags "$here/screendrawing.h" -o "$tobj/moc_screendrawing.cpp"
  # shellcheck disable=SC2086
  "$moc" $qtflags "$editor/src/layermodel.h" -o "$tobj/moc_layermodel.cpp"
  # shellcheck disable=SC2046
  g++ "${cxxflags[@]}" $(pkg-config --cflags Qt6Core Qt6Gui Qt6Qml Qt6Test) "$root/tests/unit/drawing/tst_screendrawing.cpp" "${sources[@]}" "$tobj/moc_screendrawing.cpp" \
    "$tobj/moc_layermodel.cpp" $(pkg-config --libs Qt6Core Qt6Gui Qt6Qml Qt6Test) -lgtest -pthread -o "$root/.dev/build/drawing-unit-tests$suffix"
  echo "built $root/.dev/build/drawing-unit-tests$suffix"
  exit 0
fi

lib=$out/libgrassfield_drawingplugin.so
if [[ -f $lib && -f $out/qmldir && -f $out/plugin.qmltypes && -f $out/ShapeScene.qml ]]; then
  newer=$(find "$here" "$editor/src" "$editor/qml/ShapeScene.qml" -type f -newer "$lib" -print -quit)
  [[ -n $newer ]] || exit 0
fi
mkdir -p "$out" "$obj"

metatypes=/usr/lib/qt6/metatypes
# shellcheck disable=SC2086
"$moc" $qtflags -I"$editor/src" --output-json "$here/screendrawing.h" -o "$obj/moc_screendrawing.cpp"
# shellcheck disable=SC2086
"$moc" $qtflags --output-json "$editor/src/layermodel.h" -o "$obj/moc_layermodel.cpp"
foreign=()
for f in "$metatypes"/qt6{core,gui,qml}_{,*_}metatypes.json; do
  [[ -f $f ]] && foreign+=("--foreign-types=$f")
done
/usr/lib/qt6/qmltyperegistrar "${foreign[@]}" --generate-qmltypes="$out/plugin.qmltypes" --import-name=Grassfield.Drawing \
  --major-version=1 --minor-version=0 -o "$obj/registration.cpp" "$obj/moc_screendrawing.cpp.json" "$obj/moc_layermodel.cpp.json"

cp "$here/plugin.cpp" "$obj/plugin.cpp"
# shellcheck disable=SC2086
"$moc" $qtflags "$obj/plugin.cpp" -o "$obj/plugin.moc"
cp "$here/qmldir" "$editor/qml/ShapeScene.qml" "$out/"

# shellcheck disable=SC2046,SC2086
g++ "${cxxflags[@]}" -shared -I"$obj" $qtflags "${sources[@]}" "$obj/moc_screendrawing.cpp" "$obj/moc_layermodel.cpp" \
  "$obj/registration.cpp" "$obj/plugin.cpp" $(pkg-config --libs Qt6Core Qt6Gui Qt6Qml) -o "$lib"
echo "built $lib"
