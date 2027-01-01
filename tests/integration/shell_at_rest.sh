#!/usr/bin/env bash
# The whole UI shell (shell/shell.qml: menu bar, Dock, desktop, panels) draws nothing while nothing moves (owner decision Q-164), on a private
# headless sway. Qt says each frame it draws (QSG_RENDER_TIMING):
#  * left alone, then with a panel open, then with that panel closed, no window draws again, but for the clock when its minute changes;
#  * each panel does open, and does draw.
# An animation that never ends, a timer that touches what is drawn, a surface that keeps asking for frames: a battery pays for them and no
# other test sees them. sway has no Hyprland IPC and no extension: what the compositor draws is not in this (gate P1 measures the real session).
# Needs sway, qs and the built QML modules. About 45 s.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel 2>/dev/null) || root=$(cd "$(dirname "$0")/../.." && pwd)
for tool in sway qs python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: shell_at_rest needs $tool"; exit 0; }
done
modules=${GRASSFIELD_BUILD_DIR:-$root/.dev/build}/qml
[[ -d $modules ]] || { echo "SKIP: shell_at_rest needs the built QML modules ($modules)"; exit 0; }
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/at-rest.XXXXXX")
sway_pid=""
stop_all() { [[ -n $sway_pid ]] && kill "$sway_pid" 2>/dev/null; wait 2>/dev/null; rm -rf "$tmp"; }
trap stop_all EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir -m 700 "$tmp/run"
mkdir -p "$tmp"/{home,data,state,config,cache}
printf 'output HEADLESS-1 resolution 1366x768@60Hz\nxwayland disable\n' >"$tmp/sway.conf"
# A copy: the installed one may hold a file capability, which a container cannot give.
cp "$(command -v sway)" "$tmp/sway"
env -i PATH="$PATH" HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman \
  "$tmp/sway" -c "$tmp/sway.conf" >"$tmp/sway.log" 2>&1 &
sway_pid=$!
display=""
for _ in $(seq 200); do
  display=$(cd "$tmp/run" && compgen -G 'wayland-*' | grep -v lock | head -n 1)
  [[ -n $display ]] && break
  sleep 0.1
done
[[ -n $display ]] || { echo "FAIL: sway starts [$(tail -n 1 "$tmp/sway.log")]"; exit 1; }

env -i PATH="$PATH" HOME="$tmp/home" LC_ALL=C.UTF-8 XDG_RUNTIME_DIR="$tmp/run" XDG_DATA_HOME="$tmp/data" XDG_DATA_DIRS=/usr/share XDG_CACHE_HOME="$tmp/cache" \
  WAYLAND_DISPLAY="$display" QT_QPA_PLATFORM=wayland QSG_RHI_BACKEND=opengl LIBGL_ALWAYS_SOFTWARE=1 QSG_RENDER_TIMING=1 \
  QML_IMPORT_PATH="$root/ui:$modules" GRASSFIELD_DEV=1 GRASSFIELD_LANG=en GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" \
  timeout 110 python3 -I - "$root/shell" "$tmp/run/grassfield-lock-state-$display" <<'PY'
import json, os, re, subprocess, sys, threading, time

shell, lock = sys.argv[1:]
FRAME = re.compile(r"\[window (0x[0-9a-f]+)\].*frame rendered in")
# The minute may change while nothing else does: the clock, and what shows the time beside it.
CLOCK = 4
PANELS = (("open", "controlcenter"), ("open", "system"), ("open", "volume"), ("panel", "shortcuts"), ("panel", "forcequit"))
frames, lines, failed = [], [], False


def check(name, ok, seen=""):
    global failed
    failed = failed or not ok
    print(("PASS: " if ok else "FAIL: ") + "shell_at_rest: " + name + (f" [{seen}]" if seen != "" and not ok else ""), flush=True)


# The security process is not there, and without it the session reads locked: its beat, "unlocked" (shell/lib/LockState.js).
def beat():
    for seq in range(1, 1000):
        with open(lock + ".new", "w") as f:
            f.write(json.dumps({"v": 1, "state": "unlocked", "seq": seq, "writer": os.getpid(), "displaysOff": False, "motion": {}, "authorizing": False,
                                "securityKeyboard": False, "refused": 0, "changeUser": False}) + "\n")
        os.rename(lock + ".new", lock)
        time.sleep(2)


def read(stream):
    for line in stream:
        found = FRAME.search(line)
        if found:
            frames.append((time.monotonic(), found[1]))
        elif "scenegraph" not in line:
            lines.append(line)


def until(seconds, ready):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if ready():
            return True
        time.sleep(0.1)
    return ready()


def call(*args, to="menubar"):
    return subprocess.run(["qs", "-p", shell, "ipc", "call", to, *args], capture_output=True, text=True, timeout=20).stdout.strip()


def still(seconds):
    """-> whether nothing was drawn for that long, soon enough."""
    return until(12, lambda: not frames or time.monotonic() - frames[-1][0] > seconds)


def drawn(seconds):
    before = len(frames)
    time.sleep(seconds)
    return len(frames) - before


threading.Thread(target=beat, daemon=True).start()
qs = subprocess.Popen(["qs", "-p", shell, "--no-color"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
threading.Thread(target=read, args=(qs.stdout,), daemon=True).start()
try:
    usable = until(40, lambda: any("grassfield-shell: usable" in line for line in lines))
    check("the menu bar and the Dock are drawn", usable and len(frames) > 0, "".join(lines[-3:]))
    if usable:
        # What the shell says once, without the extension, comes and goes first.
        until(20, lambda: any("degraded notice posted" in line for line in lines))
        time.sleep(1)
        call("dismissAll", to="notifications")
        time.sleep(0.5)
        rests = still(3)
        check("the shell comes to rest", rests, f"{drawn(2)} frames in 2 s")
        if rests:
            count = drawn(5)
            check("left alone, it draws nothing", count <= CLOCK, f"{count} frames in 5 s")
        # (one that never rests says so once)
        for how, kind in PANELS if rests else ():
            before = len(frames)
            call(how, kind, "")
            time.sleep(1.2)  # (motion.panel, the longest way in, and a slow machine)
            shown = call("openKind")
            check(f"{kind} opens and is drawn", shown.startswith(kind) and len(frames) > before, f"{shown}, {len(frames) - before} frames")
            settled, count = still(0.7), drawn(1.5)
            check(f"{kind} open, nothing moves: nothing is drawn", settled and count <= CLOCK, f"{count} frames in 1.5 s")
            call("close")
            time.sleep(0.4)
            settled, count = still(0.7), drawn(0.8)
            check(f"{kind} closed: nothing is drawn", settled and count <= CLOCK, f"{count} frames in 0.8 s")
finally:
    qs.terminate()
    try:
        qs.wait(10)
    except subprocess.TimeoutExpired:
        qs.kill()
sys.exit(1 if failed else 0)
PY
