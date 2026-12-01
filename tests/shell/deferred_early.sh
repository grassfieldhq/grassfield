#!/usr/bin/env bash
# The on-demand surfaces lose no early request (ADR-0056 amendments 1 and 2, R1, stability audit 2026-11-30 4.3): Search, Overview,
# Apps, the OSD window and the app switcher's window are built on their first use and destroyed 30 s after their last use; a
# request that reaches the shell while its surface does not exist (key binding or hot corner by IPC, the menu bar and Dock
# buttons) builds it, is remembered by shell.qml's `early` and is performed once the surface is built, the last request winning
# (open then close = closed).
#
# Deterministic: the nested shell is restarted with GRASSFIELD_DEFER_HOLD=1 (dev session only), which keeps the loaders from
# building until `qs ipc call deferred release`; requests are sent meanwhile, then the surfaces are built and read back.
#   case 1  search open needle; apps toggle twice            -> after the release Search is open on "needle", Apps closed
#   case 2  apps open; search open x then search close       -> after the release Apps is open, Search closed
#   case 3  apps open, then search open, before the release    -> Search (asked last) is open, Apps closed; a test hook before the
#                                                                surface exists answers "not ready"
#   case 4  apps, overview and search open before one release  -> the three loaders attach in the same turn; Search (last) is open,
#                                                                the others closed, and `pending` is empty (no replay dropped)
#   case 5  apps open early, search built then opened DIRECTLY, then apps built -> Search stays open (the newest request wins, early or
#                                                                direct; `deferred releaseSurface search` builds one surface only)
#   case 7  (not held, GRASSFIELD_SURFACE_LINGER_MS=3000) Search opened then closed is destroyed 3 s later (`live` false, its test
#           hook "not ready" again); a toggle builds it again and opens it
# and in every case nothing is left in `pending` after the release, and every surface a request asked for is built.
# and the shell log holds no "Handler was registered but will not be used" (two handlers for one target) and no QML TypeError,
# ReferenceError or binding loop. The shell is restarted normally at the end.
#
# Uses the nested session of this tree that is up (just nested-up) and restarts only its shell; without one it SKIPs (exit 0).
# Run (bare command):  tests/shell/deferred_early.sh      Expected: "deferred_early: 0 failure(s)"; exit 0.
set -uo pipefail

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
dev=$root/.dev
# shellcheck source=../../scripts/dev/pidfile.sh
. "$root/scripts/dev/pidfile.sh"
if ! dev_nested_target "$dev" 2>/dev/null || ! dev_live_pid "$dev/shell.pid" >/dev/null; then
  echo "SKIP deferred_early: no nested session of this tree (scripts/dev/nested-up.sh, as a bare command)"
  exit 0
fi
unset GRASSFIELD_SESSION QT_QPA_PLATFORMTHEME
fails=0
check() { if [[ $2 == 0 ]]; then echo "PASS deferred_early $1"; else echo "FAIL deferred_early $1"; fails=1; fi; }
ipc() { "$root/tests/visual/ipc.sh" "$@" 2>/dev/null; }
until_ok() { local n=$(( $1 * 5 )) i; shift; for i in $(seq 1 "$n"); do "$@" && return 0; sleep 0.2; done; return 1; }
st() { ipc "$1" status | jq -r "$2" 2>/dev/null; }
is() { [[ $(st "$1" "$2") == "$3" ]]; }

flags=()
# The packaged form when the session runs it (the stamped tree), the source otherwise.
if tr '\0' '\n' <"/proc/$(awk '{print $1}' "$dev/shell.pid")/cmdline" 2>/dev/null | grep -q "/migrated-"; then flags=(--migrated); fi

# restart_held HOLD [LINGER_MS]: restart the nested shell (HOLD=1: the on-demand surfaces stay unbuilt; LINGER_MS: how long a
# surface out of use stays built, 30 s when not given) and wait for its "started" line.
restart_held() {
  GRASSFIELD_DEFER_HOLD=$1 GRASSFIELD_SURFACE_LINGER_MS=${2:-} "$root/scripts/dev/shell-run.sh" "${flags[@]}" >/dev/null 2>&1 || return 1
  until_ok 60 grep -q "grassfield-shell: started" "$dev/shell.log"
}
held() { [[ $(ipc deferred status | jq -r .held 2>/dev/null) == true ]]; }
# The shell's main thread is busy for a few seconds after "started" and answers IPC slowly meanwhile; a request older than
# Tokens.deferredRequestMaxAgeMs (5 s) is dropped on purpose, so the requests are sent once it answers quickly and released at once.
settle() { sleep 6; }
# After a release every request must have been performed or dropped on purpose: nothing is left in `pending` (a replay that never
# ran leaves its entry there), and every surface a request asked for (`wanted`) exists (`live`).
drained() { [[ $(ipc deferred status | jq -r '. as $s | (($s.pending | length) == 0 and (["search", "apps", "overview"] | all($s.wanted[.] == $s.live[.]))) | tostring' 2>/dev/null) == true ]]; }

# case 1
restart_held 1; check "case 1: the shell started with the deferred surfaces held" $?
until_ok 20 held; check "case 1: the surfaces are held (deferred status)" $?
settle
ipc search open needle >/dev/null; ipc apps toggle >/dev/null; ipc apps toggle >/dev/null
[[ $(ipc deferred status | jq -r '.pending.search.open') == true ]]; check "case 1: the early Search open is pending" $?
ipc deferred release >/dev/null
until_ok 20 is search .open true; check "case 1: Search is open once built" $?
is search .query needle; check "case 1: Search kept the text of the early open" $?
is apps .open false; check "case 1: two early Apps toggles end closed" $?
until_ok 20 drained; check "case 1: nothing is left pending after the release" $?

