#!/usr/bin/env bash
# Direct build of grassfield-preview with g++ (CMake is not installed yet; see CMakeLists.txt).
# Output: .dev/build/grassfield-preview. The dev binary reads the repository QML directory.
# Usage: apps/preview/build-direct.sh [--install-paths]   (--install-paths bakes /usr/share paths)
#        apps/preview/build-direct.sh --tests             (only the logic unit tests: .dev/build/preview-unit-tests)
# QtPdf/QtPdfQuick and QtMultimedia are QML modules loaded at run time (not linked); they are checked here.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(git -C "$here" rev-parse --show-toplevel)
out=$root/.dev/build
mkdir -p "$out"

# GCC 16 warns inside Qt headers (-Wsfinae-incomplete); keep our own warnings visible.
cxxflags=(-std=c++17 -O2 -Wall -Wextra -Wno-sfinae-incomplete -fPIC "-DGRASSFIELD_VERSION=\"$(tr -d "[:space:]" <"$root/VERSION")\"") # VERSION: the one version source

# Shared with Grassfield Files (Qt Core only), as in CMakeLists.txt.
files=$here/../files/src
files_logic=("$files/filelogic.cpp" "$files/launchguard.cpp" "$files/archivelogic.cpp" "$files/folderstylelogic.cpp" "$files/folderstylestore.cpp" "$files/taglogic.cpp" "$files/tagstore.cpp")
# KDE Frameworks 6 ship CMake configs only (no pkg-config files).
kf=(-I/usr/include/KF6/KService -I/usr/include/KF6/KCoreAddons -I/usr/include/KF6/KConfig -I/usr/include/KF6/KConfigCore)

if [[ ${1:-} == "--tests" ]]; then
  # tst_previewapp needs the backend (previewapp.cpp, its moc, Qt Quick for the image provider).
  moc=/usr/lib/qt6/moc
  [[ -x $moc ]] || moc=$(command -v moc-qt6 || command -v moc)
  "$moc" "$here/src/previewapp.h" -o "$out/moc_previewapp_tests.cpp"
  "$moc" "$here/src/glanceinput.h" -o "$out/moc_glanceinput_tests.cpp"
  "$moc" "$here/src/officepreview.h" -o "$out/moc_officepreview_tests.cpp"
  "$moc" "$here/src/archivecontents.h" -o "$out/moc_archivecontents_tests.cpp"
  # shellcheck disable=SC2046
  g++ "${cxxflags[@]}" -I"$here/src" -I"$here/../files/src" -I"$here/.." "${kf[@]}" $(pkg-config --cflags Qt6Core Qt6Gui Qt6Qml Qt6Quick Qt6DBus) \
    "$root/tests/unit/preview/tst_previewlogic.cpp" "$root/tests/unit/preview/tst_shortcutstyle.cpp" "$root/tests/unit/preview/tst_previewapp.cpp" \
    "$root/tests/unit/preview/tst_itemcard.cpp" "$root/tests/unit/preview/tst_glanceinput.cpp" "$root/tests/unit/preview/tst_officepreview.cpp" "$root/tests/unit/preview/tst_archivecontents.cpp" \
    "$here/src/previewlogic.cpp" "$here/src/previewapp.cpp" "$here/src/itemcard.cpp" "$here/src/glanceinput.cpp" \
    "$here/src/officesandbox.cpp" "$here/../confine.cpp" "$here/src/officepreview.cpp" "$here/src/archivecontents.cpp" "$out/moc_previewapp_tests.cpp" "$out/moc_glanceinput_tests.cpp" "$out/moc_officepreview_tests.cpp" "$out/moc_archivecontents_tests.cpp" \
    "${files_logic[@]}" \
    $(pkg-config --libs Qt6Core Qt6Gui Qt6Qml Qt6Quick Qt6DBus) -lKF6Service -lKF6CoreAddons -lgtest -lgtest_main -pthread \
    -o "$out/preview-unit-tests"
  echo "built $out/preview-unit-tests"
  exit 0
fi

pkg-config --exists Qt6Pdf Qt6PdfQuick Qt6Multimedia || echo "build-direct: warning: Qt6Pdf/Qt6PdfQuick/Qt6Multimedia missing (PDF and media views need them at run time)" >&2

defs=()
if [[ ${1:-} != "--install-paths" ]]; then
  defs+=("-DGRASSFIELD_PREVIEW_QML_DIR=\"$here/qml\"")
fi

moc=/usr/lib/qt6/moc
[[ -x $moc ]] || moc=$(command -v moc-qt6 || command -v moc)
"$moc" "$here/src/previewapp.h" -o "$out/moc_previewapp.cpp"
"$moc" "$here/src/glanceinput.h" -o "$out/moc_glanceinput.cpp"
"$moc" "$here/src/officepreview.h" -o "$out/moc_officepreview.cpp"
"$moc" "$here/src/archivecontents.h" -o "$out/moc_archivecontents.cpp"

# shellcheck disable=SC2046
g++ "${cxxflags[@]}" "${defs[@]}" \
  -I"$here/src" -I"$here/../files/src" -I"$here/.." -I"$root/ui/i18n" -I"$out" "${kf[@]}" \
  $(pkg-config --cflags Qt6Gui Qt6Qml Qt6Quick Qt6DBus) $(pkg-config --cflags wayland-client) -I/usr/include/qt6/QtGui/$(pkg-config --modversion Qt6Gui) -I/usr/include/qt6/QtGui/$(pkg-config --modversion Qt6Gui)/QtGui -I/usr/include/qt6/QtCore/$(pkg-config --modversion Qt6Gui) \
  "$here/src/main.cpp" "$here/src/previewapp.cpp" "$here/src/previewlogic.cpp" "$here/src/itemcard.cpp" "$here/src/glanceinput.cpp" "$here/src/officesandbox.cpp" "$here/../confine.cpp" "$here/src/officepreview.cpp" "$here/src/archivecontents.cpp" \
  "${files_logic[@]}" "$out/moc_previewapp.cpp" "$out/moc_glanceinput.cpp" "$out/moc_officepreview.cpp" "$out/moc_archivecontents.cpp" \
  $(pkg-config --libs Qt6Gui Qt6Qml Qt6Quick Qt6DBus) -lKF6Service -lKF6CoreAddons -lwayland-client \
  -o "$out/grassfield-preview"
echo "built $out/grassfield-preview"

# What a PDF says of itself, for Files (ADR-0087).
# shellcheck disable=SC2046
g++ "${cxxflags[@]}" "$here/src/pdffacts_main.cpp" $(pkg-config --cflags Qt6Core Qt6Pdf) $(pkg-config --libs Qt6Core Qt6Pdf) -o "$out/grassfield-pdf-facts"
echo "built $out/grassfield-pdf-facts"
