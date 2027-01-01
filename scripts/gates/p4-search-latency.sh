#!/usr/bin/env bash
# Gate P4 (master-prompt section 10; docs/specs/search.md S2 and S5): the files of a search on the screen within 300 ms of the key, on
# 100k files; the applications within 50 ms per key. Honest verdicts, never a PASS the measurement cannot support:
#
#   PASS / FAIL   from the shell's own lines: "search keystroke->files N ms, M files via index" (the key to the frame that shows the
#                 first files) and "search keystroke->results N ms" (the key to the results; render not included). 95 % of them.
#   PROXY         the file provider alone (shell/search/find-files.py as Search.qml runs it, on the fixture): a lower bound.
#   NO VERDICT    measured on a home folder of fewer files than the gate asks for.
#   NOT VERIFIED  no tool, no fixture, no session, or too few searches to judge from.
#
#   scripts/gates/p4-search-latency.sh --nested [--searches 40]     this tree's nested session on the fixture: about a minute after
#                                                                  the session is up; bare command, on a computer with a graphics card
#   scripts/gates/p4-search-latency.sh --real [--days 30]           the owner's session: the searches typed with the running version, from
#                                                                  the user's journal (read only; at least 20 that found files)
#   scripts/gates/p4-search-latency.sh [--files N] [--runs N]       the provider alone
#   other options: --limit-ms 300, --shell-log-files FILE, --shell-log-apps FILE (a shell's log), --min N (searches needed), --keep
#
# Exit 0 PASS, 1 FAIL, 2 anything else. Fixture: N empty files (default 100000) in 1000 directories under .dev/p4-fixture (git-ignored),
# indexed with the user-mode `updatedb -l 0 -U <root> -o <db>`; no root. Test hooks: P4_FIXTURE_DIR, P4_JOURNAL_FILE, P4_HOME_FILES.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
# shellcheck source=lib.sh
. "$root/scripts/gates/lib.sh"
mode=provider
files=100000
asked=100000
runs=30
limit=300
searches=40
days=30
min=""
log_files=""
log_apps=""
keep=0
while (($#)); do
  case $1 in
    --nested) mode=nested; shift ;;
    --real) mode=real; shift ;;
    --searches) searches=${2:?}; shift 2 ;;
    --days) days=${2:?}; shift 2 ;;
    --min) min=${2:?}; shift 2 ;;
    --files) files=${2:?}; shift 2 ;;
    --runs) runs=${2:?}; shift 2 ;;
    --limit-ms) limit=${2:?}; shift 2 ;;
    --shell-log-files) log_files=${2:?}; shift 2 ;;
    --shell-log-apps) log_apps=${2:?}; shift 2 ;;
    --keep) keep=1; shift ;;
    -h | --help) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "p4: unknown argument $1" >&2; exit 2 ;;
  esac
done
[[ $files =~ ^[0-9]+$ && $runs =~ ^[0-9]+$ && $limit =~ ^[0-9]+$ && $searches =~ ^[1-9][0-9]*$ && $days =~ ^[1-9][0-9]*$ && ${min:-1} =~ ^[1-9][0-9]*$ ]] \
  || { echo "p4: numbers only" >&2; exit 2; }
fixture=${P4_FIXTURE_DIR:-$root/.dev/p4-fixture}
failed=0 passed=0 open=0

report() { # <name> <verdict> <detail>
  printf 'P4 %s: %s %s\n' "$1" "$2" "$3"
  case $2 in PASS) passed=1 ;; FAIL) failed=1 ;; *) open=1 ;; esac
}
finish() {
  if ((failed)); then exit 1; fi
  if ((passed && !open)); then exit 0; fi
  exit 2
}

# p95 and max of a list of integers (stdin, one per line)
stats() { sort -n | awk '{a[NR]=$1} END {if (NR==0) {print "none"; exit} i=int(NR*0.95); if (i<1) i=1; printf "n=%d median=%d p95=%d max=%d", NR, a[int((NR+1)/2)], a[i], a[NR]}'; }
p95_of() { sort -n | awk '{a[NR]=$1} END {if (NR==0) {print -1; exit} i=int(NR*0.95); if (i<1) i=1; print a[i]}'; }

