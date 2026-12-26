#!/bin/sh
# why-measure.sh SECONDS: what the "Why is it slow?" diagnosis reads (ADR-0094 D-11, docs/specs/diagnosis.md; Why.js
# reads the text). Read-only: /proc, /sys, the free space of / and of the home folder, and the person's own crashes of the last hour.
# Sections, each opened by "@name":
#   @cpu1 @cpu2    the first line of /proc/stat, SECONDS apart
#   @procs1 @procs2  "pid ppid ticks rss-pages io-bytes name", a line a process ("-" for the bytes of another user's process)
#   @hot1 @hot2    how many times the processor slowed itself down because of heat, "" when the machine does not count it
#   @cores @pagesize @memory (/proc/meminfo) @pressure ("cpu|memory|io some avg10=...")
#   @space         "free-KiB total-KiB path"
#   @crashes       coredumpctl's JSON list, "" when there is none or no coredumpctl
seconds=${1:-2}
case $seconds in '' | *[!0-9]*) exit 2 ;; esac
[ "$seconds" -ge 1 ] && [ "$seconds" -le 10 ] || exit 2
# GRASSFIELD_PROC_ROOT, GRASSFIELD_SYS_ROOT: test seams (tests/shell/search_why.sh reads a fixture tree), honoured only in a dev session.
proc=/proc sys=/sys
if [ "${GRASSFIELD_DEV:-}" = 1 ] && [ "${GRASSFIELD_SESSION:-}" != 1 ]; then
  proc=${GRASSFIELD_PROC_ROOT:-/proc}
  sys=${GRASSFIELD_SYS_ROOT:-/sys}
fi
LC_ALL=C
export LC_ALL

# One awk for every process (never a child a process). getline: a process that ends between the glob and the read is skipped. The
# name is what stands between the first "(" and the last ")"; field 1 after it is the state (stat field 3).
procs() {
  awk -v proc="$proc" 'BEGIN {
    for (i = 1; i < ARGC; i++) {
      line = ""
      if ((getline line < ARGV[i]) <= 0) continue
      close(ARGV[i])
      open = index(line, "(")
      end = 0
      for (j = length(line); j > open; j--) if (substr(line, j, 1) == ")") { end = j; break }
      if (open == 0 || end == 0) continue
      pid = substr(line, 1, open - 2)
      name = substr(line, open + 1, end - open - 1)
      gsub(/[[:cntrl:]]/, "", name)
      split(substr(line, end + 2), f, " ")
      bytes = "-"
      file = proc "/" pid "/io"
      while ((getline line < file) > 0) {
        if (line ~ /^(read|write)_bytes: [0-9]+$/) { split(line, v, " "); bytes = (bytes == "-" ? 0 : bytes) + v[2] }
      }
      close(file)
      printf "%s %s %d %d %s %s\n", pid, f[2], f[12] + f[13], f[22], bytes == "-" ? "-" : sprintf("%.0f", bytes), name
    }
  }' "$proc"/[0-9]*/stat 2>/dev/null
}

# The largest count of the packages: each core of one package repeats it.
hot() {
  cat "$sys"/devices/system/cpu/cpu*/thermal_throttle/package_throttle_count 2>/dev/null | sort -n | tail -n 1
}

sample() {
  echo "@cpu$1"
  head -n 1 "$proc/stat" 2>/dev/null
  echo "@procs$1"
  procs
  echo "@hot$1"
  hot
}

sample 1
sleep "$seconds"
sample 2
echo "@cores"
grep -c '^processor' "$proc/cpuinfo" 2>/dev/null
echo "@pagesize"
getconf PAGESIZE 2>/dev/null
echo "@memory"
grep -E '^(MemTotal|MemAvailable|SwapTotal|SwapFree):' "$proc/meminfo" 2>/dev/null
echo "@pressure"
for kind in cpu memory io; do
  sed -n "s/^some /$kind some /p" "$proc/pressure/$kind" 2>/dev/null
done
echo "@space"
for path in / "${HOME:-/}"; do
  stat -f -c "%a %b %S" -- "$path" 2>/dev/null | awk -v p="$path" '{ printf "%.0f %.0f %s\n", $1 * $3 / 1024, $2 * $3 / 1024, p }'
done
echo "@crashes"
# Never in a dev session: they are the machine's, not the test's.
if [ "$proc" != /proc ] && [ -r "$proc/crashes.json" ]; then
  cat "$proc/crashes.json"
elif [ "$proc" = /proc ] && command -v coredumpctl >/dev/null 2>&1; then
  timeout 3 coredumpctl list --since=-1h --json=short --no-pager 2>/dev/null
fi
echo "@end"
