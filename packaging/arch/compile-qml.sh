#!/usr/bin/env bash
# compile-qml.sh DIR...: compiles every .qml and .js file below the folders to bytecode beside it (Core.qml -> Core.qmlc, Logic.js ->
# Logic.jsc), which Qt loads instead of compiling the source (qtdeclarative, ExecutableCompilationUnit::loadFromDisk: the file's own
# path with a "c", before the person's cache). Run by the PKGBUILD on the packaged trees: without it the first login after an
# installation or an update compiled 341 files while the desktop was starting, 9 s more on the test laptop, then minutes of work
# behind (usage audit of 24 December, A11-59, A11-04; ADR-0056 amendment 3).
#
# Qt takes a compiled file only from its own exact version (6.12.0 for 6.12.0): after a Qt update the files are ignored and Qt's cache in
# the person's folder does the work, as before. It does not compare the source's date: whoever changes a file of an installed tree by
# hand removes the compiled one beside it.
set -euo pipefail
(($#)) || { echo "usage: compile-qml.sh DIR..." >&2; exit 2; }
gen=${QMLCACHEGEN:-}
if [[ -z $gen ]]; then
  for gen in /usr/lib/qt6/qmlcachegen "$(command -v qmlcachegen || true)"; do [[ -x $gen ]] && break; done
fi
[[ -x $gen ]] || { echo "compile-qml: qmlcachegen (qt6-declarative) is not installed" >&2; exit 1; }
export gen
# shellcheck disable=SC2016  # the inner shell's own variables
find "$@" -type f \( -name '*.qml' -o -name '*.js' \) -print0 |
  xargs -0 -r -P "$(nproc)" -n 8 bash -c 'for f; do "$gen" --only-bytecode -o "${f}c" "$f" || { echo "compile-qml: $f" >&2; exit 255; }; done' _
find "$@" -type f -name '*.aotstats' -delete
echo "compile-qml: $(find "$@" -type f \( -name '*.qmlc' -o -name '*.jsc' \) | wc -l) files compiled"
