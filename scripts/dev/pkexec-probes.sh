#!/usr/bin/env bash
# The probes of ADR-0092: what pkexec and chown do with an item given as their standard input. As root, and only in
# a throwaway system (a container or a chroot of one's own): it starts a system bus and polkit's daemon, and hides
# /etc/polkit-1/rules.d under one rule that answers for the test user.
#   scripts/dev/pkexec-probes.sh USER FOLDER     FOLDER: made, emptied and removed by the script, on a disk
set -euo pipefail
[[ $(id -u) == 0 && $# == 2 && ${THROWAWAY_SYSTEM:-} == 1 ]] || {
    echo "usage, as root in a throwaway system: THROWAWAY_SYSTEM=1 $0 USER FOLDER" >&2
    exit 2
}
if pgrep -x polkitd >/dev/null; then
    echo "polkit already runs here: this is no throwaway system" >&2
    exit 2
fi
[[ ! -e $2 ]] || { echo "$2 is already there" >&2; exit 2; }
user=$1 lab=$2 work=$(mktemp -d)
uid=$(id -u "$user") gid=$(id -g "$user")
chmod 755 "$work"
trap 'rm -rf -- "$lab" "$work"; kill $(jobs -p) 2>/dev/null || true' EXIT

dbus-uuidgen --ensure
mkdir -p /run/dbus /etc/polkit-1/rules.d
dbus-daemon --system --fork --nopidfile
mount -t tmpfs -o mode=755 tmpfs /etc/polkit-1/rules.d
answer() {
    printf 'polkit.addRule(function (action, subject) {\n    if (action.id == "org.freedesktop.policykit.exec" && subject.user == "%s")\n        return polkit.Result.%s;\n});\n' "$user" "$1" >/etc/polkit-1/rules.d/00-probe.rules
    chmod 644 /etc/polkit-1/rules.d/00-probe.rules
    sleep 1.5
}
answer YES
/usr/lib/polkit-1/polkitd --no-debug >"$work/polkitd.log" 2>&1 &
sleep 1.5

cat >"$work/ask.py" <<'P'
import os, subprocess, sys
swap, item, argv = sys.argv[1] == "swap", sys.argv[2], sys.argv[3:]
pinned = os.open(item, os.O_PATH | os.O_NOFOLLOW | os.O_CLOEXEC)
one_more = os.open("/", os.O_RDONLY)
os.set_inheritable(one_more, True)
if swap:
    os.rename(item, item + ".moved")
    os.symlink("/etc", item)
r = subprocess.run(["/usr/bin/pkexec", "--disable-internal-agent", *argv], stdin=pinned, capture_output=True, text=True, pass_fds=[one_more])
print("exit", r.returncode, r.stdout, r.stderr)
P
cat >"$work/leave.py" <<'P'
import subprocess, sys, time
subprocess.Popen(["/usr/bin/pkexec", "--disable-internal-agent", *sys.argv[1:]])
time.sleep(60)
P
as_user() { setpriv --reuid "$uid" --regid "$gid" --init-groups "$@"; }
ask() { as_user python3 -I "$work/ask.py" "$@"; }
tree() {
    rm -rf -- "$lab"
    mkdir -p "$lab/top/sub" "$lab/top/shared"
    echo a >"$lab/top/one"; echo b >"$lab/top/sub/two"; echo s >"$lab/top/suid"; echo g >"$lab/top/sgid"; echo o >"$lab/outside"
    cp /usr/bin/true "$lab/top/capable"
    ln -s "$lab/outside" "$lab/top/link"
    ln -s /etc "$lab/top/dlink"
    chown -h -R root:root "$lab"
    chown "$uid:$gid" "$lab"
    chmod 4755 "$lab/top/suid"; chmod 2705 "$lab/top/sgid"; chmod 2775 "$lab/top/shared"
    setcap cap_dac_read_search=ep "$lab/top/capable"
}
show() { (cd "$lab" && find . -printf '    %p %U:%G %m %l\n' | sort); stat -c '    %n %u:%g %a' /etc; echo "    capabilities: $(getcap "$lab/top/capable")"; }

pkexec --version; chown --version | head -1
echo "P1 one file"; tree; ask keep "$lab/top/one" /usr/bin/chown -- "+$uid:+$gid" /proc/self/fd/0; show
echo "P2 a folder and what it holds"; tree; ask keep "$lab/top" /usr/bin/chown -R -H -h -- "+$uid:+$gid" /proc/self/fd/0/.; show
echo "P3 the descriptors of the root program"; ask keep "$lab/top" /usr/bin/ls -l /proc/self/fd
echo "P4 a link to /etc in the folder's place"; tree; stat -c '    was %i' "$lab/top"; ask swap "$lab/top" /usr/bin/stat -c '    has %i' /proc/self/fd/0/.
echo "P5 polkit says no"; tree; answer NO; ask keep "$lab/top/one" /usr/bin/chown -- "+$uid:+$gid" /proc/self/fd/0; stat -c '    %U %a' "$lab/top/one"
echo "P6 no agent to ask"; answer AUTH_ADMIN; ask keep "$lab/top/one" /usr/bin/chown -- "+$uid:+$gid" /proc/self/fd/0; stat -c '    %U %a' "$lab/top/one"
echo "P7 the walk"
if command -v strace >/dev/null; then
    tree
    strace -e trace=openat,fchownat chown -R -H -h -- "+$uid:+$gid" /proc/self/fd/0/. <"$lab/top" 2>&1 \
        | grep -E '^(fchownat|openat\([0-9]|openat\(AT_FDCWD, "/proc/self/fd/0)' | sed 's/^/    /'
else
    echo "    strace is not there"
fi
echo "P8 the calling program killed"; answer YES
as_user python3 -I "$work/leave.py" /usr/bin/sleep 7.25 & sleep 2
pkill -9 -f "$work/leave.py"; sleep 1
pgrep -af 'sleep 7.25' || echo "    ended with it"
