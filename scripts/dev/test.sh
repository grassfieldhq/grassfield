#!/usr/bin/env bash
# Offscreen tests (L0): QML TestCase files under tests/unit/, tests/shell, tests/security, gtest suites, compositor unit tests.
#
#   scripts/dev/test.sh [--layer data|logic|headless|nested|visual[,...]] [--share I/N] [--skip-gtest | --gtest-shard I/N]
#
# The layer of every test is in tests/inventory.json (docs/testing/README.md). Without --layer the run is what it always
# was: data, logic and headless, plus the tests/shell scripts of the nested layer (they SKIP themselves without a nested
# session). `--layer nested` runs only those scripts; nested and visual tests that are bare commands (just visual,
# tests/compositor/*.sh, ...) are never started here, they are counted as "manual" in the summary.
# A per-layer summary of pass, fail, skip and manual is printed at the end, and the run fails when a layer it covered
# reported no result (tests/ci/inventory.py --results).
# The gtest suites (built here, twice with the sanitizers: by far the longest part) can be split over parallel CI jobs without
# dropping any: `--skip-gtest` runs the layers without them; `--gtest-shard I/N` (not with --skip-gtest, and alone: no layer) runs
# only the suites of shard I of N and fails when it ran none, or when every suite it ran was skipped. With N = 4 the suites go to
# the shards by their measured wall time (gtest_shard4 below); any other N, or a suite not in the table, falls back to the
# suite's position K in this file, K mod N. The N shards together are the suites of `--layer logic` (ci.yml's matrix).
# `--share I/N` (with --layer) runs one in N of the programs of those layers, in turn: the QML files under tests/unit are one
# program, those under tests/security another, and each folder with a shell.qml and each script is one. The N shares together
# are the whole layer; the gtest suites are not shared this way.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"
# Inside the owner's real Grassfield session (GRASSFIELD_SESSION=1 in every terminal there) the suite runs at a low
# priority and builds on two jobs, so it never makes the session stall (2026-10-25: load 32 on 8 threads).
if [[ ${GRASSFIELD_SESSION:-} == 1 ]]; then
  renice -n 15 -p $$ >/dev/null 2>&1 || true
  export CMAKE_BUILD_PARALLEL_LEVEL=${CMAKE_BUILD_PARALLEL_LEVEL:-2}
fi

layers_all=(data logic headless nested visual)
requested=()
explicit=0
skip_gtest=0
shard_mode=0
shard_i=0
shard_n=1
share_i=0
share_n=1
while (($#)); do
  case $1 in
    --skip-gtest)
      skip_gtest=1
      shift
      ;;
    --gtest-shard | --gtest-shard=*)
      if [[ $1 == --gtest-shard ]]; then
        shard=${2:-}
        shift 2 || shift
      else
        shard=${1#--gtest-shard=}
        shift
      fi
      [[ $shard =~ ^([0-9]+)/([1-9][0-9]*)$ ]] && ((BASH_REMATCH[1] < BASH_REMATCH[2])) \
        || { echo "test.sh: --gtest-shard needs I/N with 0 <= I < N" >&2; exit 2; }
      shard_i=${BASH_REMATCH[1]}
      shard_n=${BASH_REMATCH[2]}
      shard_mode=1
      explicit=1
      ;;
    --share | --share=*)
      if [[ $1 == --share ]]; then
        share=${2:-}
        shift 2 || shift
      else
        share=${1#--share=}
        shift
      fi
      [[ $share =~ ^([0-9]+)/([1-9][0-9]*)$ ]] && ((BASH_REMATCH[1] < BASH_REMATCH[2])) \
        || { echo "test.sh: --share needs I/N with 0 <= I < N" >&2; exit 2; }
      share_i=${BASH_REMATCH[1]}
      share_n=${BASH_REMATCH[2]}
      ;;
    --layer)
      [[ -n ${2:-} ]] || { echo "test.sh: --layer needs a value" >&2; exit 2; }
      IFS=, read -r -a more <<<"$2"
      requested+=("${more[@]}")
      explicit=1
      shift 2
      ;;
    --layer=*)
      IFS=, read -r -a more <<<"${1#--layer=}"
      requested+=("${more[@]}")
      explicit=1
      shift
      ;;
    -h | --help)
      sed -n '2,/^set -/p' "$0" | sed '$d;s/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "test.sh: unknown argument $1 (try --help)" >&2
      exit 2
      ;;
  esac
