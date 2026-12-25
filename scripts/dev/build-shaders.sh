#!/usr/bin/env bash
# Build the Qt shaders of ui/Grassfield/Ui/shaders and apps/terminal/shaders (*.frag, *.vert -> *.qsb with qsb) and record the
# source hashes.
#
#   scripts/dev/build-shaders.sh           rebuild every .qsb (writes SOURCES.sha256 in each folder)
#   scripts/dev/build-shaders.sh --check   exit 1 if a source changed since its .qsb was built (no build; used by `just check`)
#
# The .qsb files are committed (QML loads them from the installed module directory and the Terminal has its own in its resources;
# there is no shader build at install time), so a shader edit must be followed by this script. The check compares source hashes,
# not bytes: qsb output depends on the Qt version, the source does not.
set -euo pipefail
shopt -s nullglob
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
dirs=("$root/ui/Grassfield/Ui/shaders" "$root/apps/terminal/shaders")
qsb=/usr/lib/qt6/bin/qsb

current() { (cd "$1" && sha256sum -- *.frag *.vert); }

# built SOURCE: the .qsb on standard output. A vertex shader also gets the variant the scene graph batches with (-b).
built() {
  if [[ $1 == *.vert ]]; then
    "$qsb" --qt6 -b -o /dev/stdout "$1"
  else
    "$qsb" --qt6 -o /dev/stdout "$1"
  fi
}

if [[ ${1:-} == --check ]]; then
  for dir in "${dirs[@]}"; do
    sums=$dir/SOURCES.sha256
    [[ -f $sums ]] || { echo "build-shaders: $sums missing (run scripts/dev/build-shaders.sh)" >&2; exit 1; }
    for f in "$dir"/*.frag "$dir"/*.vert; do
      [[ -f $f.qsb ]] || { echo "build-shaders: ${f##*/}.qsb missing (run scripts/dev/build-shaders.sh)" >&2; exit 1; }
    done
    if ! diff <(current "$dir") "$sums" >/dev/null; then
      echo "build-shaders: a shader of ${dir#"$root"/} changed since its .qsb was built (run scripts/dev/build-shaders.sh)" >&2
      exit 1
    fi
    # The hashes say the source is the one the .qsb was built from; a rebuild must also give the committed bytes (a .qsb edited or
    # built from other contents is caught). Only where qsb is present (the output of one qsb version is stable).
    if [[ -x $qsb ]]; then
      for f in "$dir"/*.frag "$dir"/*.vert; do
        cmp -s <(built "$f") "$f.qsb" || { echo "build-shaders: ${f##*/}.qsb is not what qsb builds from its source (rebuild: scripts/dev/build-shaders.sh)" >&2; exit 1; }
      done
    fi
  done
  echo "build-shaders: up to date"
  exit 0
fi

for dir in "${dirs[@]}"; do
  for f in "$dir"/*.frag "$dir"/*.vert; do
    built "$f" >"$f.qsb"
    echo "build-shaders: ${f##*/}.qsb"
  done
  current "$dir" >"$dir/SOURCES.sha256"
done