# ---- the fixture ---------------------------------------------------------------------------------------------------
make_fixture() { # -> 0 when the folder holds the files asked for and its index is made
  local count
  if ! command -v plocate >/dev/null || ! command -v updatedb >/dev/null; then
    report "$1" "NOT VERIFIED" "(plocate/updatedb not installed)"; return 1
  fi
  rm -rf -- "$fixture"
  mkdir -p -- "$fixture/root" || { report "$1" "NOT VERIFIED" "(cannot create $fixture)"; return 1; }
  python3 -I - "$fixture/root" "$files" <<'PY'
import os, sys
root, n = sys.argv[1], int(sys.argv[2])
words = ["alpha", "report", "invoice", "holiday", "notes", "draft", "photo", "budget", "meeting", "archive"]
for i in range(n):
    d = os.path.join(root, "dir%04d" % (i % 1000))
    if i < 1000:
        os.mkdir(d)
    # deterministic names: a word, the index and an extension, like a real home directory's mix
    open(os.path.join(d, "%s-%d.%s" % (words[i % len(words)], i, ("txt", "pdf", "jpg")[i % 3])), "w").close()
PY
  if ! updatedb -l 0 -U "$fixture/root" -o "$fixture/plocate.db" 2>"$fixture/updatedb.err"; then
    report "$1" "NOT VERIFIED" "(updatedb failed: $(head -n1 "$fixture/updatedb.err"))"; return 1
  fi
  count=$(find "$fixture/root" -type f | wc -l)
  ((count >= files)) || { report "$1" "NOT VERIFIED" "(fixture has $count of $files files)"; return 1; }
}
drop_fixture() { ((keep)) || rm -rf -- "$fixture"; }

# ---- the shell's own timestamps ------------------------------------------------------------------------------------
judge_values() { # <name> <values, one a line> <limit> <values needed> <what the number covers> [why within the limit is no PASS]
  local name=$1 vals=$2 lim=$3 need=$4 covers=$5 why=${6:-} n p
  n=$(grep -c . <<<"$vals" || true)
  if ((n == 0)); then report "$name" "NOT VERIFIED" "(no such line in the shell's log)"; return; fi
  if ((n < need)); then report "$name" "NOT VERIFIED" "($n of the $need measures needed: $(stats <<<"$vals") ms)"; return; fi
  p=$(p95_of <<<"$vals")
  covers="$(stats <<<"$vals") ms (limit $lim ms for 95 %; $covers)"
  if ((p > lim)); then report "$name" FAIL "$covers"
  elif [[ -n $why ]]; then report "$name" "NO VERDICT" "$covers: $why"
  else report "$name" PASS "$covers"; fi
}
line_values() { sed -n -E "s/.*grassfield-shell: $1.*/\1/p" "$2"; } # <regex of the line, its ms in a group> <log>
judge_files() { # <log> <values needed> [why within the limit is no PASS]
  local rest
  if [[ ! -r $1 ]]; then report "files, key to screen" "NOT VERIFIED" "(log $1 not readable)"; return; fi
  judge_values "files, key to screen" "$(line_values 'search keystroke->files ([0-9]+) ms, [0-9]+ files via index' "$1")" "$limit" "$2" \
    "from the key to the frame that shows the first files" "${3:-}"
  # Not the gate's: files the index and the short walk did not hold, and searches in what files hold, which wait for the sentence.
  for rest in "the disk" contents filters; do
    vals=$(line_values "search keystroke->files ([0-9]+) ms, [0-9]+ files via $rest" "$1")
    [[ -z $vals ]] || echo "   first files found by $rest, not judged: $(stats <<<"$vals") ms"
  done
}
judge_apps() { # <log> <values needed>
  if [[ ! -r $1 ]]; then report "app results per keystroke" "NOT VERIFIED" "(log $1 not readable)"; return; fi
  judge_values "app results per keystroke" "$(line_values 'search keystroke->results ([0-9]+) ms' "$1")" 50 "$2" "keystroke to results computed in the shell; render not included"
}

