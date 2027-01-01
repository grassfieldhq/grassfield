#!/usr/bin/env bash
# Test for shell/search/find-files.py, the files Search offers (docs/specs/search.md, S5): a real tree and, where plocate is installed, a
# real database of it made before the last file was saved. Checks: accents and the order of the words do not count (S1-09), a
# file saved after the nightly index is found (A4-23), folders are told from files, nothing hidden, outside the home folder or gone,
# the walk's bounds, that each answer is given as soon as it is there, and that no process is left when `timeout` is stopped.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
mkdir -p "$root/.dev"
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-$root/.dev}/find-files.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
script=$root/shell/search/find-files.py
export LC_ALL=C.UTF-8
fails=0
check() { # <name> <got> <want>
  if [[ $2 == "$3" ]]; then echo "PASS find-files: $1"; else echo "FAIL find-files: $1 (got: ${2//$'\n'/ | }; want: ${3//$'\n'/ | })"; fails=1; fi
}
home=$tmp/home
mkdir -p "$home/Documents/École" "$home/Images" "$home/projets/a/b" "$home/.secret" "$home/node_modules/x" "$tmp/out" "$tmp/bin"
touch "$home/Documents/Résumé école.pdf" "$home/Documents/Rapport annuel budget 2026.odt" "$home/Documents/École/facture électricité.pdf" \
  "$home/projets/a/b/cœur.txt" "$home/.secret/resume.txt" "$home/node_modules/x/paquet.js" "$tmp/out/resume.txt" "$home/Images/a[1].png" \
  "$home/Documents/parti.txt" "$home/Documents/l’été.txt"

# The index is asked for its names through a stand-in that records the call, or the real program with a database of this tree.
db=()
have_index=0
if command -v updatedb >/dev/null && command -v plocate >/dev/null && updatedb -l 0 -U "$tmp" -o "$tmp/index.db" 2>/dev/null; then
  db=(--db "$tmp/index.db")
  have_index=1
fi
# No localsearch of the machine answers here.
printf '#!/bin/sh\nexit 1\n' >"$tmp/bin/localsearch"
chmod +x "$tmp/bin/localsearch"
export PATH=$tmp/bin:$PATH
rm "$home/Documents/parti.txt"
touch "$home/Documents/Devis toiture 2026.txt"

# An empty line ends a part of the answer.
ask() { python3 -I "$script" "${db[@]}" --dir "$home/Documents" --dir "$home/Images" "$home" "$1" | sed '/^$/d' | cut -f1,3 | sed "s|$home/||" | sort; }
f() { printf 'f\t%s' "$1"; }

check "accents do not count" "$(ask resume)" "$(f 'Documents/Résumé école.pdf')"
check "nor the order of the words" "$(ask 'budget rapport')" "$(f 'Documents/Rapport annuel budget 2026.odt')"
check "the beginning of each word is enough" "$(ask 'facture elec')" "$(f 'Documents/École/facture électricité.pdf')"
check "typed with its accents too" "$(ask 'Résumé')" "$(f 'Documents/Résumé école.pdf')"
check "a folder says so" "$(ask 'ecole')" "$(printf 'd\tDocuments/École\nf\tDocuments/Résumé école.pdf')"
check "a ligature" "$(ask 'coeur')" "$(f 'projets/a/b/cœur.txt')"
check "typed with it" "$(ask 'cœur')" "$(f 'projets/a/b/cœur.txt')"
check "either apostrophe" "$(ask "l'ete")" "$(f 'Documents/l’été.txt')"
check "signs of a pattern are letters" "$(ask 'a[1]')" "$(f 'Images/a[1].png')"
check "a file saved after the index" "$(ask 'devis')" "$(f 'Documents/Devis toiture 2026.txt')"
check "a file that went is not offered" "$(ask 'parti')" ""
check "nothing for nonsense" "$(ask 'zzqqxx')" ""
# Deeper than the short walk goes, and no index knows it.
deep=$home/projets/1/2/3/4/5/6/7/8/9
mkdir -p "$deep"
touch "$deep/Contrat été.txt"
whole() { python3 -I "$script" --whole "$home" "$1" | cut -f1,3 | sed "s|$home/||"; }
check "the short walk stops before the bottom" "$(ask 'ete contrat')" ""
check "the whole folder is read to the bottom, by the same rules" "$(whole 'ete contrat')" "$(printf 'f\t%s\nwhole' 'projets/1/2/3/4/5/6/7/8/9/Contrat été.txt')"
check "nothing there: said with the end of the folder" "$(whole 'zzqqxx')" "whole"
check "there too, signs of a pattern are letters" "$(whole 'a[1]')|$(whole 'a*1')" "$(printf 'f\tImages/a[1].png\nwhole|whole')"
check "and a query that looks like an option is a name" "$(whole '-delete')|$(whole '--whole')" "whole|whole"
ln -s "$tmp/out" "$home/ailleurs"
touch "$tmp/out/dehors.txt"
check "a link to a folder is not followed" "$(whole 'dehors')" "whole"
rm "$home/ailleurs"
rm -r "$home/projets/1"
check "a query that looks like an option" "$(ask '--db')" ""