done
((explicit)) || requested=(data logic headless nested)
if ((skip_gtest && shard_mode)); then echo "test.sh: --skip-gtest and --gtest-shard exclude each other" >&2; exit 2; fi
if ((shard_mode)) && ((${#requested[@]})); then echo "test.sh: --gtest-shard runs no layer: it does not go with --layer" >&2; exit 2; fi
if ((share_n > 1)) && ((shard_mode || !${#requested[@]} || !explicit)); then echo "test.sh: --share divides the layers named with --layer" >&2; exit 2; fi
declare -A selected=()
for l in "${requested[@]}"; do
  [[ " ${layers_all[*]} " == *" $l "* ]] || { echo "test.sh: unknown layer '$l' (${layers_all[*]})" >&2; exit 2; }
  selected[$l]=1
done
want() { [[ -n ${selected[$1]:-} ]]; }
# The gtest suites go with the logic layer unless left out; a shard (--gtest-shard) selects them without any layer.
if ((shard_mode)) || { ((!skip_gtest)) && want logic; }; then selected[gtest]=1; fi

status=0
# Skipped checks are reported on their own (a SKIP line is never a pass): every line with "SKIP" printed by a test or
# by this script is collected here and repeated in the summary at the end.
skips=()
collect_skips() { local line; while IFS= read -r line; do [[ $line == *SKIP* ]] && skips+=("$line"); done <<<"$1"; return 0; }
skip() { echo "SKIP: $1"; skips+=("SKIP: $1"); }
load_above_cores() { awk -v n="$(nproc)" '{ exit !($1 > n) }' /proc/loadavg; }
# Offscreen tests must not load the desktop's platform theme (QT_QPA_PLATFORMTHEME=gtk3 calls gtk_init, which
# needs a display and fails inside the Claude Code sandbox).
unset QT_QPA_PLATFORMTHEME
# The environment the security checks assume: a umask that gives no write to group or others (the code refuses folders others
# can write, so under umask 0000 a dozen tests fail for the right reason), and an init that reaps orphans (tests that check a
# child died with its parent read a zombie as alive). Said once, before anything runs; nothing is changed.
if (( (8#$(umask) & 8#022) == 8#022 )); then :; else
  echo "NOTE: umask $(umask) lets group or others write: the folder checks refuse what this run makes (use umask 022; docs/testing/README.md)" >&2
fi
if [[ $(ps -o comm= -p 1 2>/dev/null) == sleep ]]; then
  echo "NOTE: PID 1 is sleep, which reaps no orphan: the parent-death checks will see zombies as alive (docs/testing/README.md)" >&2
fi
# Scratch dir for tests that write files (removed on exit).
export GRASSFIELD_TEST_TMP="$root/.dev/test-tmp.$$"
mkdir -p "$GRASSFIELD_TEST_TMP"
# Text is measured in this tree's typefaces (ADR-0121), as in a dev session.
FONTCONFIG_FILE=$(. scripts/dev/devenv.sh && echo "$FONTCONFIG_FILE") && export FONTCONFIG_FILE
trap 'rm -rf "$GRASSFIELD_TEST_TMP"' EXIT

# The inventory: layer and runner of every test, and the gate (static part) before anything runs.
python3 -I tests/ci/inventory.py || exit 1
declare -A inv_layer=() inv_runner=()
declare -A manual=()
while IFS=$'\t' read -r p l r; do
  inv_layer[$p]=$l
  inv_runner[$p]=$r
  [[ $r == bare ]] && manual[$l]=$((${manual[$l]:-0} + 1))
done < <(python3 -I tests/ci/inventory.py --map)

# Whether the next program of the chosen layers is this share's (--share): each takes its turn, whatever it is.
share_turn=0
my_turn() { local k=$share_turn; share_turn=$((share_turn + 1)); ((k % share_n == share_i)); }

# One record per check: layer, id, pass|fail|skip (tests/ci/inventory.py --results reads it).
results="$GRASSFIELD_TEST_TMP/results.tsv"
: >"$results"
record() { printf '%s\t%s\t%s\n' "$1" "$2" "$3" >>"$results"; }
# The layer of a registered path; an unregistered path is a failure (the static gate reports it too).
layer_of() {
  if [[ -z ${inv_layer[$1]:-} ]]; then echo "FAIL: $1 is not in tests/inventory.json" >&2; return 1; fi
  echo "${inv_layer[$1]}"
}
# Ran with exit code $3 and output $4: record pass, fail or skip (a SKIP line and no PASS line means nothing was verified).
record_run() {
  local layer=$1 id=$2 rc=$3 out=${4:-}
  if ((rc != 0)); then record "$layer" "$id" fail
  elif [[ $out == *SKIP* && $out != *PASS* ]]; then record "$layer" "$id" skip
  else record "$layer" "$id" pass
  fi
}

# --- headless: QML TestCase files under tests/unit -------------------------------------------------------------
if want headless && compgen -G "tests/unit/tst_*.qml" >/dev/null && my_turn; then
  rc=0
  unit_out=$(QML_XHR_ALLOW_FILE_READ=1 QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -import ui -input tests/unit 2>&1) || rc=1
  echo "$unit_out"
  # A failing case fails the run even if the runner exited 0.
  if grep -qE '^FAIL' <<<"$unit_out"; then rc=1; fi
  # Gate Q2: a QML runtime error of a product file (TypeError, binding loop, ...) fails the run even when every case passed.
  python3 -I tests/ci/qml_warnings.py <<<"$unit_out" || rc=1
  ((rc == 0)) || status=1
  record_run headless "tests/unit (qmltestrunner)" "$rc" "PASS"
  # The device pixel grid at the fractional and the double scale too (ADR-0073; UI audit of 2026-12-12, C2: the run above is at
  # scale 1 only, and QT_SCALE_FACTOR holds for the whole process, so each scale is a run of its own).
  for scale in 1.25 2; do
    rc=0
    grid_out=$(QML_XHR_ALLOW_FILE_READ=1 QT_QPA_PLATFORM=offscreen QT_SCALE_FACTOR=$scale /usr/lib/qt6/bin/qmltestrunner -import ui -input tests/unit/tst_pixelgrid.qml 2>&1) || rc=1
    echo "$grid_out"
    if grep -qE '^FAIL' <<<"$grid_out"; then rc=1; fi
    python3 -I tests/ci/qml_warnings.py <<<"$grid_out" || rc=1
    ((rc == 0)) || status=1
    record_run headless "tests/unit/tst_pixelgrid.qml at scale $scale" "$rc" "PASS"
  done
  # The Grassfield mark's horizon line on whole device pixels with the window itself at a fractional and a double scale
  # (ADR-0040; GrassfieldMark): 1.25 (the owner's panel), 1.5 and 2.
  for scale in 1.25 1.5 2; do
    rc=0
    mark_out=$(QML_XHR_ALLOW_FILE_READ=1 QT_QPA_PLATFORM=offscreen QT_SCALE_FACTOR=$scale /usr/lib/qt6/bin/qmltestrunner -import ui -input tests/unit/tst_grassfieldmark.qml 2>&1) || rc=1
    echo "$mark_out"
    if grep -qE '^FAIL' <<<"$mark_out"; then rc=1; fi
    python3 -I tests/ci/qml_warnings.py <<<"$mark_out" || rc=1
    ((rc == 0)) || status=1
    record_run headless "tests/unit/tst_grassfieldmark.qml at scale $scale" "$rc" "PASS"
  done
fi
# Security module logic (lock state machine and controller, polkit dialog model, idle timings).
# `import qs.<dir>` resolves through a temporary import root holding a `qs` -> shell symlink.
if want headless && compgen -G "tests/security/tst_*.qml" >/dev/null && my_turn; then
  qs_root=$(mktemp -d)
  ln -s "$root/shell" "$qs_root/qs"
  rc=0
  # QML_XHR_ALLOW_FILE_READ: tst_lockbackdrop.qml reads the module's sources (as tests/unit does).
  QML_XHR_ALLOW_FILE_READ=1 QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -import ui -import "$qs_root" -input tests/security || rc=1
  rm -rf "$qs_root"
  ((rc == 0)) || status=1
  record_run headless "tests/security (qmltestrunner)" "$rc" "PASS"
fi
# Quickshell-level tests (real stores and files, reloads, hostile files): each tests/shell/<name>/shell.qml and
# tests/security/<name>/shell.qml prints PASS/FAIL. Run offscreen and detached from any compositor session.
# The i18n tests import the Grassfield.I18n plugin and read the compiled catalogs; Draw on Screen imports Grassfield.Drawing.
if want headless; then
  ui/i18n/build-direct.sh >/dev/null
  ui/drawing/build-direct.sh >/dev/null
  scripts/dev/i18n-build.sh >/dev/null
fi
for dir in tests/shell/*/ tests/security/*/; do
  [[ -f ${dir}shell.qml ]] || continue
  layer=$(layer_of "${dir}shell.qml") || { status=1; continue; }
  want "$layer" || continue
  my_turn || continue
  # Private runtime/cache dirs: works inside the Claude Code sandbox (no writes to /run/user or ~/.cache).
  mkdir -p -m 700 "$GRASSFIELD_TEST_TMP/runtime" "$GRASSFIELD_TEST_TMP/cache"
  # A test that loads the real notification singleton carries a `dev-session` marker file: it runs as a dev session
  # (GRASSFIELD_DEV=1: no D-Bus server on the owner's bus) with its state and config under the scratch dir, its own
  # (a settings file one test writes, e.g. notif_image_files, made the next one start on it: search_clipboard failed).
  dev_env=()
  scratch=${dir%/}
  scratch=${scratch//\//_}
  mkdir -p -m 700 "$GRASSFIELD_TEST_TMP/state" "$GRASSFIELD_TEST_TMP/config"
  # A test that runs real, heavy work (the cursor builder) names its own limit in a `timeout` marker file (seconds).
  limit=60
  if [[ -f ${dir}timeout ]]; then
    limit=$(<"${dir}timeout")
    [[ $limit =~ ^[0-9]+$ ]] || { echo "FAIL: ${dir}timeout is not a number of seconds"; status=1; record "$layer" "${dir}shell.qml" fail; continue; }
  fi
  [[ -f ${dir}dev-session ]] && dev_env=(-u DBUS_SESSION_BUS_ADDRESS -u GRASSFIELD_SESSION GRASSFIELD_DEV=1 GRASSFIELD_STATE_HOME="$GRASSFIELD_TEST_TMP/state/$scratch" GRASSFIELD_CONFIG_HOME="$GRASSFIELD_TEST_TMP/config/$scratch")
  # A `visual-fixtures` marker (with dev-session) adds the fixtures' gate: the services answer as on a fully equipped machine (a
  # PipeWire sink, a backlight), so a test of what such a machine shows does not depend on this one.
  [[ -f ${dir}dev-session && -f ${dir}visual-fixtures ]] && dev_env+=(GRASSFIELD_VISUAL_FIXTURES=1)
  out=$(env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE "${dev_env[@]}" QT_QPA_PLATFORM=offscreen QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml" GRASSFIELD_TRANSLATIONS_DIR="$root/.dev/translations" GRASSFIELD_LANG=en \
    XDG_RUNTIME_DIR="$GRASSFIELD_TEST_TMP/runtime" XDG_CACHE_HOME="$GRASSFIELD_TEST_TMP/cache" \
    timeout "$limit" qs -p "$dir" --no-color 2>&1) || { echo "$out"; echo "FAIL: $dir"; status=1; record "$layer" "${dir}shell.qml" fail; continue; }
  echo "$out" | grep -E "PASS|FAIL|SKIP" || { echo "$out"; status=1; }
  collect_skips "$out"
  # Gate Q2 (see the unit run above). A test that provokes binding loops on purpose (the shell's own recovery from one) names
  # the properties in a `binding-loops` marker file, one per line; any other loop fails.
  loops=()
  if [[ -f ${dir}binding-loops ]]; then
    while IFS= read -r prop; do [[ -n $prop ]] && loops+=(--allow-loop "$prop"); done <"${dir}binding-loops"
  fi
  python3 -I tests/ci/qml_warnings.py "${loops[@]}" <<<"$out" || { status=1; record "$layer" "${dir}shell.qml" fail; continue; }
  if grep -q "FAIL" <<<"$out"; then
    # A timing budget measured on a saturated machine says nothing about the code: a test with a `load-sensitive`
    # marker that fails while the 1-minute load is above the core count is reported as not judged (a SKIP, never a
    # pass). The budget itself is a gate measurement for a quiet machine (just gate).
    if [[ -f ${dir}load-sensitive ]] && load_above_cores; then
      skip "${dir}: timing budget not judged at load $(cut -d' ' -f1 /proc/loadavg) (above $(nproc) cores)"
      record "$layer" "${dir}shell.qml" skip
      continue
    fi
    status=1; record "$layer" "${dir}shell.qml" fail; continue
  fi
  if grep -q "PASS" <<<"$out"; then record "$layer" "${dir}shell.qml" pass; elif grep -q SKIP <<<"$out"; then record "$layer" "${dir}shell.qml" skip; else status=1; record "$layer" "${dir}shell.qml" fail; fi
done
# The CMake build of ui/i18n (packaging/arch/PKGBUILD) installs a loadable plugin: i18n_live runs against it (in every share).
if want headless; then
  if command -v cmake >/dev/null && command -v ninja >/dev/null; then
    if scripts/dev/i18n-cmake-check.sh; then record headless scripts/dev/i18n-cmake-check.sh pass
    else echo "FAIL: scripts/dev/i18n-cmake-check.sh"; status=1; record headless scripts/dev/i18n-cmake-check.sh fail; fi
  else
    skip "i18n CMake check (cmake/ninja not installed)"
    record headless scripts/dev/i18n-cmake-check.sh skip
  fi
fi
# Plain shell tests: tests/shell/*.sh print PASS/FAIL and exit non-zero on failure. tests/security/*.sh and tests/integration/*.sh
# run here only when registered with the test.sh runner (the nested ones are bare commands; helpers are not registered).
# tests/integration/settings_dbus.sh is one: a private bus and fake services, SKIP where Unix sockets are not available.
for script in tests/shell/*.sh tests/security/*.sh tests/integration/*.sh tests/fuzz/*.sh; do
  [[ -f $script ]] || continue
  [[ $script == tests/security/* || $script == tests/integration/* ]] && [[ ${inv_runner[$script]:-} != test.sh ]] && continue
  layer=$(layer_of "$script") || { status=1; continue; }
  want "$layer" || continue
  my_turn || continue
  script_out=$(bash "$script" 2>&1) && script_rc=0 || script_rc=$?
  [[ -n $script_out ]] && echo "$script_out"
  collect_skips "$script_out"
  ((script_rc == 0)) || { echo "FAIL: $script"; status=1; }
  record_run "$layer" "$script" "$script_rc" "$script_out"
done
# gtest suites: logic. One step per binary, built here (the sources are listed in tests/inventory.json).
# gtest_suite LABEL GTEST_HEADER_NEEDED_NOTE BUILD_CMD BINARY...: builds, runs every binary, records one result.
# The shard (of 4) of each suite, balanced by the wall time of the first CI run (2026-11-24, build plus both runs, minutes):
# files 20, store 18, activity 18, portal 10, settings 8, menu-bridge 7, prompter ~5 (cut off), stack-helper 4, wallpaper-tool 3,
# memos 2, clipboard-helper 2, the rest 1 each (screenshot, timezones, terminal, connect, messages, phone, passwords, passkeys, agenda and
# phone-camera, not measured yet): about 25 minutes a shard. To rebalance, move a suite to another number here
# (every suite should be listed; one that is not goes to its position K mod N) and keep the sums even.
declare -A gtest_shard4=(
  [tests/unit/files]=0 [tests/unit/preview]=0 [tests/unit/secrets-handover]=0 [tests/unit/backup]=0 [tests/unit/portal-settings]=0 [tests/unit/memos]=0 [tests/unit/agenda]=0
  [tests/unit/store]=1 [tests/unit/menu-bridge]=1 [tests/unit/timezones]=1 [tests/unit/drawing]=1
  [tests/unit/terminal]=1 [tests/unit/connect]=1
  [tests/unit/activity]=2 [tests/unit/prompter]=2 [tests/unit/stack-helper]=2 [tests/unit/messages]=2 [tests/unit/phone]=2
  [tests/unit/passwords]=2 [tests/unit/passkeys]=1
  [tests/unit/portal]=3 [tests/unit/settings]=3 [tests/unit/wallpaper-tool]=3 [tests/unit/clipboard-helper]=3 [tests/unit/screenshot]=3
  [tests/unit/grassland]=3 [tests/unit/phone-camera]=3
)
gtest_position=0
gtest_ran=0
gtest_passed=0
gtest_suite() {
  local label=$1 build=$2
  shift 2
  want gtest || return 0
  gtest_position=$((gtest_position + 1))
  local mine=$((gtest_position % shard_n))
  if ((shard_n == 4)) && [[ -n ${gtest_shard4[$label]:-} ]]; then mine=${gtest_shard4[$label]}; fi
  ((mine == shard_i)) || return 0
  gtest_ran=$((gtest_ran + 1))
  if [[ ! -f /usr/include/gtest/gtest.h ]]; then
    skip "$label (gtest not installed)"
    record logic "$label" skip
    return 0
  fi
  local rc=0
  if eval "$build" >/dev/null; then
    local bin
    for bin in "$@"; do
      eval "$bin" || rc=1
    done
  else
    echo "FAIL: building $label"
    rc=1
  fi
  ((rc == 0)) || status=1
  ((rc != 0)) || gtest_passed=$((gtest_passed + 1))
  record logic "$label" "$([[ $rc == 0 ]] && echo pass || echo fail)"
}
# Grassfield Files pure logic (sort keys, sizes, dates, path segments, names), and its KIO dialogs (ADR-0035 D-12 a: the
# logic, and real KIO jobs answered as the sheets answer, in a scratch home).
# The ASan and UBSan run leaves out MenuShortcuts.*: those tests drive Qt.labs.platform menus with QTest's key events, and the
# sanitized build stops in Qt's own header (a UBSan downcast in qtestkeyboard.h), and the leak report that follows is the
# sanitizer's own report of that stopped run: findings about Qt's test code and not about ours. The same tests run
# unsanitized in the first run. files-kio-tests is not built sanitized.
gtest_suite tests/unit/files "apps/files/build-direct.sh --tests >/dev/null && apps/files/build-direct.sh --tests --asan" \
  ".dev/build/files-unit-tests --gtest_brief=1" ".dev/build/files-kio-tests --gtest_brief=1" ".dev/build/files-unit-tests-asan --gtest_brief=1 --gtest_filter=-MenuShortcuts.*"
# Grassfield Preview pure logic (URL validation, size caps, file-type routing).
gtest_suite tests/unit/preview "apps/preview/build-direct.sh --tests" ".dev/build/preview-unit-tests --gtest_brief=1"
# grassfield-wallpaper (ADR-0016) logic: untrusted pictures (huge, corrupt, EXIF, FIFO, fit modes), listing, cache: built
# here, then again with ASan and UBSan.
gtest_suite tests/unit/wallpaper-tool "apps/wallpaper-tool/build-direct.sh --tests >/dev/null && apps/wallpaper-tool/build-direct.sh --tests --asan" \
  "QT_QPA_PLATFORM=offscreen .dev/build/wallpaper-unit-tests --gtest_brief=1" "QT_QPA_PLATFORM=offscreen .dev/build/wallpaper-unit-tests-asan --gtest_brief=1"
# Grassfield.I18n TimeZones (command palette C3): the city table, lookups and DST-correct conversions at fixed instants, built
# here, then again with ASan and UBSan.
gtest_suite tests/unit/timezones "ui/i18n/build-direct.sh --tests >/dev/null && ui/i18n/build-direct.sh --tests --asan >/dev/null" \
  "QT_QPA_PLATFORM=offscreen .dev/build/timezones-unit-tests --gtest_brief=1" "QT_QPA_PLATFORM=offscreen .dev/build/timezones-unit-tests-asan --gtest_brief=1"
# Grassfield.Drawing (Draw on Screen, ADR-0079 section 5): the capture editor's drawing code behind the shell's four tools, built
# here, then again with ASan and UBSan.
gtest_suite tests/unit/drawing "ui/drawing/build-direct.sh --tests >/dev/null && ui/drawing/build-direct.sh --tests --asan >/dev/null" \
  ".dev/build/drawing-unit-tests --gtest_brief=1" ".dev/build/drawing-unit-tests-asan --gtest_brief=1"
# grassfield-stack-helper (ADR-0025) logic: the orders, the window, the scan, the race of a vanishing file, the escaping: built
# here, then again with ASan and UBSan. The process itself is tests/shell/stack_helper.sh.
gtest_suite tests/unit/stack-helper "apps/stack-helper/build-direct.sh --tests >/dev/null && apps/stack-helper/build-direct.sh --tests --asan" \
  ".dev/build/stack-helper-unit-tests --gtest_brief=1" ".dev/build/stack-helper-unit-tests-asan --gtest_brief=1"
# grassfield-clipboard-helper (ADR-0034) logic: the offer types and the hint refusal, the reads' caps, the history and the pins
# with their limits and retention, the stores' modes and bounds, the image decoding with the format given: built here, then again
# with ASan and UBSan. The process, against a fake compositor, is tests/shell/clipboard_helper.sh.
gtest_suite tests/unit/clipboard-helper "apps/clipboard-helper/build-direct.sh --tests >/dev/null && apps/clipboard-helper/build-direct.sh --tests --asan" \
  "QT_QPA_PLATFORM=offscreen .dev/build/clipboard-helper-unit-tests --gtest_brief=1" "QT_QPA_PLATFORM=offscreen .dev/build/clipboard-helper-unit-tests-asan --gtest_brief=1"
# grassfield-secrets-handover (ADR-0035 D-12) logic: which items move, the marker, which executables are trusted: built here,
# then again with ASan and UBSan. The process against fake peers on a private bus is tests/integration/secrets_handover.sh.
gtest_suite tests/unit/secrets-handover "apps/secrets-handover/build-direct.sh --tests >/dev/null && apps/secrets-handover/build-direct.sh --tests --asan" \
  ".dev/build/secrets-handover-unit-tests --gtest_brief=1" ".dev/build/secrets-handover-unit-tests-asan --gtest_brief=1"
# grassfield-backup (ADR-0104) logic: the key, the destinations, restic's words and lists, a file's versions, the names of what is put back:
# built here, then again with ASan and UBSan. The program against the real restic is tests/integration/backup.sh.
gtest_suite tests/unit/backup "apps/backup/build-direct.sh --tests >/dev/null && apps/backup/build-direct.sh --tests --asan" \
  ".dev/build/backup-unit-tests --gtest_brief=1" ".dev/build/backup-unit-tests-asan --gtest_brief=1"
# grassfield-agenda (ADR-0113) logic: calendars in the shapes of the services people use and in hostile ones, the repetitions and the changes
# of hour, the answers of a server, where a password may go: built here, then again with ASan and UBSan. The program against a calendar
# server on the loopback is tests/integration/agenda.sh.
gtest_suite tests/unit/agenda "apps/agenda/build-direct.sh --tests >/dev/null && apps/agenda/build-direct.sh --tests --asan" \
  ".dev/build/agenda-unit-tests --gtest_brief=1" ".dev/build/agenda-unit-tests-asan --gtest_brief=1"
# grassfield-phone-camera (ADR-0119) logic: hostile requests, who gets in and for how long, a phone's pictures and pages, the certificate, what the
# program gives up before it listens, the colours of its page: built here, then again with ASan and UBSan. The program with a pretend phone is
# tests/integration/phone_camera.sh.
gtest_suite tests/unit/phone-camera "apps/phone-camera/build-direct.sh --tests >/dev/null && apps/phone-camera/build-direct.sh --tests --asan" \
  ".dev/build/phone-camera-unit-tests --gtest_brief=1" ".dev/build/phone-camera-unit-tests-asan --gtest_brief=1"
# grassfield-portal-settings (ADR-0035 D-8): the values it publishes, the namespace filter, the backend on a scratch settings
# file (changes, atomic replace, the auto schedule, the announcement at start): built here, then again with ASan and UBSan. With the real portal frontend
# on a private bus: tests/integration/portal_settings.sh.
gtest_suite tests/unit/portal-settings "apps/portal-settings/build-direct.sh --tests >/dev/null && apps/portal-settings/build-direct.sh --tests --asan" \
  ".dev/build/portal-settings-unit-tests --gtest_brief=1" ".dev/build/portal-settings-unit-tests-asan --gtest_brief=1"
# grassfield-portal's FileChooser (ADR-0035 D-4): the option mapping in and the results out, the panels' memory, and the
# backend on a private dbus-daemon with a fake frontend and a fake x-d-p-gtk (the forward, Close, the bounds, idle). With the
# real binary and the real frontend: tests/integration/portal_filechooser.sh.
gtest_suite tests/unit/portal "apps/portal/build-direct.sh --tests >/dev/null && apps/portal/build-direct.sh --tests --asan" \
  ".dev/build/portal-unit-tests --gtest_brief=1" ".dev/build/portal-unit-tests-asan --gtest_brief=1"
# grassfield-settings dev guard, the wallpaper helper door (exact tool path, exact argument vectors) and the Backend's glue
# (one answer per query unless shared, one password action per tag; fake commands on a scratch PATH).
gtest_suite tests/unit/settings "apps/settings/build-direct.sh --tests >/dev/null && apps/settings/build-direct.sh --tests --asan" \
  ".dev/build/settings-unit-tests --gtest_brief=1" ".dev/build/settings-unit-tests-asan --gtest_brief=1"
# Grassfield Store's read-only backend (ADR-0037 step 1): the catalog's rules, its signature (a fake gpgv here; the real one in
# tests/integration/store_catalog.sh), cache and serial, the channel and its URLs, AppStream and pacman readers (fakes on
# scratch paths), the merged model and search, the child-process limits. Built twice: plain, then with ASan and UBSan.
gtest_suite tests/unit/store "apps/store/build-direct.sh --tests >/dev/null && apps/store/build-direct.sh --tests --asan" \
  ".dev/build/store-unit-tests --gtest_brief=1" ".dev/build/store-unit-tests-asan --gtest_brief=1"
# grassland, the Store's command in the terminal (ADR-0108): the command line and every command of dnf, Fedora's names, the sources of
# a name, the plans and refusals, what it writes; on fixtures (a fake pacman and flatpak). Built twice, as the Store's.
gtest_suite tests/unit/grassland "apps/store/cli/build-direct.sh --tests >/dev/null && apps/store/cli/build-direct.sh --tests --asan >/dev/null" \
  ".dev/build/grassland-unit-tests --gtest_brief=1" ".dev/build/grassland-unit-tests-asan --gtest_brief=1"
# The activity monitor's sampler (ADR-0038 step 1): the /proc and /sys parsers on fixtures, the owners and kinds, the per-tab
# reads and their turns, the kept descriptors, the TCP counters through sock_diag (the real kernel, loopback sockets of the
# test), the names made safe to show. Its window's backend (step 2): the values, the columns, the table's views, search,
# sort and selection, activity.json, and sampling only while the window is shown; the window itself with that backend on
# a fixture tree, always offscreen (A-W1). Built twice: plain, then with ASan and UBSan (the window's case plain only).
# Other owners through the real kernel: tests/integration/activity_owners.sh; the cost per tab: tests/apps/activity_cost.sh.
gtest_suite tests/unit/activity "apps/activity/build-direct.sh --tests >/dev/null && apps/activity/build-direct.sh --tests --asan" \
  ".dev/build/activity-unit-tests --gtest_brief=1" ".dev/build/activity-unit-tests-asan --gtest_brief=1" \
  ".dev/build/activity-window-tests --gtest_brief=1" ".dev/build/activity-window-tests-asan --gtest_brief=1" \
  ".dev/build/activity-window-qml-tests --gtest_brief=1"
# Grassfield Memos (ADR-0051): the store (round trip, 0700/0600 re-asserted, atomic writes, forward-only migration, a newer
# schema refused untouched, an unreadable file set aside, no memo text in a log), the text helpers (cleaned HTML, Font menu,
# plain paste), the frames read from Hyprland (a fake socket) and the backend. Built twice: plain, then with ASan and UBSan.
gtest_suite tests/unit/memos "apps/memos/build-direct.sh --tests >/dev/null && apps/memos/build-direct.sh --tests --asan" \
  ".dev/build/memos-unit-tests --gtest_brief=1" ".dev/build/memos-unit-tests-asan --gtest_brief=1"
# Grassfield Terminal (ADR-0102): the command line, each shell's environment, programs on real pseudo-terminals, and a pane's
# session on Ghostty's library: titles, folders, progress, notifications, paste, clipboard, search and history from the bytes a
# program prints, and real bash, zsh and fish with the ghostty-shell-integration package's scripts when they are installed. Built
# twice: plain, then with ASan and UBSan. Then the app itself, for the test of how it ends (it skips itself where the app is not built).
gtest_suite tests/unit/terminal "apps/terminal/build-direct.sh --tests >/dev/null && apps/terminal/build-direct.sh --tests --asan && apps/terminal/build-direct.sh >/dev/null" \
  ".dev/build/terminal-unit-tests --gtest_brief=1" ".dev/build/terminal-unit-tests-asan --gtest_brief=1" "tests/integration/terminal_ends.sh"
# Grassfield Screenshot (ADR-0066 D-3): the argument rules (local PNG files only), layers.json v1, the atomic replacement, Done and
# Revert and the history entry. Built twice: plain, then with ASan and UBSan. The packaging is tests/shell/screenshot_package.sh.
gtest_suite tests/unit/screenshot "apps/screenshot/build-direct.sh --tests >/dev/null && apps/screenshot/build-direct.sh --tests --asan" \
  ".dev/build/screenshot-unit-tests --gtest_brief=1" ".dev/build/screenshot-unit-tests-asan --gtest_brief=1"
# Grassfield Messages (ADR-0103 lot C6): what the Connect service answers read as data, the rows of the window, people and numbers, and
# the backend with a pretend service on its own D-Bus daemon (skipped where the sandbox has no Unix sockets). Built twice: plain, then
# with ASan and UBSan.
gtest_suite tests/unit/messages "apps/messages/build-direct.sh --tests >/dev/null && apps/messages/build-direct.sh --tests --asan" \
  ".dev/build/messages-unit-tests --gtest_brief=1" ".dev/build/messages-unit-tests-asan --gtest_brief=1"
# Grassfield Phone (ADR-0112): the phones and the people the Connect service tells of, numbers and codes, and the backend with a pretend service
# on its own D-Bus daemon (skipped where the sandbox has no Unix sockets). Built twice: plain, then with ASan and UBSan.
gtest_suite tests/unit/phone "apps/phone/build-direct.sh --tests >/dev/null && apps/phone/build-direct.sh --tests --asan" \
  ".dev/build/phone-unit-tests --gtest_brief=1" ".dev/build/phone-unit-tests-asan --gtest_brief=1"
# Grassfield Passwords (ADR-0114): which items of the Vault are listed, the generator, the CSV files, the backend with a pretend Vault and a
# pretend confirmation, and polkit's answers on a D-Bus daemon of its own (skipped where the sandbox has no Unix sockets). Built twice: plain,
# then with ASan and UBSan. The real gnome-keyring is tests/integration/passwords_vault.sh.
gtest_suite tests/unit/passwords "apps/passwords/build-direct.sh --tests >/dev/null && apps/passwords/build-direct.sh --tests --asan" \
  ".dev/build/passwords-unit-tests --gtest_brief=1" ".dev/build/passwords-unit-tests-asan --gtest_brief=1"
# Passkeys (ADR-0117): CBOR, the reports and their framing, the rules of the security key with a pretend Vault, window and proof, its signatures, and
# what the broker lets through to a pretend device. Built twice: plain, then with ASan and UBSan. The program as a browser meets it:
# tests/integration/passkeys.sh.
gtest_suite tests/unit/passkeys "apps/passkeys/build-direct.sh --tests >/dev/null && apps/passkeys/build-direct.sh --tests --asan" \
  ".dev/build/passkeys-unit-tests --gtest_brief=1" ".dev/build/passkeys-unit-tests-asan --gtest_brief=1"
# grassfield-menu-bridge logic (menu/1 validation, DBusMenu layout mapping, mnemonics, guards). The peer-to-peer D-Bus
# case skips itself inside the sandbox (no Unix sockets).
# Built twice: plain, then with ASan and UBSan.
gtest_suite tests/unit/menu-bridge "bridges/menu-bridge/build-direct.sh --tests >/dev/null && bridges/menu-bridge/build-direct.sh --tests --asan" \
  ".dev/build/menu-bridge-unit-tests --gtest_brief=1" ".dev/build/menu-bridge-unit-tests-asan --gtest_brief=1"
# grassfield-connect (ADR-0103): the policy written for a paired device, the engine's files, the client of the engine and its notices
# over a fake engine on a private bus. Built twice: plain, then with ASan and UBSan. With the real engine: tests/integration/connect_engine.sh.
gtest_suite tests/unit/connect "bridges/connect/build-direct.sh --tests >/dev/null && bridges/connect/build-direct.sh --tests --asan" \
  ".dev/build/connect-unit-tests --gtest_brief=1" ".dev/build/connect-unit-tests-asan --gtest_brief=1"
# grassfield-prompter (ADR-0035 D-9) logic: the caller's text made plain, the prompter/1 parser and messages, the bound of 8,
# the shell's cgroup and the socket peer, the trusted requesters (temporary trees), the bus filter, the GcrPrompt object.
# Built twice: plain, then with ASan and UBSan. The process on a private bus: tests/security/prompter_bridge.sh.
gtest_suite tests/unit/prompter "bridges/prompter/build-direct.sh --tests >/dev/null && bridges/prompter/build-direct.sh --tests --asan" \
  ".dev/build/prompter-unit-tests --gtest_brief=1" ".dev/build/prompter-unit-tests-asan --gtest_brief=1"
# Isolation: no test or dev script may start an app (grassfield-settings/files/preview, foot, ...) without
# scripts/dev/isolated.sh (nothing may be written to the owner's home), and the checker itself is tested.
if want logic; then
  rc=0
  python3 -I tests/tools/check-isolation.py --selftest || rc=1
  python3 -I tests/tools/check-isolation.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/tools/check-isolation.py "$rc" PASS
  # Visual suite tooling: contrast pixel reading and glyph-mask measurement on synthetic images.
  rc=0
  python3 -I tests/visual/test_contrast.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/visual/test_contrast.py "$rc" PASS
  # Gate P3's frame statistics (tests/visual/frame-stats.py) on synthetic frame streams.
  rc=0
  python3 -I tests/visual/test_frame_stats.py >/dev/null || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/visual/test_frame_stats.py "$rc" PASS
  # Gate A2, exact token calculation (primary evidence): every text role over the worst-case wallpapers, both appearances, transparency 0..0.6.
  rc=0
  python3 -I tests/visual/test_contrast_tokens.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/visual/test_contrast_tokens.py "$rc" PASS
  # Gate D1a (ADR-0068 D-7, D-8): token provenance (no new source cites macOS), the D1a scan's and the token merge's selftests.
  rc=0
  python3 -I tests/visual/test_token_provenance.py || rc=1
  python3 -I scripts/dev/d1a-scan --selftest || rc=1
  python3 -I scripts/dev/d1a-scan || rc=1
  python3 -I scripts/dev/apply-design-tokens.py --selftest ui/tokens/tokens.json || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/visual/test_token_provenance.py "$rc" PASS
  # Gate Q2's filter on fixed samples.
  rc=0
  python3 -I tests/ci/qml_warnings.py --selftest || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/qml_warnings.py "$rc" PASS
  # Sibling QML types a module's qmldir does not list (the shell would not load), on fixed samples; the tree itself is
  # checked by `just check-shell`.
  rc=0
  python3 -I tests/ci/qmldir_types.py --selftest || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/qmldir_types.py "$rc" PASS
  # Shell layering (ADR-0021, GF-087): the rules on synthetic trees; the tree itself is checked by `just check-shell`.
  rc=0
  python3 -I tests/ci/import_graph.py --selftest || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/import_graph.py "$rc" PASS
  # The order of the shell's imports (ADR-0056, amendment 5): the rule on fixed samples; the tree is checked by `just check-shell`.
  rc=0
  python3 -I tests/ci/import_order.py --selftest || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/import_order.py "$rc" PASS
  # Only shell/lib reads GRASSFIELD_* (ADR-0019): the rule on synthetic trees; the tree is checked by `just check-shell`.
  rc=0
  python3 -I tests/ci/run_mode.py --selftest || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/run_mode.py "$rc" PASS
  # A Quickshell Socket's error handler acts only after the signal (the Quickshell 0.3.2 crash loop): the rule on samples;
  # the tree is checked by `just check-shell`.
  rc=0
  python3 -I tests/ci/socket_errors.py --selftest || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/socket_errors.py "$rc" PASS
  # No test or script hands the host to a container (--privileged, --device, host /dev or /run/systemd): the 2026-11-11 session
  # losses. The tree is checked by `just check-containers` (part of check-quick).
  rc=0
  python3 -I tests/ci/no_privileged_containers.py --selftest || rc=1
  python3 -I tests/ci/no_privileged_containers.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/no_privileged_containers.py "$rc" PASS
  # The generated GTK themes (ADR-0035 D-8): 36, each importing GTK's own theme, no colour function, the pairs' contrast. Their
  # rendering under Xvfb is tests/integration/gtk_themes.sh.
  rc=0
  python3 -I tests/ci/gtk_themes.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/gtk_themes.py "$rc" PASS
  # The generated KDE colour schemes (ADR-0054 amendment): 36, the tokens' colours, every text role at 4.5:1, where the plugin
  # looks them up. What a KDE app draws with them is tests/integration/qt_platform_theme.sh section K.
  rc=0
  python3 -I tests/ci/kde_colors.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/kde_colors.py "$rc" PASS
  # The Qt widget style (ADR-0129): no literal in its sources, every generated value used, its texts and glyphs at A2, the names that lead to it.
  # What it draws is tests/integration/qt_controls.sh.
  rc=0
  python3 -I tests/ci/qt_style_tokens.py --selftest || rc=1
  python3 -I tests/ci/qt_style_tokens.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/qt_style_tokens.py "$rc" PASS
  # The symbols of Grassfield Glyphs (R-4.9.2, ADR-0122: three sizes, two weights, as branding/glyphs drew them): the readers on samples,
  # then every shipped file.
  rc=0
  python3 -I tests/ci/icon_glyphs.py --selftest || rc=1
  python3 -I tests/ci/icon_glyphs.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/icon_glyphs.py "$rc" PASS
  # Grassfield Sans and Grassfield Mono as branding/type records them (ADR-0121): the names, the licence, the weights, the letters, and
  # nothing hidden in the files; first, files changed on purpose.
  rc=0
  python3 -I tests/ci/type_files.py --selftest || rc=1
  python3 -I tests/ci/type_files.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/type_files.py "$rc" PASS
  # The Grassfield mark's places (ADR-0040 IQ-B1 B): the scanner on samples, then the tree (no dialog draws it; every notice
  # names its subject's symbol).
  rc=0
  python3 -I tests/ci/mark_places.py --selftest || rc=1
  python3 -I tests/ci/mark_places.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/mark_places.py "$rc" PASS
  # The shipped wallpaper photographs (ADR-0040 step 2c): their one list, the pins, the PKGBUILD and the legal texts agree.
  rc=0
  python3 -I tests/ci/wallpaper_photos.py --selftest || rc=1
  python3 -I tests/ci/wallpaper_photos.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/wallpaper_photos.py "$rc" PASS
  # The boot theme (ADR-0042): the checks on planted mutants, then the theme and its package (two-step images on the ground,
  # nothing activated by the package), and no SDDM theme shipped (owner decision Q-30).
  rc=0
  python3 -I tests/ci/login_themes.py --selftest || rc=1
  python3 -I tests/ci/login_themes.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/login_themes.py "$rc" PASS
  # The greetd greeter's UI (ADR-0071): one account, the password only to greetd, one fixed session command and one fixed process.
  rc=0
  python3 -I tests/ci/greeter_ui.py --selftest || rc=1
  python3 -I tests/ci/greeter_ui.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/greeter_ui.py "$rc" PASS
  # The release notes read at a glance in What's New (docs/specs/updates.md U40): the rule on planted notes, then every new release's.
  rc=0
  python3 -I tests/ci/release_notes.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/release_notes.py "$rc" PASS
  # Plain's colours in the session are the tokens' (packaging/plain).
  rc=0
  python3 -I tests/ci/plain_theme.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/plain_theme.py "$rc" PASS
  # Files, Settings and the Viewer have Grassfield's own app tiles (R-4.9.1, R-4.9.3).
  rc=0
  python3 -I tests/ci/app_tiles.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/app_tiles.py "$rc" PASS
  # Token source pointers (GF-095): the lint on samples, then every token of tokens.json.
  rc=0
  python3 -I tests/ci/token_sources.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/token_sources.py "$rc" PASS
  # Scale references (R-5.1.3): a token that copies a step of a scale refers to it; the rule on samples, then tokens.json.
  rc=0
  python3 -I tests/ci/token_primitives.py --selftest || rc=1
  python3 -I tests/ci/token_primitives.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/token_primitives.py "$rc" PASS
  # The three rings are components (FocusRing, SelectionRing, DropRing): none redrawn by hand.
  rc=0
  python3 -I tests/ci/rings.py --selftest || rc=1
  python3 -I tests/ci/rings.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/rings.py "$rc" PASS
  # A click held behind a slow frame stays a click: every TapHandler with a tap says its longPressThreshold.
  rc=0
  python3 -I tests/ci/tap_handlers.py --selftest || rc=1
  python3 -I tests/ci/tap_handlers.py || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/tap_handlers.py "$rc" PASS
  # Contract drift (docs vs code vs shell, qmldir vs changelog): the extractors on fixtures; the tree is `just check-contracts`.
  rc=0
  python3 -I tests/ci/gfc_parity.py --selftest || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/gfc_parity.py "$rc" PASS
  rc=0
  python3 -I tests/ci/ui_api.py --selftest || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/ui_api.py "$rc" PASS
  # The inventory gate on temporary fixtures.
  rc=0
  python3 -I tests/ci/inventory.py --selftest || rc=1
  ((rc == 0)) || status=1
  record_run logic tests/ci/inventory.py "$rc" PASS
  if [[ -x compositor/build/grassfield-compositor-tests ]]; then
    rc=0
    compositor/build/grassfield-compositor-tests || rc=1
    ((rc == 0)) || status=1
    record_run logic "compositor/tests (grassfield-compositor-tests)" "$rc" PASS
  else
    record logic "compositor/tests (grassfield-compositor-tests)" skip
  fi
  # The same suite under ASan and UBSan when it was built (compositor/build-direct.sh tests-asan; ADR-0041 step 5: the
  # mutation-fuzzed parsers run inside the compositor).
  if [[ -x compositor/build/grassfield-compositor-tests-asan ]]; then
    rc=0
    compositor/build/grassfield-compositor-tests-asan || rc=1
    ((rc == 0)) || status=1
    record_run logic "compositor/tests (grassfield-compositor-tests-asan)" "$rc" PASS
  else
    record logic "compositor/tests (grassfield-compositor-tests-asan)" skip
  fi
fi
if ((${#skips[@]})); then
  echo "summary: ${#skips[@]} check(s) SKIPPED (nothing was verified by them):"
  printf '  %s\n' "${skips[@]}"
else
  echo "summary: no check skipped"
fi

# Per-layer summary. "manual" = registered bare commands of the layer (nested session, captures), never run here.
echo "layer      pass  fail  skip  manual"
gate_layers=()
for l in "${layers_all[@]}"; do
  want "$l" || continue
  read -r p f s < <(awk -F'\t' -v l="$l" '$1 == l { c[$3]++ } END { print c["pass"] + 0, c["fail"] + 0, c["skip"] + 0 }' "$results")
  printf '%-10s %4d  %4d  %4d  %6d\n' "$l" "$p" "$f" "$s" "${manual[$l]:-0}"
  # A layer is gated only when this script can run something of it.
  runnable=0
  for k in "${!inv_runner[@]}"; do [[ ${inv_layer[$k]} == "$l" && ${inv_runner[$k]} == test.sh ]] && runnable=1; done
  # The default run only opportunistically runs the nested layer's tests/shell scripts (they SKIP without a session): not gated.
  if ((!explicit)) && [[ $l == nested ]]; then runnable=0; fi
  if ((runnable)); then gate_layers+=("$l"); else echo "note: layer $l is not gated in this run (${manual[$l]:-0} manual entries: docs/testing/README.md)"; fi
done
# A gtest shard has no layer table: its own gate. It ran at least one suite, and at least one passed (a shard whose suites were
# all skipped, gtest missing, verified nothing).
if ((shard_mode)); then
  echo "gtest shard $shard_i/$shard_n: $gtest_ran suite(s) ran, $gtest_passed passed"
  if ((gtest_ran == 0)); then echo "FAIL: gtest shard $shard_i/$shard_n ran no suite"; status=1
  elif ((gtest_passed == 0)); then echo "FAIL: gtest shard $shard_i/$shard_n: no suite passed (failed or skipped)"; status=1
  fi
fi
if ((${#gate_layers[@]})); then
  gate_csv=$(IFS=,; echo "${gate_layers[*]}")
  python3 -I tests/ci/inventory.py --results "$results" --layers "$gate_csv" || status=1
fi
exit $status