# ---- the owner's session: the searches typed with the version that runs --------------------------------------------
if [[ $mode == real ]]; then
  log=$(mktemp "${TMPDIR:-/tmp}/gf-p4.XXXXXX")
  trap 'rm -f -- "$log"' EXIT
  if [[ -n ${P4_JOURNAL_FILE:-} ]]; then cat -- "$P4_JOURNAL_FILE"
  else
    journalctl --user -o cat --no-pager --since "-${days}d" --case-sensitive=yes -g 'grassfield-shell: (started, version|search keystroke->)' \
      _SYSTEMD_USER_UNIT=grassfield-shell.service 2>/dev/null
  fi | awk '
    /grassfield-shell: started, version / { v = $0; sub(/.*started, version /, "", v); sub(/[ ,].*/, "", v); if (v != version) { version = v; n = 0 } next }
    /grassfield-shell: search keystroke->/ && version != "" { line[++n] = $0 }
    END { print "version " version; for (i = 1; i <= n; i++) print line[i] }' >"$log"
  version=$(sed -n '1s/^version //p' "$log")
  [[ -n $version ]] || { report all "NOT VERIFIED" "(no start of the shell in the user's journal over $days days: run it in the Grassfield session)"; finish; }
  # How many files the index knows here: one number, no name.
  home_files=${P4_HOME_FILES:-$(plocate -c -- "$HOME/" 2>/dev/null)}
  [[ $home_files =~ ^[0-9]+$ ]] || home_files=0
  echo "P4: Grassfield $version, the searches typed over the last $days days; the index knows $home_files files of this home folder. Now $(gate_power_text "$(gate_power)")."
  why=""
  ((home_files >= asked)) || why="the gate asks for $asked files; --nested measures that"
  judge_files "$log" "${min:-20}" "$why"
  judge_apps "$log" "${min:-20}"
  ((open)) && echo "P4: needed: ${min:-20} searches that found files. Open Search, type the start of a file's name, wait for the files, do it again with another; then run this again."
  finish
fi

# ---- this tree's nested session on the fixture ---------------------------------------------------------------------
if [[ $mode == nested ]]; then
  make_fixture "files, key to screen" || finish
  echo "P4: $files files, $searches searches typed; $(gate_power_text "$(gate_power)")."
  # shellcheck source=../../tests/visual/lib.sh
  . "$root/tests/visual/lib.sh"
  set +e
  VS_FILES=$fixture/root # vs_session gives it to the shell as the folder Search reads
  saved=""
  if [[ -e $VS_DEV/plocate.db ]]; then saved=$(mktemp "$VS_DEV/plocate.db.XXXXXX") && mv -- "$VS_DEV/plocate.db" "$saved"; fi
  restore() {
    vs_ipc search close >/dev/null 2>&1
    rm -f -- "$VS_DEV/plocate.db"
    [[ -z $saved ]] || mv -- "$saved" "$VS_DEV/plocate.db"
    drop_fixture
  }
  trap restore EXIT
  cp -- "$fixture/plocate.db" "$VS_DEV/plocate.db"
  if ! vs_session en; then report all "NOT VERIFIED" "(the nested session did not start)"; finish; fi
  vs_ipc search open "" >/dev/null
  vs_sleep 1
  # In this order no term has a file of the one before it: those would be there with the key (Search.qml, keepFiles), with no time to measure.
  terms=(alpha report invoice holiday draft photo budget notes-9 4711 "archive 99")
  for ((r = 0; r < searches; r++)); do
    # Another query each time, as a person does: the same one twice is no search.
    vs_ipc search query "${terms[r % ${#terms[@]}]}" >/dev/null
    vs_sleep 0.9
  done
  cp -- "$VS_DEV/shell.log" "$fixture/shell.log"
  judge_files "$fixture/shell.log" "${min:-$searches}"
  judge_apps "$fixture/shell.log" "${min:-$searches}"
  echo "P4: the nested shell still searches the fixture's folder: just shell-run gives it its own back."
  finish
fi

# ---- the provider alone on a fixture (PROXY) -----------------------------------------------------------------------
if ((files > 0)) && make_fixture files; then
  times=()
  # Search.qml's argv; terms of one, three and many hits, and none.
  for term in alpha report 4711 zzzz notes-9; do
    for ((r = 0; r < runs; r++)); do
      t0=$(date +%s%N)
      timeout -k 1 8 python3 -I "$root/shell/search/find-files.py" --db "$fixture/plocate.db" "$fixture/root" "$term" >/dev/null 2>&1
      t1=$(date +%s%N)
      times+=($(((t1 - t0) / 1000000)))
    done
  done
  vals=$(printf '%s\n' "${times[@]}")
  detail="find-files on $files files, $(stats <<<"$vals") ms (limit $limit ms; excludes the 100 ms after the key, the shell's merge, ranking and render)"
  if (($(p95_of <<<"$vals") > limit)); then report files FAIL "$detail"; else report files PROXY "$detail"; fi
fi
((files == 0)) || drop_fixture
[[ -n $log_files ]] && judge_files "$log_files" "${min:-1}"
[[ -n $log_apps ]] && judge_apps "$log_apps" "${min:-1}"
if ((files == 0)) && [[ -z $log_files && -z $log_apps ]]; then
  report all "NOT VERIFIED" "(nothing to measure: no fixture and no shell log)"
fi
finish
