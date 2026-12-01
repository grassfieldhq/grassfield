#!/usr/bin/env bash
# The system QML root that qmllint reads (scripts/dev/qmllint.sh, scripts/dev/check-migrate.sh): a copy of /usr/lib/qt6/qml made of
# symlinks, without Grassfield (an installed grassfield-desktop would otherwise shadow this tree's Grassfield.Ui and
# Grassfield.I18n), in DEST, which must not exist yet.
#
# One repair for qmllint 6.12: a module whose own type file declares no type and which only imports submodules is reported as
# "Failed to import", and every type it brings in as unresolved. Omarchy's Quickshell 0.3.2.r7 builds Quickshell.Hyprland that
# way (Hyprland, HyprlandMonitor and the rest live in Quickshell.Hyprland._Ipc and its siblings), so every file importing it
# drew [import], [unresolved-type], [unqualified] and [missing-property] warnings that say nothing about the file. In the copy,
# such a module gets a qmldir that names its submodules' type files itself. Only Quickshell's modules are looked at (Qt's own
# lint as they are), Quickshell itself is not changed, and a module that declares types of its own keeps its qmldir.
# Usage: scripts/dev/qml-lint-root.sh DEST
set -euo pipefail
dest=$1
src=/usr/lib/qt6/qml
[[ ! -e $dest ]] || { echo "qml-lint-root: $dest exists" >&2; exit 2; }
mkdir -p "$dest"

# A module directory needs the repair when its own type files hold no Component and its qmldir imports submodules.
needs_merge() {
  local dir=$1 info
  [[ $dir == "$src"/Quickshell/* ]] || return 1
  grep -qE '^import ' "$dir/qmldir" 2>/dev/null || return 1
  while read -r info; do
    [[ -f $dir/$info ]] || continue
    grep -q 'Component {' "$dir/$info" && return 1
  done < <(awk '$1 == "typeinfo" { print $2 }' "$dir/qmldir")
  return 0
}

# link SRC DEST: DEST mirrors SRC, a module needing the repair is rebuilt, any directory holding one is copied as symlinks.
link() {
  local from=$1 to=$2 entry
  if [[ -f $from/qmldir ]] && needs_merge "$from"; then
    mkdir "$to"
    for entry in "$from"/*; do
      [[ ${entry##*/} == qmldir ]] || ln -s "$entry" "$to/"
    done
    {
      awk '$1 == "module" || $1 == "depends" { print }' "$from/qmldir"
      awk '$1 == "typeinfo" { print }' "$from/qmldir"
      local sub
      for sub in $(awk '$1 == "import" { print $2 }' "$from/qmldir"); do
        local subdir=${sub#"$(awk '$1 == "module" { print $2; exit }' "$from/qmldir")".}
        [[ -f $from/$subdir/qmldir ]] || continue
        awk -v d="$subdir" '$1 == "typeinfo" { print "typeinfo " d "/" $2 } $1 == "depends" { print }' "$from/$subdir/qmldir"
      done
    } | awk '!seen[$0]++' >"$to/qmldir"
    return
  fi
  if [[ -d $from ]] && find "$from" -mindepth 2 -name qmldir -print -quit | grep -q . && contains_merge "$from"; then
    mkdir "$to"
    for entry in "$from"/*; do
      link "$entry" "$to/${entry##*/}"
    done
    return
  fi
  ln -s "$from" "$to"
}

# Whether a module needing the repair lies under DIR.
contains_merge() {
  local q
  while read -r q; do
    needs_merge "${q%/qmldir}" && return 0
  done < <(find "$1" -mindepth 2 -name qmldir)
  return 1
}

for entry in "$src"/*; do
  [[ ${entry##*/} == Grassfield ]] && continue
  link "$entry" "$dest/${entry##*/}"
done