# case 2
restart_held 1; check "case 2: the shell started with the deferred surfaces held" $?
until_ok 20 held
settle
ipc apps open >/dev/null; ipc search open x >/dev/null; ipc search close >/dev/null
ipc deferred release >/dev/null
until_ok 20 is apps .open true; check "case 2: Apps is open once built" $?
is search .open false; check "case 2: an early Search open then close ends closed" $?
until_ok 20 drained; check "case 2: nothing is left pending after the release" $?

# case 3: two different surfaces asked before they exist: the LAST asked ends open and the other closed (ExclusiveSurfaces: the
# keyboard has one owner), and nothing is left pending
restart_held 1; check "case 3: the shell started with the deferred surfaces held" $?
until_ok 20 held
settle
[[ $(ipc search status) == "not ready" && $(ipc apps status) == "not ready" && $(ipc overview status) == "not ready" ]]; check "case 3: a test hook before the surface exists answers 'not ready'" $?
ipc apps open >/dev/null; ipc search open y >/dev/null
ipc deferred release >/dev/null
until_ok 20 drained; check "case 3: nothing is left pending after the release" $?
sleep 1
is search .open true; check "case 3: Search, asked last, is the one open" $?
is apps .open false; check "case 3: Apps, asked first, is closed" $?

# case 4: all three loaders attach in the same turn (held, then released at once): every request is performed, the last asked wins
restart_held 1; check "case 4: the shell started with the deferred surfaces held" $?
until_ok 20 held
settle
ipc apps open >/dev/null; ipc overview open >/dev/null; ipc search open z >/dev/null
[[ $(ipc deferred status | jq -r '.pending | length') == 3 ]]; check "case 4: three requests are pending" $?
ipc deferred release >/dev/null
until_ok 20 drained; check "case 4: nothing is left pending after the release (no replay was dropped)" $?
sleep 1
is search .open true; check "case 4: Search, asked last of the three, is open" $?
is apps .open false; check "case 4: Apps is closed" $?
is overview .open false; check "case 4: Overview is closed" $?

# case 5: the newest request wins even against a DIRECT one: Apps asked early, Search built and then opened directly, then Apps built:
# Apps' early request is older than the direct Search, so Search stays open
restart_held 1; check "case 5: the shell started with the deferred surfaces held" $?
until_ok 20 held
settle
ipc apps open >/dev/null
ipc deferred releaseSurface search >/dev/null
search_live() { [[ $(ipc deferred status | jq -r .live.search 2>/dev/null) == true ]]; }
until_ok 20 search_live; check "case 5: Search is built while Apps is still held" $?
ipc search open direct >/dev/null
until_ok 20 is search .open true; check "case 5: the direct Search request opened it" $?
ipc deferred release >/dev/null
until_ok 20 drained; check "case 5: nothing is left pending after the release" $?
sleep 1
is search .open true; check "case 5: Search, opened directly after Apps was asked, is still open" $?
is apps .open false; check "case 5: the older early Apps request did not open over it" $?

# case 6: the switcher is one of the surfaces ExclusiveSurfaces manages: Apps asked early, the switcher opened directly (it is not
# deferred) before Apps is built: Apps' older request must not close it. The switcher needs two windows: two foot terminals in the
# nested session (killed at the end).
pids=()
cleanup() { local p; for p in "${pids[@]}"; do kill -- "-$p" 2>/dev/null; done; }
trap cleanup EXIT
for n in 1 2; do
  WAYLAND_DISPLAY=$DEV_NESTED_SOCK setsid "$root/scripts/dev/isolated.sh" foot --app-id "gf-de-$n" >/dev/null 2>&1 </dev/null &
  pids+=($!)
  sleep 1.8
done
restart_held 1; check "case 6: the shell started with the deferred surfaces held" $?
until_ok 20 held
settle
ipc apps open >/dev/null
hold=$(date +%s)
ipc switcher next "$hold" >/dev/null
[[ $(st switcher .phase) != idle && -n $(st switcher .phase) ]]; check "case 6: the switcher opened (phase $(st switcher .phase))" $?
ipc deferred release >/dev/null
until_ok 20 drained; check "case 6: nothing is left pending after the release" $?
sleep 1
[[ $(st switcher .phase) != idle && -n $(st switcher .phase) ]]; check "case 6: the switcher, opened after Apps was asked, is still open" $?
is apps .open false; check "case 6: the older early Apps request did not open over it" $?
ipc switcher cancel >/dev/null
cleanup

# case 7: a surface out of use is destroyed after its linger, and the next request builds it again
restart_held 0 3000; check "case 7: the shell started with a 3 s linger" $?
settle
ipc search open w >/dev/null
until_ok 20 is search .open true; check "case 7: Search opens (built on the request)" $?
ipc search close >/dev/null
until_ok 20 is search .open false; check "case 7: Search closes" $?
[[ $(ipc deferred status | jq -r .live.search) == true ]]; check "case 7: Search stays built within the linger" $?
search_gone() { [[ $(ipc deferred status | jq -r .live.search 2>/dev/null) == false && $(ipc search status) == "not ready" ]]; }
until_ok 20 search_gone; check "case 7: Search is destroyed after the linger (the forwarding handler answers again)" $?
ipc search toggle >/dev/null
until_ok 20 is search .open true; check "case 7: a toggle builds Search again and opens it" $?
ipc search close >/dev/null

# the log of the last held run
! grep -q "will not be used because another handler" "$dev/shell.log"; check "log: no two IPC handlers for one target" $?
! grep -qE "TypeError|ReferenceError|Binding loop" "$dev/shell.log"; check "log: no QML TypeError, ReferenceError or binding loop" $?

# leave the session as found
restart_held 0; check "the shell is restarted normally" $?
echo "deferred_early: $fails failure(s)"
exit "$fails"