if ((have_index)); then
  # The index alone: the walk may look at no name.
  only=$(python3 -I -B - "$script" "$tmp/index.db" "$home" <<'PY'
import importlib.util, sys, io, contextlib
spec = importlib.util.spec_from_file_location("find_files", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
m.WALK_ENTRIES = 0
out = io.StringIO()
with contextlib.redirect_stdout(out):
    for q in ("resume", "budget rapport", "coeur", "l'ete", "a[1]", "devis"):
        m.main(["--db", sys.argv[2], sys.argv[3], q])
print(" ".join(line.rsplit("/", 1)[1] for line in out.getvalue().splitlines() if line))
PY
  )
  check "the index alone, accents and order aside" "$only" "Résumé école.pdf Rapport annuel budget 2026.odt cœur.txt l’été.txt a[1].png"
else
  echo "SKIP find-files: plocate/updatedb not installed"
fi

# A source that does not answer keeps nobody waiting: what the others found is given.
printf '#!/bin/sh\nexec sleep 20\n' >"$tmp/bin/localsearch"
t0=$(date +%s)
check "a source that hangs holds nothing up" "$(ask devis)" "$(f 'Documents/Devis toiture 2026.txt')"
(($(date +%s) - t0 < 10)); check "...and is given up" $? 0
# What is there does not wait for what is not (ADR-0027, amendment 1): the first part is read while the program still waits for the source
# that takes its time, whose own answer comes after it, without what was said.
printf '#!/bin/sh\nsleep 0.8\necho "file://%s/projets/a/b/c%%C5%%93ur.txt"\necho "file://%s/Documents/Devis%%20toiture%%202026.txt"\n' "$home" "$home" >"$tmp/bin/localsearch"
parts=$(python3 -I - "$script" "$home" <<'PY'
import subprocess, sys
child = subprocess.Popen([sys.executable, "-I", sys.argv[1], sys.argv[2], "devis"], stdout=subprocess.PIPE, text=True, encoding="utf-8")
part = []
while (line := child.stdout.readline().rstrip("\n")):
    part.append(line.rsplit("/", 1)[1])
running = child.poll() is None
rest = [line.rsplit("/", 1)[1] if line else "." for line in child.stdout.read().splitlines()]
print(part, "before its end" if running else "at its end", rest)
PY
)
check "what is there is given before the source that takes its time" "$parts" "['Devis toiture 2026.txt'] before its end ['cœur.txt', '.']"
printf '#!/bin/sh\nexit 1\n' >"$tmp/bin/localsearch"

# The parts that need no program: localsearch's answer, the walk's bounds and its order.
python3 -I -B - "$script" "$home" <<'PY' || fails=1
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location("find_files", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
bad = 0
def check(name, got, want):
    global bad
    print(("PASS" if got == want else "FAIL") + " find-files: " + name + ("" if got == want else f" (got {got!r}, want {want!r})"))
    bad |= got != want
answer = ("\x1b[32mfile:///home/u/ok.txt\x1b[0m\n  file:///etc/passwd\nfile:///home/u/../v/x\nfile:///home/u/a/../b.txt\nfile:///home/uu/x\nfile:///home/u/.ssh/id\n"
          "file://host/home/u/x\nfile:///home/u/%2e%2e/etc/y\nfile:///home/u\nfile:///home/u/a%20b.txt\nnoise")
check("localsearch's answer is kept to the home folder", m.names_from_localsearch(answer, "/home/u"), ["/home/u/ok.txt", "/home/u/b.txt", "/home/u/a b.txt"])
index = "/etc/x/report\n/home/u/.cache/report\n/home/u/a/old-report.txt\n/home/u/report.md\n/home/u/../etc/report\n/home/u/./report2\n/home/u/other"
check("the index's too, the names that begin so first", m.names_from_index(index, ["report"], "/home/u"),
      ["/home/u/report2", "/home/u/report.md", "/home/u/a/old-report.txt"])
home = sys.argv[2]
os.utime(home + "/Documents/Devis toiture 2026.txt", (2e9, 2e9))
check("the newest first", [os.path.basename(p) for _, p in m.walk(home, [], ["2026"])][0], "Devis toiture 2026.txt")
check("the walk leaves what a program made by itself", m.walk(home, [], ["paquet"]), [])
ticks = iter(range(1000))
check("the walk stops when its time is over", m.walk(home, [], ["2026"], clock=lambda: next(ticks)), [])
# While it walks, what it found so far can be given: it says so at the time asked for, and goes on.
ticks = iter(range(1000))
calls = []
m.walk(home, [home + "/Documents"], ["2026"], clock=lambda: next(ticks) / 1024, meanwhile=lambda now, hits: calls.append((now * 1024, len(hits))) or now + 3 / 1024)
check("the walk says what it has as it goes on", (min(b[0] - a[0] for a, b in zip(calls, calls[1:])), calls[0][1], calls[-1][1]), (3.0, 0, 2))
# A walk that goes on does not hold the index's names back: they are given with what it found, and not said again.
import contextlib, io, threading, time
class Ready:
    def __init__(self, argv, end, answered):
        self.text = home + "/Documents/l’été.txt\n" if argv[0] == "plocate" else ""
        self.done, self.taken = threading.Event(), False
        self.done.set()
        answered.set()
m.Source = Ready
out = io.StringIO()
said = []
def long_walk(_home, _dirs, _words, meanwhile):
    now = time.monotonic()
    hits = [(2.0, home + "/Documents/parti.txt"), (1.0, home + "/Images")]
    while now < 1e12:
        now = meanwhile(now, hits)
        said.append(out.getvalue())
    return hits + [(0.5, home + "/projets")]
short, m.walk = m.walk, long_walk
with contextlib.redirect_stdout(out):
    m.main([home, "ete"])
m.walk = short
names = lambda text: [line.rsplit("/", 1)[1] if line else "." for line in text.splitlines()]
check("the index's names do not wait for the end of the walk", names(said[-1]), ["Images", "l’été.txt", "."])
check("...which says the rest, once", names(out.getvalue()[len(said[-1]):]), ["projets", "."])
# The disk to its end (--whole, R-6.13.4): what a program made by itself too, last; its end said only when it was reached.
found, ended = m.walk_whole(home, [], ["paquet"])
check("the whole folder has what a program made by itself", [os.path.basename(p) for _, p in found], ["paquet.js"])
check("...and its end was reached", ended, True)
ticks = iter(range(1000))
check("its bounds: two seconds, 32 folders deep", (m.WHOLE_SECONDS, m.WHOLE_DEPTH), (2.0, 32))
check("the whole folder stops when its time is over, and says so", m.walk_whole(home, [], ["paquet"], clock=lambda: next(ticks)), ([], False))
m.WALK_ENTRIES = 1
check("and after its number of names", m.walk(home, [home + "/Documents"], [""]), [])
sys.exit(bad)
PY

# Stopped as Search stops it (SIGTERM to `timeout`): the programs it runs end with it.
printf '#!/bin/sh\necho $$ >"%s"\nexec sleep 30\n' "$tmp/child" >"$tmp/bin/localsearch"
timeout -k 1 20 python3 -I "$script" "$home" resume >/dev/null &
job=$!
for ((i = 0; i < 100; i++)); do [[ -s $tmp/child ]] && break; sleep 0.1; done
kill -TERM "$job"
wait "$job" 2>/dev/null
for ((i = 0; i < 30; i++)); do kill -0 "$(<"$tmp/child")" 2>/dev/null || break; sleep 0.1; done
kill -0 "$(<"$tmp/child")" 2>/dev/null; check "no process is left" "$?" 1
exit "$fails"
