#!/usr/bin/env bash
# The Omarchy services that Grassfield drops (audit 02 §5.3) and their Grassfield counterparts: crash and low-battery
# notifications, the clickable migrations notice, Night Shift, screenshots, removable media. Logic with fakes (no session,
# no D-Bus, no battery needed) plus static checks of the units, drop-ins, autostart and PKGBUILD that must agree.
set -euo pipefail
export LC_ALL=C; unset GRASSFIELD_LANG LC_MESSAGES  # the helpers translate by locale: the assertions read the English source
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/session-services.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }
pk=$root/packaging

# --- low battery -------------------------------------------------------------------------------------------------------
cat >"$tmp/battery.py" <<'PY'
import importlib.machinery, importlib.util, os, sys, tempfile
sys.dont_write_bytecode = True  # no __pycache__ in packaging/bin (it would be packaged)
loader = importlib.machinery.SourceFileLoader("battery", sys.argv[1] + "/packaging/bin/grassfield-battery-watch")
spec = importlib.util.spec_from_loader("battery", loader); m = importlib.util.module_from_spec(spec); loader.exec_module(m)
last, out = None, []
for cap, status in [(25, "Discharging"), (20, "Discharging"), (19, "Discharging"), (12, "Discharging"), (10, "Discharging"), (9, "Discharging"),
                    (5, "Discharging"), (4, "Discharging"), (5, "Charging"), (18, "Discharging"), (22, "Discharging"), (15, "Discharging"), (3, "Full")]:
    level, last = m.next_warning(last, cap, status)
    out.append(str(level))
print("levels", " ".join(out))
d = tempfile.mkdtemp()
print("no battery", m.read_battery(d))
def device(name, **fields):
    os.makedirs(d + "/" + name, exist_ok=True)
    for k, v in fields.items():
        open(d + "/" + name + "/" + k, "w").write(str(v) + "\n")
device("AC0", type="Mains", online=0)
device("hidpp_battery_0", type="Battery", scope="Device", capacity=3, status="Discharging")
print("a mouse alone", m.read_battery(d))
device("CMB0", type="Battery", capacity=17, status="Discharging")
print("battery", m.read_battery(d))
device("CMB0", energy_full=20000000); device("CMB1", type="Battery", capacity=80, status="Unknown", energy_full=60000000)
print("two", m.read_battery(d))
device("CMB1", status="Charging"); print("one charges", m.read_battery(d))
device("CMB1", present=0); print("one taken out", m.read_battery(d))
device("CMB0", capacity="garbage"); print("unreadable", m.read_battery(d))
# The warning on the screen: one at most, replaced, withdrawn when the charger comes back; an id of an earlier server is not used.
sent = []
class Done:
    def __init__(self, out="", rc=0): self.stdout, self.returncode = out, rc
def run(argv, **kw):
    sent.append(argv)
    if argv[0] == "notify-send": return Done("%d\n" % (40 + len(sent)))
    if "NameHasOwner" in argv[-2]: return Done("(true,)\n")
    if "GetNameOwner" in argv[-2]: return Done("(':1.%s',)\n" % owner)
    return Done()
m.subprocess.run = run; owner = "7"
m.notify(10, 9); first = m.shown
m.notify(5, 4)
n = [a for a in sent if a[0] == "notify-send"]
print("replaced", "-r" not in n[0], n[1][n[1].index("-r") + 1] == str(first[0]), n[0][n[0].index("-i") + 1], n[1][n[1].index("-i") + 1])
last = m.shown; sent.clear(); m.withdraw()
print("withdrawn", [a[-1] for a in sent if a[-2].endswith("CloseNotification")] == [str(last[0])], m.shown)
m.notify(5, 4); owner = "8"; sent.clear(); m.withdraw()
print("another server", any("CloseNotification" in a[-2] for a in sent))
# The signals: a word of UPower's ends the wait at once; none, the time passes; no gdbus, the readings alone.
import subprocess, time
m.SETTLE = 0.05
w = m.Signals.__new__(m.Signals); w.proc = subprocess.Popen(["sh", "-c", "sleep 0.2; echo changed; sleep 0.2"], stdout=subprocess.PIPE)
os.set_blocking(w.proc.stdout.fileno(), False)
t = time.monotonic(); w.wait(20); a = time.monotonic() - t; w.wait(20); w.wait(0.1)
print("signals", a < 5, w.proc is None, time.monotonic() - t < 10)
os.environ["GRASSFIELD_POWER_SUPPLY"] = d + "/none"
print("exit-without-battery", m.main())
# Stability audit 2026-12-30, ST-B10: a computer whose battery cannot be read at the start (here: one with a charge that is not
# a number, one out of its bay) stays watched; only a computer without one ends the program (a power line and a mouse are none).
class Stays(Exception): pass
class Waited:
    def wait(self, seconds): raise Stays()
m.Signals = Waited
os.environ["GRASSFIELD_POWER_SUPPLY"] = d
try: stayed = m.main()
except Stays: stayed = "watching"
only = tempfile.mkdtemp()
for name in ("AC0", "hidpp_battery_0"): os.symlink(d + "/" + name, only + "/" + name)
os.environ["GRASSFIELD_POWER_SUPPLY"] = only
print("unreadable-at-start", m.read_battery(d), m.has_battery(d), stayed, m.has_battery(only), m.main())
# The next reading (stability audit 2026-11-30, 4.4): 30 s at or near a level, longer while the next level is far, at most 5 min.
print("intervals", [round(m.next_interval(c, 30.0)) for c in (100, 50, 26, 22, 21, 20, 15, 11, 6, 5, 3, None)])
PY
out=$(python3 -I "$tmp/battery.py" "$root")
desc="low battery: one warning each time the charge falls through 20, 10 and 5 percent; re-armed by charging or going above 20"
check grep -qx "levels None 20 None None 10 None 5 None None 20 None 20 None" <<<"$out"
desc="low battery: the next reading comes before a fast drain (2 %/min) can pass the next level: 5 min when full, 30 s near a level"
check bash -c 'grep -qx "intervals \[300, 300, 90, 30, 30, 150, 75, 30, 30, 30, 30, 30\]" <<<"$1"' _ "$out"
desc="low battery: reads sysfs, and a machine without a battery exits cleanly"
check bash -c 'grep -qx "no battery None" <<<"$1" && grep -qx "battery (17, .Discharging.)" <<<"$1" && grep -qx "exit-without-battery 0" <<<"$1"' _ "$out"
desc="low battery: a battery that cannot be read at the start is still watched; a power line and a mouse alone end the program (ST-B10)"
check grep -qx "unreadable-at-start None True watching False 0" <<<"$out"
desc="low battery: found by its type, whatever its name (CMB0, macsmc-battery); a mouse is not one; two count as one by their energy"
check bash -c 'grep -qx "a mouse alone None" <<<"$1" && grep -qx "two (64, .Discharging.)" <<<"$1" && grep -qx "one charges (64, .Charging.)" <<<"$1" && grep -qx "one taken out (17, .Discharging.)" <<<"$1" && grep -qx "unreadable None" <<<"$1"' _ "$out"
desc="low battery: a new level replaces the warning on the screen, with a battery for a symbol; it goes when the charger is back, never another server's notice"
check bash -c 'grep -qx "replaced True True battery-low battery-caution" <<<"$1" && grep -qx "withdrawn True None" <<<"$1" && grep -qx "another server False" <<<"$1"' _ "$out"
desc="low battery: UPower's word ends the wait at once, and the readings go on without it"
check grep -qx "signals True True True" <<<"$out"
desc="low battery: the unit starts whatever the kernel names the battery"
check bash -c '! grep -q "BAT\*" "$1" && grep -qx "ConditionDirectoryNotEmpty=/sys/class/power_supply" "$1"' _ "$pk/systemd/grassfield-battery-watch.service"

# --- crash notifications: the notice rules and their fixtures are in tests/shell/crash_watch.sh --------------------------------

# --- migrations notice (clickable) -------------------------------------------------------------------------------------
mkdir -p "$tmp/bin"
cat >"$tmp/bin/omarchy-migrate" <<'SH'
#!/bin/sh
printf '%s\n' $FAKE_PENDING
SH
printf '#!/bin/sh\nexit 0\n' >"$tmp/bin/busctl"
printf '#!/bin/sh\necho "notify-send $*" >>"$FAKE_LOG"\nprintf "%%s" "$FAKE_ANSWER"\n' >"$tmp/bin/notify-send"
printf '#!/bin/sh\necho "systemd-run $*" >>"$FAKE_LOG"\n' >"$tmp/bin/systemd-run"
chmod +x "$tmp/bin"/*
migrate() { : >"$tmp/log"; FAKE_LOG=$tmp/log FAKE_PENDING="$1" FAKE_ANSWER="$2" XDG_RUNTIME_DIR=$tmp PATH="$tmp/bin:/usr/bin:/bin" bash "$pk/bin/grassfield-migrate-notify" >/dev/null 2>&1 || true; }
desc="migrations notice: a click (default action) opens Omarchy's migration terminal through the user manager"
migrate "1 2" default
check bash -c 'grep -q "notify-send .*-A default=Finish .*Omarchy still has settings to finish Click to finish them in its terminal\." "$1/log" && grep -q "systemd-run --user --collect --quiet --property=ExitType=cgroup -- omarchy-launch-floating-terminal-with-presentation omarchy-migrate" "$1/log"' _ "$tmp"
desc="migrations notice: dismissed without a click starts nothing"
migrate "1" ""
check bash -c 'grep -q "Click to finish them in its terminal\." "$1/log" && ! grep -q systemd-run "$1/log"' _ "$tmp"
desc="migrations notice: in a French session the title, text and button are French (GRASSFIELD_LANG fr_FR.UTF-8 or fr; en stays English)"
GRASSFIELD_LANG=fr_FR.UTF-8 migrate "1 2" ""
check bash -c 'grep -q "default=Terminer -- Omarchy a encore des réglages à terminer Cliquez pour les terminer dans son terminal\." "$1/log"' _ "$tmp"
GRASSFIELD_LANG=fr migrate "1" ""
check bash -c 'grep -q "Cliquez pour les terminer dans son terminal\." "$1/log"' _ "$tmp"
GRASSFIELD_LANG=en migrate "1" ""
check bash -c 'grep -q "default=Finish -- Omarchy still has settings to finish Click" "$1/log"' _ "$tmp"
desc="migrations notice: nothing pending, nothing shown"
migrate "" ""
check bash -c '[[ ! -s "$1/log" ]]' _ "$tmp"
# Settings asks how many are left (docs/specs/updates.md U46): a number, or no answer; never a guess.
pending() { FAKE_PENDING="$1" PATH="$tmp/bin:/usr/bin:/bin" bash "$pk/bin/grassfield-migrate-notify" --pending 2>/dev/null; }
desc="migrations: --pending prints how many are left"
check test "$(pending "1 2"):$(pending "7"):$(pending "")" == "2:1:0"
desc="migrations: --pending fails when Omarchy gives no answer"
printf '#!/bin/sh\nexit 127\n' >"$tmp/bin/omarchy-migrate"
if pending "" >/dev/null; then echo "FAIL: $desc"; fail=1; else echo "PASS: $desc"; fi
printf '#!/bin/sh\n[ -n "$FAKE_PENDING" ] || exit 1\nprintf "%%s\\n" $FAKE_PENDING\n' >"$tmp/bin/omarchy-migrate"
desc="migrations: exit 1 with nothing is Omarchy's way to say none"
check test "$(pending "")" == 0
# The click's unit must outlive the launcher's first process: Omarchy's launcher ends with setsid, which forks. Played with the
# real user manager when there is one (SKIP elsewhere, a test container's case).
desc="migrations notice: what the click starts is still there after its first process ended (ExitType=cgroup)"
if systemctl --user show-environment >/dev/null 2>&1; then
  rm -f "$tmp/alive"
  systemd-run --user --collect --quiet --property=ExitType=cgroup -- setsid -f sh -c "sleep 1; : >'$tmp/alive'" && sleep 2.5
  check test -e "$tmp/alive"
else
  echo "SKIP: $desc (no user manager)"
fi

# --- Night Shift ---------------------------------------------------------------------------------------------------------
cat >"$tmp/bin/hyprctl" <<'SH'
#!/bin/sh
# hyprctl hyprsunset temperature [N]
[ -e "$FAKE_DIR/stopped" ] && { echo "Couldn't connect to /run/user/1000/hypr/11cbc6c5_1_2/.hyprsunset.sock. (3)"; exit "$(cat "$FAKE_DIR/stopped")"; }
if [ -n "${3:-}" ]; then echo "$3" >"$FAKE_DIR/temp"; echo ok; else cat "$FAKE_DIR/temp"; fi
SH
printf '#!/bin/sh\n[ ! -e "$FAKE_DIR/nosunset" ]\n' >"$tmp/bin/pgrep"
printf '#!/bin/sh\nexit 0\n' >"$tmp/bin/hyprsunset"
chmod +x "$tmp/bin"/*
printf '#!/bin/sh\nFAKE_DIR=%s PATH=%s/bin:/usr/bin:/bin exec bash %s/bin/grassfield-nightshift "$@"\n' "$tmp" "$tmp" "$pk" >"$tmp/ns"
chmod +x "$tmp/ns"
echo 6500 >"$tmp/temp"
desc="Night Shift: status, toggle on (4000 K), toggle off (6500 K), explicit on/off"
check bash -c '[[ $("$1" status) == off ]] && "$1" toggle && [[ $("$1" status) == on && $(cat "$2/temp") == 4000 ]] && "$1" toggle && [[ $("$1" status) == off && $(cat "$2/temp") == 6500 ]] && "$1" on && [[ $(cat "$2/temp") == 4000 ]] && "$1" off && [[ $(cat "$2/temp") == 6500 ]]' _ "$tmp/ns" "$tmp"

# hyprsunset stopped: hyprctl prints its error, a path with the user's number in it, on standard output.
echo 4000 >"$tmp/temp"
desc="Night Shift: off while hyprsunset does not run, whatever hyprctl prints (the 1000 of /run/user/1000 was read as a warm temperature)"
: >"$tmp/nosunset"; echo 3 >"$tmp/stopped"; a=$("$tmp/ns" status); rm "$tmp/nosunset"; b=$("$tmp/ns" status); echo 0 >"$tmp/stopped"; c=$("$tmp/ns" status); rm "$tmp/stopped"
check test "$a $b $c $("$tmp/ns" status)" = "off off off on"

# --- screenshots, autostart, units, packaging ---------------------------------------------------------------------------
sys=$root/config/hypr/grassfield/system.lua
desc="screenshots: Super+Shift+3 (by keycode) runs Grassfield's capture of the screen, Super+Shift+4 and Print a selection, never Omarchy's tool (ADR-0035 D-10)"
check bash -c 'grep -q "^bind(\"SUPER + SHIFT + code:12\", \"Screenshot of the screen\", capture(\"screen\"))" "$1" && grep -q "^bind(\"SUPER + SHIFT + code:13\", \"Screenshot of a selection\", capture(\"selection\"))" "$1" && grep -q "^bind(\"PRINT\", \"Screenshot of a selection\", capture(\"selection\"))" "$1" && grep -q "exec_cmd(\"/usr/lib/grassfield/grassfield-capture \" .. mode)" "$1" && ! grep -q "omarchy-capture" "$1"' _ "$sys"
desc="Capture Text: Super+Shift+2 and the keypad's 2 (keycodes 11 and 88) run grassfield-capture text, each bound once, in the real session only (ADR-0066 A4)"
check bash -c 'grep -q "^bind(\"SUPER + SHIFT + code:11\", \"Capture text from the screen\", capture(\"text\"))" "$2" && grep -q "^also(\"SUPER + SHIFT + code:88\", \"SUPER + SHIFT + code:11\", \"Capture text from the screen\", capture(\"text\"))" "$2" && ! grep -Eq "code:(11|88)\"" "$1" && for k in 11 88; do [ "$(grep -c "(\"SUPER + SHIFT + code:$k\"" "$2")" = 1 ] || exit 1; done' _ "$root/config/hypr/grassfield/bindings.lua" "$sys"
desc="capture toolbar: Super+Shift+5 (by keycode) opens the shell's toolbar, bound once (bindings.lua, not system.lua); Ctrl+Super+Esc runs grassfield-capture stop in the real session (ADR-0045 OC-1)"
check bash -c 'grep -q "bind(\"SUPER + SHIFT + code:14\", \"Screenshot and recording options\", shell(\"capture\", \"toggle\"))" "$1" && ! grep -q "code:14" "$2" && grep -q "^bind(\"SUPER + CTRL + ESCAPE\", \"Stop the screen recording\", capture(\"stop\"))" "$2" && ! grep -q "ESCAPE" <(grep -v "SUPER + ALT + ESCAPE\|CTRL + SHIFT + ESCAPE\|SUPER + SHIFT + ESCAPE" "$1")' _ "$root/config/hypr/grassfield/bindings.lua" "$sys"
desc="screenshots and the capture toolbar: the numeric keypad's 3, 4 and 5 (keycodes 89, 83 and 84, the same with NumLock on or off) do what the top row's do, each bound once, outside Settings' list of literal bind() lines"
check bash -c 'grep -q "^also(\"SUPER + SHIFT + code:89\", \"SUPER + SHIFT + code:12\", \"Screenshot of the screen\", capture(\"screen\"))" "$2" && grep -q "^also(\"SUPER + SHIFT + code:83\", \"SUPER + SHIFT + code:13\", \"Screenshot of a selection\", capture(\"selection\"))" "$2" && grep -q "also(\"SUPER + SHIFT + code:84\", \"SUPER + SHIFT + code:14\", \"Screenshot and recording options\", shell(\"capture\", \"toggle\"))" "$1" && ! grep -q "code:84" "$2" && ! grep -Eq "code:(83|89)" "$1" && ! grep -Eq "^bind\(\"[^\"]*code:(83|84|89)" "$1" && for k in 83 84 89; do [ "$(grep -c "code:$k\"" "$1" "$2" | awk -F: "{ s += \$2 } END { print s }")" = 1 ] || exit 1; done' _ "$root/config/hypr/grassfield/bindings.lua" "$sys"
# Hyprland's code:N is the xkb keycode (evdev + 8): the installed keymap data must give these keys those numbers.
xkb_codes=/usr/share/X11/xkb/keycodes/evdev
if [[ -r $xkb_codes ]]; then
  desc="screenshots: the keycodes bound are the installed xkb data's: <AE03> 12, <AE04> 13, <AE05> 14, <KP3> 89, <KP4> 83, <KP5> 84"
  check bash -c 'for p in AE03=12 AE04=13 AE05=14 KP3=89 KP4=83 KP5=84; do grep -Eq "^[[:space:]]*<${p%=*}>[[:space:]]*=[[:space:]]*${p#*=};" "$1" || exit 1; done' _ "$xkb_codes"
else
  echo "SKIP: screenshots: no $xkb_codes to check the keypad keycodes against"
fi
desc="screenshots: slurp's crosshair layer (namespace selection) is never faded out, so no picture shows it (ADR-0035 D-10)"
check grep -q 'hl.layer_rule({ name = "gf-capture-selection-no-anim", match = { namespace = "^selection\$" }, no_anim = true })' "$root/config/hypr/grassfield/windows.lua"
desc="capture toolbar: the countdown plate's layer goes without a fade, and both capture layers are blurred (ADR-0045 OC-1)"
check bash -c 'grep -q "hl.layer_rule({ name = \"gf-capture-countdown-no-anim\", match = { namespace = \"^grassfield-capture-countdown\$\" }, no_anim = true })" "$1" && grep -q "|stages|capture|capture-countdown|capture-thumbnail|miniature|miniature-part)\\$\" }, blur = true" "$1"' _ "$root/config/hypr/grassfield/windows.lua"
desc="floating thumbnail: its cards map and unmap without a fade, so none is left in the next picture (ADR-0066 A2)"
check grep -q 'hl.layer_rule({ name = "gf-capture-thumbnail-no-anim", match = { namespace = "^grassfield-capture-thumbnail\$" }, no_anim = true })' "$root/config/hypr/grassfield/windows.lua"
desc="capture toolbar: its own layer maps without a fade, so the keyboard hand-over between displays does not blink the bar (ADR-0045 OC-1)"
check grep -q 'hl.layer_rule({ name = "gf-capture-toolbar-no-anim", match = { namespace = "^grassfield-capture\$" }, no_anim = true })' "$root/config/hypr/grassfield/windows.lua"

auto=$root/config/hypr/grassfield/autostart.lua
for unit in crash-watch battery-watch migrate-notify automount server-documents; do
  desc="grassfield-$unit.service: started by the session, skips itself outside it, hardened, installed by the PKGBUILD"
  u=$pk/systemd/grassfield-$unit.service
  check bash -c 'grep -q "grassfield-$3.service" "$1" && grep -qx "ConditionEnvironment=GRASSFIELD_SESSION=1" "$2" && grep -qx "NoNewPrivileges=yes" "$2" && grep -qx "ProtectSystem=strict" "$2" && grep -qx "PrivateTmp=yes" "$2" && grep -q "grassfield-\$unit.service" "$4" && grep -q "for unit in .*$3" "$4"' _ "$auto" "$u" "$unit" "$pk/arch/PKGBUILD"
done
# The Secret Service handover (ADR-0035 D-12): its first phase (a leftover ksecretd lets go of org.freedesktop.secrets) ends
# before the shell starts, so no app opened from the Dock reaches KWallet there; the shell never waits more than 10 s for it.
u=$pk/systemd/grassfield-secrets-handover.service
# The command itself, run with stand-ins for uwsm, systemctl and pgrep (A11-04: nothing waits for anything it does not need).
if command -v lua >/dev/null; then
  mkdir -p "$tmp/auto"
  for c in uwsm systemctl; do printf '#!/bin/sh\necho "%s $*" >>"$AUTO_LOG"\n[ "$1" != finalize ] || exit "${FINALIZE_RC:-0}"\n' "$c" >"$tmp/auto/$c"; done
  printf '#!/bin/sh\n[ -n "$KSECRETD" ]\n' >"$tmp/auto/pgrep"
  # The shell beats after three half seconds (never with NO_BEAT).
  printf '#!/bin/sh\necho "sleep $*" >>"$AUTO_LOG"\n[ -n "$NO_BEAT" ] || [ "$(grep -c "sleep 0.5" "$AUTO_LOG")" -lt 3 ] || echo "1 1" >"$XDG_RUNTIME_DIR/grassfield-shell-beat"\n' >"$tmp/auto/sleep"
  printf '#!/bin/sh\necho "hook $*" >>"$AUTO_LOG"\n' >"$tmp/auto/omarchy-hook"
  printf '#!/bin/sh\necho "files $*" >>"$AUTO_LOG"\n' >"$tmp/auto/grassfield-files"
  chmod +x "$tmp/auto"/*
  lua - "$auto" >"$tmp/auto/command" <<'LUA'
local n = 0
hl = { on = function(_, f) f() end, exec_cmd = function(c) n = n + 1; if n == 1 then io.write(c) end end }
dofile(arg[1])
LUA
  mkdir -p "$tmp/auto/run"
  # An earlier session's beat is there each time: it must not stand for the new shell's.
  run_auto() { : >"$tmp/auto/log"; echo "9 9" >"$tmp/auto/run/grassfield-shell-beat"; XDG_RUNTIME_DIR=$tmp/auto/run AUTO_LOG=$tmp/auto/log PATH="$tmp/auto:$PATH" sh -c "$(cat "$tmp/auto/command")" >/dev/null 2>&1; }
  desc="autostart: the environment first, then what the person sees in one systemctl that waits for none, and the rest once the shell runs, the person's own hooks last"
  run_auto
  check bash -c '[[ $(wc -l <"$1") == 9 && $(sed -n 3,5p "$1" | sort -u) == "sleep 0.5" && $(sed -n 6p "$1") == "sleep 5" && $(sed -n 7p "$1") == "systemctl --user start --no-block grassfield-crash-watch.service "* && $(sed -n 8p "$1") == "files --seed-default-apps" && $(sed -n 9p "$1") == "hook post-boot" && $(sed -n 1p "$1") == "uwsm finalize WAYLAND_DISPLAY "* && $(sed -n 2p "$1") == "systemctl --user start --no-block grassfield-shell.service grassfield-security.service "* ]]' _ "$tmp/auto/log"
  # Stability audit of 2026-12-30, ST-L10: the runtime directory outlives a session (another one open, lingering).
  desc="autostart: the loop detector's ledger and the safe mode state of an earlier session are gone before the units start; nothing else of that directory is"
  mkdir -p "$tmp/auto/run/grassfield"
  for f in shell-failures shell-failures.new shell-safe-mode shell-safe-mode.new shell-failures-long shell-failures-long.new shell-safe-mode-again other; do echo old >"$tmp/auto/run/grassfield/$f"; done
  printf '#!/bin/sh\necho "systemctl $*" >>"$AUTO_LOG"\ncase "$*" in *grassfield-shell.service*) ls "$XDG_RUNTIME_DIR/grassfield" >"$AUTO_LOG.seen" ;; esac\n' >"$tmp/auto/systemctl"
  run_auto
  check bash -c '[[ $(cat "$1.seen") == other ]]' _ "$tmp/auto/log"
  desc="autostart: a runtime directory of ours that is a link is left alone"
  rm -rf "$tmp/auto/run/grassfield"; mkdir -p "$tmp/auto/elsewhere"; echo keep >"$tmp/auto/elsewhere/shell-safe-mode"; ln -s "$tmp/auto/elsewhere" "$tmp/auto/run/grassfield"
  run_auto
  check bash -c '[[ $(cat "$1/elsewhere/shell-safe-mode") == keep ]] && grep -q -- "--no-block grassfield-shell.service" "$1/log"' _ "$tmp/auto"
  rm -rf "$tmp/auto/run/grassfield" "$tmp/auto/elsewhere"
  printf '#!/bin/sh\necho "systemctl $*" >>"$AUTO_LOG"\n' >"$tmp/auto/systemctl"
  desc="autostart: a shell that never starts holds the rest back for 20 seconds, no longer"
  NO_BEAT=1 run_auto; export -n NO_BEAT
  check bash -c '[[ $(grep -c "sleep 0.5" "$1") == 40 ]] && grep -q "no-block grassfield-crash-watch.service" "$1"' _ "$tmp/auto/log"
  desc="autostart: a ksecretd left over from an earlier session lets go of the secrets before anything else starts"
  KSECRETD=1 run_auto; export -n KSECRETD
  check bash -c '[[ $(sed -n 2p "$1") == "systemctl --user start grassfield-secrets-handover.service" && $(sed -n 3p "$1") == *"--no-block grassfield-shell.service"* ]]' _ "$tmp/auto/log"
  desc="autostart: the shell and the security process start even when the environment's import failed"
  FINALIZE_RC=1 run_auto
  check grep -q -- "--no-block grassfield-shell.service grassfield-security.service" "$tmp/auto/log"
  desc="autostart: every unit of ours that starts by itself is in it, once"
  check bash -c '[[ $(sed -n "s/.*--no-block //p" "$1" | tr " " "\n" | sort | uniq -d | wc -l) == 0 && $(sed -n "s/.*--no-block //p" "$1" | wc -w) == 19 ]]' _ "$tmp/auto/log"
  desc="autostart: every unit it names is installed"
  missing=""
  for u in $(sed -n 's/.*--no-block //p' "$tmp/auto/log"); do [[ -f $pk/systemd/$u ]] || missing+=" $u"; done
  check test -z "$missing"
  unset KSECRETD FINALIZE_RC NO_BEAT
fi
desc="grassfield-shell.service comes after the menu bridge (applications look for it once, as they start)"
check grep -qx "After=grassfield-menu-bridge.service" "$pk/systemd/grassfield-shell.service"
u=$pk/systemd/grassfield-secrets-handover.service
desc="grassfield-secrets-handover.service: started by the session, skips itself outside it, NoNewPrivileges, seccomp, no CapabilityBoundingSet= (no user namespace), installed by the PKGBUILD"
check bash -c 'grep -qx "ConditionEnvironment=GRASSFIELD_SESSION=1" "$1" && grep -qx "NoNewPrivileges=yes" "$1" && grep -qx "SystemCallFilter=@system-service" "$1" && grep -qx "RestrictAddressFamilies=AF_UNIX" "$1" && ! grep -q "^CapabilityBoundingSet=" "$1" && grep -q "for unit in .*secrets-handover" "$2"' _ "$u" "$pk/arch/PKGBUILD"
desc="grassfield-secrets-handover.service: no core file, no swap, no Qt D-Bus message dump (secret values pass through it)"
check bash -c 'grep -qx "LimitCORE=0" "$1" && grep -qx "MemorySwapMax=0" "$1" && grep -qx "UnsetEnvironment=QDBUS_DEBUG" "$1"' _ "$u"
# In a user unit these options make systemd add PrivateUsers=self (systemd src/core/exec-invoke.c,
# exec_context_need_unprivileged_private_users), and from that namespace /proc/<pid>/exe of the handover's peers cannot be read:
# it would refuse every peer (ADR-0035 decision 2c-6). tests/integration/secrets_handover.sh shows that refusal.
desc="grassfield-secrets-handover.service: none of the options that would put it in a user namespace of its own"
check bash -c '! grep -qE "^(PrivateUsers|PrivateTmp|PrivateDevices|PrivateNetwork|NetworkNamespacePath|PrivateIPC|IPCNamespacePath|PrivateMounts|PrivatePIDs|MountAPIVFS|BindLogSockets|BindPaths|BindReadOnlyPaths|TemporaryFileSystem|RootDirectory|RootImage|ExtensionDirectories|ExtensionImages|ProtectSystem|ProtectHome|ProtectProc|ProcSubset|ProtectKernelTunables|ProtectKernelModules|ProtectKernelLogs|ProtectControlGroups|ProtectClock|ProtectHostname|ReadWritePaths|ReadOnlyPaths|InaccessiblePaths|ExecPaths|NoExecPaths)=" "$1"' _ "$u"
desc="grassfield-secrets-handover.service: Type=notify with a 10 s start limit, no [Install], runs the helper where CMake installs it"
check bash -c 'grep -qx "Type=notify" "$1" && grep -qx "NotifyAccess=main" "$1" && grep -qx "TimeoutStartSec=10" "$1" && ! grep -q "^\[Install\]" "$1" && grep -qx "ExecStart=/usr/lib/grassfield/grassfield-secrets-handover" "$1" && grep -q "RUNTIME DESTINATION lib/grassfield" "$2" && grep -q "cmake --install \"\$srcdir/secrets-handover-build\"" "$3"' _ "$u" "$root/apps/secrets-handover/CMakeLists.txt" "$pk/arch/PKGBUILD"
# The backups (owner decision Q-129, ADR-0104): an hourly timer and a oneshot; the units' names are what the In Progress host reads, and
# neither is a template (launchers make transient units of that prefix).
t=$pk/systemd/grassfield-backup.timer
desc="grassfield-backup.timer: hourly, made up for after a time off, not at the session's start, session only, started by the autostart, installed by the PKGBUILD with its two units"
check bash -c 'grep -qx "OnCalendar=hourly" "$1" && grep -qx "Persistent=true" "$1" && grep -qx "RandomizedDelaySec=10min" "$1" && grep -qx "ConditionEnvironment=GRASSFIELD_SESSION=1" "$1" &&
  grep -qx "Unit=app-org.grassfield.Settings@backup.service" "$1" && sed -n "/^  local later = /,/^  hl.exec_cmd/p" "$2/config/hypr/grassfield/autostart.lua" | grep -q " grassfield-backup.timer " &&
  for f in grassfield-backup.timer app-org.grassfield.Settings@backup.service app-org.grassfield.Settings@restore.service; do grep -qF "packaging/systemd/$f" "$2/packaging/arch/PKGBUILD" || exit 1; done &&
  ! ls "$2/packaging/systemd" | grep -q "@\.service$"' _ "$t" "$root"
for unit in "backup:run --scheduled" "restore:run-restore"; do
  desc="app-org.grassfield.Settings@${unit%%:*}.service: a oneshot behind everything else, session only, no core file, no Qt D-Bus message dump, a stop that reaches the program alone"
  check bash -c 'for l in "Type=oneshot" "ExecStart=/usr/lib/grassfield/grassfield-backup $2" "ConditionEnvironment=GRASSFIELD_SESSION=1" "Slice=background.slice" "IOSchedulingClass=idle" "LimitCORE=0" \
    "UnsetEnvironment=QDBUS_DEBUG" "NoNewPrivileges=yes" "KillMode=mixed"; do grep -qx -- "$l" "$1" || exit 1; done; ! grep -q "^\[Install\]" "$1"' _ "$pk/systemd/app-org.grassfield.Settings@${unit%%:*}.service" "${unit#*:}"
done
# Stability audit 2026-12-30, ST-B09: a backup that hangs kept its unit active for ever, and the hourly timer starts nothing while it is.
desc="app-org.grassfield.Settings@backup.service: a time limit half an hour after the program's own twelve hours (it ends its run and says why first); a restore, which a person waits for, has none"
check bash -c 'grep -qx "TimeoutStartSec=12h 30min" "$1/app-org.grassfield.Settings@backup.service" && grep -qx "TimeoutStartSec=infinity" "$1/app-org.grassfield.Settings@restore.service" &&
  grep -qx "constexpr int kRunLimitMs = 12 \* 3600 \* 1000;" "$2/apps/backup/src/engine.cpp"' _ "$pk/systemd" "$root"
desc="app-org.grassfield.Settings@restore.service: gives a folder back its rights (a shared folder's set-group-ID is one), which RestrictSUIDSGID= refuses; the backup, which writes none, keeps it"
check bash -c '! grep -q "^RestrictSUIDSGID=" "$1/app-org.grassfield.Settings@restore.service" && grep -qx "RestrictSUIDSGID=yes" "$1/app-org.grassfield.Settings@backup.service"' _ "$pk/systemd"
# ADR-0041 step 2b (U31): pacman's local database watched by a path unit; its oneshot service waits for a transaction's
# burst to settle and asks the shell for a check (`update check system`); both start with the session and skip themselves
# outside it; nothing runs as root.
p=$pk/systemd/grassfield-pacman-watch.path
u=$pk/systemd/grassfield-pacman-watch.service
h=$pk/bin/grassfield-pacman-watch
desc="grassfield-pacman-watch.path: watches /var/lib/pacman/local (PathChanged), starts its service, session-only, part of the session target, a trigger limit set, started by autostart and installed by the PKGBUILD"
check bash -c 'grep -qx "PathChanged=/var/lib/pacman/local" "$1" && grep -qx "Unit=grassfield-pacman-watch.service" "$1" && grep -qx "ConditionEnvironment=GRASSFIELD_SESSION=1" "$1" && grep -qx "PartOf=graphical-session.target" "$1" && grep -qE "^TriggerLimitIntervalSec=[0-9]+$" "$1" && grep -qE "^TriggerLimitBurst=[0-9]+$" "$1" && grep -q "grassfield-pacman-watch.path" "$2" && grep -q "grassfield-pacman-watch.path\" \"\$pkgdir/usr/lib/systemd/user/grassfield-pacman-watch.path\"" "$3"' _ "$p" "$auto" "$pk/arch/PKGBUILD"
desc="grassfield-pacman-watch.service: oneshot, runs the helper, session-only, hardened, Quickshell's option variables and the helper's knobs cleared, a start limit, a start timeout past the lock wait, installed by the PKGBUILD"
check bash -c 'grep -qx "Type=oneshot" "$1" && grep -qx "ExecStart=/usr/lib/grassfield/grassfield-pacman-watch" "$1" && grep -qx "ConditionEnvironment=GRASSFIELD_SESSION=1" "$1" && grep -qx "NoNewPrivileges=yes" "$1" && grep -qx "ProtectSystem=strict" "$1" && grep -qx "PrivateTmp=yes" "$1" && grep -qx "UnsetEnvironment=QS_CONFIG_PATH QS_CONFIG_NAME QS_MANIFEST GRASSFIELD_PACMAN_WATCH_LOCK GRASSFIELD_PACMAN_WATCH_LOCK_WAIT GRASSFIELD_PACMAN_WATCH_SETTLE GRASSFIELD_PACMAN_WATCH_IPC" "$1" && grep -qE "^StartLimitIntervalSec=[0-9]+$" "$1" && grep -qE "^StartLimitBurst=[0-9]+$" "$1" && t=$(sed -nE "s/^TimeoutStartSec=([0-9]+)$/\1/p" "$1") && [[ -n $t ]] && ((t > 1800)) && grep -q "for unit in .*pacman-watch" "$2"' _ "$u" "$pk/arch/PKGBUILD"
desc="grassfield-pacman-watch: executable, clears Quickshell's option variables, waits for pacman's lock, asks the shell by its path (update check system) and nothing else (no systemctl, pacman or privilege)"
check bash -c '[[ -x "$1" ]] && grep -q "unset QS_CONFIG_PATH QS_CONFIG_NAME QS_MANIFEST" "$1" && grep -q "lock=/var/lib/pacman/db.lck" "$1" && grep -q "qs ipc -p /usr/share/grassfield/shell call update check system" "$1" && ! grep -v "^#" "$1" | grep -qE "systemctl|sudo|pkexec|pacman |hyprctl"' _ "$h"
# The helper under test never reaches a live shell: GRASSFIELD_SESSION is unset for the dev-session cases, and the
# real-session case (the knobs ignored) runs against a fake `qs` on a private PATH that only logs its arguments (the
# integrator's review of 69757ef, major 5).
watch_dir=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/pacman-watch.XXXXXX")
mkdir -p "$watch_dir/bin"
printf '#!/bin/sh\necho "qs $*" >>"$FAKE_QS_LOG"\necho "No running instances"\nexit 1\n' >"$watch_dir/bin/qs"
printf '#!/bin/sh\necho "asked $*" >>"$FAKE_IPC_LOG"\necho "ok"\n' >"$watch_dir/ipc.sh"
chmod +x "$watch_dir/bin/qs" "$watch_dir/ipc.sh"
desc="grassfield-pacman-watch: a dev session outside the real one may replace the call and shorten the waits (the knobs); the real session ignores them and asks the shell by its path (a fake qs here, never the live shell)"
check bash -c ': >"$2/ipc.log"; : >"$2/qs.log"
  out=$(env -u GRASSFIELD_SESSION GRASSFIELD_DEV=1 GRASSFIELD_PACMAN_WATCH_SETTLE=0 GRASSFIELD_PACMAN_WATCH_LOCK="$2/none" GRASSFIELD_PACMAN_WATCH_IPC="$2/ipc.sh" FAKE_IPC_LOG="$2/ipc.log" "$1") && [[ $out == ok ]] && [[ $(cat "$2/ipc.log") == "asked call update check system" ]] || exit 1
  out2=$(env GRASSFIELD_DEV=1 GRASSFIELD_SESSION=1 GRASSFIELD_PACMAN_WATCH_SETTLE=0 GRASSFIELD_PACMAN_WATCH_LOCK="$2/none" GRASSFIELD_PACMAN_WATCH_IPC="$2/ipc.sh" FAKE_IPC_LOG="$2/ipc.log" FAKE_QS_LOG="$2/qs.log" PATH="$2/bin:$PATH" XDG_RUNTIME_DIR="$2" timeout 30 "$1"; echo "rc=$?")
  [[ $out2 == *"rc=0" ]] && [[ $(cat "$2/ipc.log") == "asked call update check system" ]] && [[ $(cat "$2/qs.log") == "qs ipc -p /usr/share/grassfield/shell call update check system" ]]' _ "$h" "$watch_dir"
desc="grassfield-pacman-watch: waits while pacman's lock file exists (the transaction runs) and asks once it is gone; the wait is bounded"
check bash -c ': >"$2/db.lck"; : >"$2/ipc.log"
  env -u GRASSFIELD_SESSION GRASSFIELD_DEV=1 GRASSFIELD_PACMAN_WATCH_SETTLE=0 GRASSFIELD_PACMAN_WATCH_LOCK="$2/db.lck" GRASSFIELD_PACMAN_WATCH_LOCK_WAIT=60 GRASSFIELD_PACMAN_WATCH_IPC="$2/ipc.sh" FAKE_IPC_LOG="$2/ipc.log" "$1" >/dev/null & pid=$!
  sleep 2.5; [[ ! -s "$2/ipc.log" ]] || { kill "$pid" 2>/dev/null; echo "asked while locked"; exit 1; }
  rm -f "$2/db.lck"; wait "$pid"; [[ $(cat "$2/ipc.log") == "asked call update check system" ]] || { echo "not asked after the lock went"; exit 1; }
  : >"$2/db.lck"; : >"$2/ipc.log"
  env -u GRASSFIELD_SESSION GRASSFIELD_DEV=1 GRASSFIELD_PACMAN_WATCH_SETTLE=0 GRASSFIELD_PACMAN_WATCH_LOCK="$2/db.lck" GRASSFIELD_PACMAN_WATCH_LOCK_WAIT=2 GRASSFIELD_PACMAN_WATCH_IPC="$2/ipc.sh" FAKE_IPC_LOG="$2/ipc.log" timeout 30 "$1" >/dev/null
  [[ $(cat "$2/ipc.log") == "asked call update check system" ]] || { echo "not asked after the bound"; exit 1; }' _ "$h" "$watch_dir"
rm -rf "$watch_dir"
# ADR-0041 step 6a (SQ-5 A), amended 2026-12-01 (audit 4.4, G2): the liveness probe of the shell and of the security process,
# one long-lived service its timer starts with the session (and again if it stopped); both skip themselves outside the session;
# the probe's logic is tests/shell/shell_watchdog.sh.
t=$pk/systemd/grassfield-shell-watchdog.timer
u=$pk/systemd/grassfield-shell-watchdog.service
desc="grassfield-shell-watchdog.timer: starts its service 30 s after its own start and 30 s after the service last stopped (never every 30 s while it runs), accurate to a second, session-only, part of the session target, started by autostart and installed by the PKGBUILD"
check bash -c 'grep -qx "OnActiveSec=30s" "$1" && grep -qx "OnUnitInactiveSec=30s" "$1" && ! grep -q "^OnUnitActiveSec=" "$1" && grep -qx "AccuracySec=1s" "$1" && grep -qx "Unit=grassfield-shell-watchdog.service" "$1" &&
  grep -qx "ConditionEnvironment=GRASSFIELD_SESSION=1" "$1" && grep -qx "PartOf=graphical-session.target" "$1" && grep -qx "Requisite=graphical-session.target" "$1" &&
  grep -qE "^    \.\. \".* grassfield-shell-watchdog.timer .*\"$" "$2/config/hypr/grassfield/autostart.lua" &&
  grep -qF "packaging/systemd/grassfield-shell-watchdog.timer\" \"\$pkgdir/usr/lib/systemd/user/grassfield-shell-watchdog.timer\"" "$2/packaging/arch/PKGBUILD"' _ "$t" "$root"
desc="grassfield-shell-watchdog.service: one long-lived probe (Type=simple), restarted after 10 s whatever ends it, a loop of it ended by a start limit (the timer tries again), session-only, hardened, Quickshell's option variables and the probe's test variables cleared, installed by the PKGBUILD"
check bash -c 'grep -qx "Type=simple" "$1" && grep -qx "ExecStart=/usr/lib/grassfield/grassfield-shell-watchdog" "$1" && grep -qx "ConditionEnvironment=GRASSFIELD_SESSION=1" "$1" &&
  grep -qx "Restart=always" "$1" && grep -qx "RestartSec=10" "$1" && grep -qx "StartLimitIntervalSec=300" "$1" && grep -qx "StartLimitBurst=5" "$1" &&
  grep -qx "NoNewPrivileges=yes" "$1" && grep -qx "ProtectSystem=strict" "$1" && grep -qx "ProtectHome=read-only" "$1" && grep -qx "ReadWritePaths=%t" "$1" &&
  grep -qx "PrivateNetwork=yes" "$1" && grep -qx "RestrictAddressFamilies=AF_UNIX" "$1" && grep -qx "SystemCallFilter=@system-service" "$1" && grep -qx "CapabilityBoundingSet=" "$1" &&
  grep -qx "UnsetEnvironment=QS_CONFIG_PATH QS_CONFIG_NAME QS_MANIFEST GRASSFIELD_SHELL_WATCHDOG_PRESSURE GRASSFIELD_SHELL_WATCHDOG_STAT GRASSFIELD_WATCHDOG_PERIOD GRASSFIELD_WATCHDOG_LOOKS" "$1" &&
  grep -qx "RuntimeDirectoryPreserve=yes" "$1" && ! grep -q "^Type=oneshot" "$1" && grep -qE "^  for unit in .* shell-watchdog; do$" "$2/packaging/arch/PKGBUILD"' _ "$u" "$root"
# The password-prompt bridge (ADR-0035 D-9): it identifies its callers through /proc/<pid>/exe, so no option may put it in a
# user namespace of its own (decision 9-8, as 2c-6); passwords pass through it.
u=$pk/systemd/grassfield-prompter.service
desc="grassfield-prompter.service: skips itself outside the session, NoNewPrivileges, seccomp, AF_UNIX only, and no CapabilityBoundingSet= (without a user namespace a user manager cannot apply it: status 218 on every start)"
check bash -c 'grep -qx "ConditionEnvironment=GRASSFIELD_SESSION=1" "$1" && grep -qx "NoNewPrivileges=yes" "$1" && grep -qx "SystemCallFilter=@system-service" "$1" && grep -qx "RestrictAddressFamilies=AF_UNIX" "$1" && ! grep -q "^CapabilityBoundingSet=" "$1" && grep -qx "MemoryDenyWriteExecute=yes" "$1"' _ "$u"
desc="grassfield-prompter.service: no core file, no swap, no GDBus or Qt message dump, Qt keeps GLib's event loop"
check bash -c 'grep -qx "LimitCORE=0" "$1" && grep -qx "MemorySwapMax=0" "$1" && grep -qx "UnsetEnvironment=G_DBUS_DEBUG G_MESSAGES_DEBUG G_DEBUG QDBUS_DEBUG QT_NO_GLIB" "$1"' _ "$u"
desc="grassfield-prompter.service: none of the options that would put it in a user namespace of its own"
check bash -c '! grep -qE "^(PrivateUsers|PrivateTmp|PrivateDevices|PrivateNetwork|NetworkNamespacePath|PrivateIPC|IPCNamespacePath|PrivateMounts|PrivatePIDs|MountAPIVFS|BindLogSockets|BindPaths|BindReadOnlyPaths|TemporaryFileSystem|RootDirectory|RootImage|ExtensionDirectories|ExtensionImages|ProtectSystem|ProtectHome|ProtectProc|ProcSubset|ProtectKernelTunables|ProtectKernelModules|ProtectKernelLogs|ProtectControlGroups|ProtectClock|ProtectHostname|ReadWritePaths|ReadOnlyPaths|InaccessiblePaths|ExecPaths|NoExecPaths)=" "$1"' _ "$u"
# The menu bridge reads /proc/<pid>/exe (penalty identity), /proc/<pid>/ns/pid (MB17) and /proc/<pid>/root/.flatpak-info (MB18)
# of the applications: the same rule as the prompter, and so no CapabilityBoundingSet= either (status 218 without a namespace).
desc="grassfield-menu-bridge.service: none of the options that would put it in a user namespace of its own, no CapabilityBoundingSet=, NoNewPrivileges, seccomp, AF_UNIX only"
check bash -c '! grep -qE "^(PrivateUsers|PrivateTmp|PrivateDevices|PrivateNetwork|NetworkNamespacePath|PrivateIPC|IPCNamespacePath|PrivateMounts|PrivatePIDs|MountAPIVFS|BindLogSockets|BindPaths|BindReadOnlyPaths|TemporaryFileSystem|RootDirectory|RootImage|ExtensionDirectories|ExtensionImages|ProtectSystem|ProtectHome|ProtectProc|ProcSubset|ProtectKernelTunables|ProtectKernelModules|ProtectKernelLogs|ProtectControlGroups|ProtectClock|ProtectHostname|ReadWritePaths|ReadOnlyPaths|InaccessiblePaths|ExecPaths|NoExecPaths)=" "$1" && ! grep -q "^CapabilityBoundingSet=" "$1" && grep -qx "NoNewPrivileges=yes" "$1" && grep -qx "SystemCallFilter=@system-service" "$1" && grep -qx "RestrictAddressFamilies=AF_UNIX" "$1" && grep -qx "MemoryDenyWriteExecute=yes" "$1"' _ "$pk/systemd/grassfield-menu-bridge.service"
desc="grassfield-menu-bridge.service: ready once its names are owned (the shell finds the status items' list there), and never holds the session back"
check bash -c 'grep -qx "Type=notify" "$1" && grep -qx "NotifyAccess=main" "$1" && grep -qx "TimeoutStartSec=5" "$1" && grep -q "sd_notify(0, \"READY=1\")" "$2"' _ "$pk/systemd/grassfield-menu-bridge.service" "$root/bridges/menu-bridge/src/main.cpp"
# Stability audit 2026-12-30, ST-A02 and ST-B03: a service whose thread stands still is ended by its unit. The limit and the
# "alive" line go together: a unit with WatchdogSec= whose program says nothing would be ended every minute.
desc="the menu bridge, Connect, the password prompts and the portal: WatchdogSec= in the unit, only the main process may say \"alive\", and the program says it from its event loop (apps/watchdog.h, a timer and no thread)"
check bash -c 'for pair in "grassfield-menu-bridge:bridges/menu-bridge/src/main.cpp:60" "grassfield-connect:bridges/connect/src/main.cpp:60" \
    "grassfield-prompter:bridges/prompter/src/main.cpp:60" "grassfield-portal:apps/portal/src/main.cpp:45"; do
    IFS=: read -r unit program seconds <<<"$pair"
    grep -qx "WatchdogSec=$seconds" "$1/$unit.service" && grep -qx "NotifyAccess=main" "$1/$unit.service" && grep -q "grassfield::apps::watchdog::start(" "$2/$program" || exit 1
  done
  grep -q "QTimer" "$2/apps/watchdog.h" && ! grep -qE "std::thread|QThread|pthread_create" "$2/apps/watchdog.h"' _ "$pk/systemd" "$root"
desc="the watchdog's end starts the three bridges again (Restart=on-failure); the portal stays Type=dbus without Restart= (the next call starts it), and is killed if it does not go"
check bash -c 'for unit in grassfield-menu-bridge grassfield-connect grassfield-prompter; do grep -qx "Restart=on-failure" "$1/$unit.service" || exit 1; done
  grep -qx "Type=dbus" "$1/grassfield-portal.service" && ! grep -q "^Restart=" "$1/grassfield-portal.service" && grep -qx "TimeoutAbortSec=10" "$1/grassfield-portal.service"' _ "$pk/systemd"
desc="grassfield-prompter.service: the security process's unit is an argument (--peer-unit grassfield-security.service: the secret sheets run beside the polkit agent since ADR-0041 S3, ADR-0035 decision 9-7), the socket directory is kept for the menu bridge, no [Install]"
check bash -c 'grep -qx "ExecStart=/usr/lib/grassfield/grassfield-prompter --peer-unit grassfield-security.service" "$1" && grep -qx "RuntimeDirectory=grassfield" "$1" && grep -qx "RuntimeDirectoryPreserve=yes" "$1" && grep -qx "UMask=0077" "$1" && ! grep -q "^\[Install\]" "$1" && ! grep -q "^Environment=" "$1"' _ "$u"
desc="grassfield-prompter: installed where its unit runs it, built, tested and packaged by the PKGBUILD, which declares gcr-4 and libsecret (step 9e)"
check bash -c 'grep -q "RUNTIME DESTINATION lib/grassfield" "$1" && grep -q "packaging/systemd/grassfield-prompter.service DESTINATION lib/systemd/user" "$1" && grep -q "cmake --install \"\$srcdir/prompter-build\"" "$2" && grep -q "\"\$srcdir/prompter-build/prompter-unit-tests\"" "$2" && grep -qE "^  depends=\(.* gcr-4 libsecret( [^)]*)?\)" "$2" && grep -qE "^ +quickshell gcr-4 libsecret( [^)]*)?\)" "$2"' _ "$root/bridges/prompter/CMakeLists.txt" "$pk/arch/PKGBUILD"
# ADR-0035 decision 10-1 (opus review of step 10, MAJOR): Omarchy's bt-agent never runs beside the bridge's pairing agent.
# Its drop-in skips it in this session and stops it with the session that started it (Omarchy's unit has no PartOf=, and
# the user manager can outlive a logout); the bridge's unit stops one still running before it starts, one way only
# (Conflicts= would let any start of bt-agent in this session stop the bridge, although bt-agent's condition then skips it).
desc="the bt-agent drop-in skips it in this session and stops it with the session; grassfield-prompter.service stops a leftover one first, without Conflicts="
check bash -c 'grep -qx "ConditionEnvironment=!GRASSFIELD_SESSION=1" "$1" && grep -qx "PartOf=graphical-session.target" "$1" && grep -qx "ExecStartPre=-/usr/bin/systemctl --user stop bt-agent.service" "$2" && ! grep -q "^Conflicts=" "$2"' _ "$pk/systemd/bt-agent.service.d/10-grassfield.conf" "$u"
# 2026-11-03: bt-agent's condition must be read after the session imports GRASSFIELD_SESSION (After= the target), and a stop
# must not wait 90 s on an agent that ignores SIGTERM (it ran in the Grassfield session and timed the prompter's start out).
desc="the session environment carries GRASSFIELD_SESSION=1 before the compositor starts; the bt-agent drop-in orders it after graphical-session.target and kills it at once (it ignores SIGTERM)"
check bash -c 'grep -qx "export GRASSFIELD_SESSION=1" "$1" && grep -qx "After=graphical-session.target" "$2" && grep -qx "\[Service\]" "$2" && grep -qx "KillSignal=SIGKILL" "$2"' _ "$pk/uwsm/env-grassfield" "$pk/systemd/bt-agent.service.d/10-grassfield.conf"
desc="session environment: the session's class reaches the user manager, whose units ask for it (localsearch's indexer; audit A4-23)"
check grep -qx "export XDG_SESSION_CLASS=user" "$pk/uwsm/env-grassfield"
# udiskie's password command (ADR-0035 D-9, step 9c): grassfield-askpass, built and installed with the bridge, where the
# automount unit runs it, the disk's name one argument of udiskie's own formatting.
desc="grassfield-automount.service runs udiskie with grassfield-askpass as its password command; the helper is built and installed to /usr/lib/grassfield"
check bash -c 'grep -qx "ExecStart=/usr/lib/grassfield/grassfield-automount" "$1" && grep -qxF "udiskie --automount --no-notify --no-tray --password-prompt \"/usr/lib/grassfield/grassfield-askpass udiskie {device_presentation}\" &" "$3" && grep -qF "install(TARGETS grassfield-prompter grassfield-askpass RUNTIME DESTINATION lib/grassfield)" "$2" && grep -qF "add_executable(grassfield-askpass src/askpass.cpp" "$2"' _ "$pk/systemd/grassfield-automount.service" "$root/bridges/prompter/CMakeLists.txt" "$pk/bin/grassfield-automount"
# A10-11: a stick connected while the session is locked is opened at the unlock, not before (docs/specs/security.md, "Lock
# coverage"). The real program on stand-ins: udiskie only stays, logind's answer is a file, its signals another, read from its first
# line (gdbus listens before it says whose the name is). What the kernel says of the process is waited for, never a delay.
desc="removable media: udiskie is held while logind says the session is locked, goes on at the unlock, and its end is the unit's"
if command -v setsid >/dev/null; then
  mkdir -p "$tmp/am"
  printf '#!/bin/bash\necho $$ >"%s/am/pid"\nwhile [[ ! -e %s/am/end ]]; do sleep 0.05; done\nexit 5\n' "$tmp" "$tmp" >"$tmp/am/udiskie"
  printf '#!/bin/bash\ncase "$*" in *LockedHint*) cat "%s/am/hint" ;; *Display*) echo 7 ;; esac\n' "$tmp" >"$tmp/am/loginctl"
  printf '#!/bin/bash\necho "The name org.freedesktop.login1 is owned by :1.2"\nexec tail -n +1 -f "%s/am/signals"\n' "$tmp" >"$tmp/am/gdbus"
  chmod +x "$tmp/am"/{udiskie,loginctl,gdbus}
  echo no >"$tmp/am/hint"; : >"$tmp/am/signals"
  setsid env -u XDG_SESSION_ID PATH="$tmp/am:$PATH" bash "$pk/bin/grassfield-automount" >/dev/null 2>&1 &
  am=$!
  # Whether udiskie is stopped (state T) or not, once it is as asked or after 20 s.
  now() { grep -q '^State:[[:space:]]*T' "/proc/$(cat "$tmp/am/pid" 2>/dev/null)/status" 2>/dev/null && echo held || echo runs; }
  becomes() { local i; for ((i = 0; i < 200; i++)); do [[ -s $tmp/am/pid && $(now) == "$1" ]] && break; sleep 0.1; done; now; }
  hint() { echo "$1" >"$tmp/am/hint"; echo "/org/freedesktop/login1/session/_37: org.freedesktop.DBus.Properties.PropertiesChanged ('org.freedesktop.login1.Session', {'LockedHint': <true>}, @as [])" >>"$tmp/am/signals"; }
  a=$(becomes runs); hint yes; b=$(becomes held); hint no; c=$(becomes runs)
  hint yes; d=$(becomes held); : >"$tmp/am/end"; sleep 0.5; d+=" $(now)"; hint no
  rc=0; wait "$am" || rc=$?
  pkill -f "tail -n [+]1 -f $tmp/am/signals" || true
  pkill -s "$am" || true
  check test "$a $b $c $d $rc" = "runs held runs held held 5"
else
  echo "SKIP: $desc (no setsid)"
fi
desc="one program killed for memory does not end the session: the compositor's unit (uwsm's) goes on without it (OOMPolicy)"
check bash -c 'grep -qx "\[Service\]" "$1" && grep -qx "OOMPolicy=continue" "$1" && grep -q "bt-agent owed wayland-wm@ .*; do" "$2"' _ "$pk/systemd/wayland-wm@.service.d/10-grassfield.conf" "$pk/arch/PKGBUILD"
for unit in omarchy-crash-watch omarchy-migrate-notify omarchy-update-user-notify bt-agent owed; do
  desc="drop-in keeps Omarchy's $unit.service out of the Grassfield session only"
  d=$pk/systemd/$unit.service.d/10-grassfield.conf
  check bash -c 'grep -qx "ConditionEnvironment=!GRASSFIELD_SESSION=1" "$1" && grep -Eq "^  for unit in (.* )?$2( .*)?; do" "$3"' _ "$d" "$unit" "$pk/arch/PKGBUILD"
done
desc="every helper in packaging/bin and packaging/shims is executable and installed by one PKGBUILD line (regular files only)"
check bash -c 'for f in "$1"/bin/* "$1"/shims/*; do [[ -d $f || -x $f ]] || exit 1; done; grep -qF "find \"\$root/packaging/bin\" -maxdepth 1 -type f -exec install -m755 -t \"\$pkgdir/usr/lib/grassfield/\" {} +" "$1/arch/PKGBUILD" && grep -qF "find \"\$root/packaging/shims\" -maxdepth 1 -type f -exec install -m755 -t \"\$pkgdir/usr/lib/grassfield/omarchy-shims/\" {} +" "$1/arch/PKGBUILD"' _ "$pk"
desc="ADR-0035 D-3: session.lua puts the directory the PKGBUILD installs first in Hyprland's PATH (guard_path)"
check bash -c 'grep -qF "omarchy.guard_path(\"/usr/lib/grassfield/omarchy-shims\", \"/usr/lib/grassfield/session-bin\")" "$1/config/hypr/session.lua" && grep -qF "install -d \"\$pkgdir/usr/lib/grassfield/session-bin\"" "$2/arch/PKGBUILD"' _ "$root" "$pk"
desc="ADR-0035 D-3: the session-bin stand-ins are executable and installed to /usr/lib/grassfield/session-bin"
check bash -c 'for f in "$1"/session-bin/*; do [[ -f $f && -x $f ]] || exit 1; done; grep -qF "find \"\$root/packaging/session-bin\" -maxdepth 1 -type f -exec install -m755 -t \"\$pkgdir/usr/lib/grassfield/session-bin/\" {} +" "$1/arch/PKGBUILD"' _ "$pk"

desc="the install lines skip a directory in packaging/bin (an ignored __pycache__ must neither break nor enter the package)"
check bash -c 'w=$(mktemp -d) && mkdir -p "$w/packaging/bin/__pycache__" "$w/out" && printf "x\n" >"$w/packaging/bin/tool" && root=$w pkgdir=$w/pkg && mkdir -p "$pkgdir/usr/lib/grassfield" && eval "$(grep -F "find \"\$root/packaging/bin\" -maxdepth 1 -type f" "$1/arch/PKGBUILD")" && [[ -x $pkgdir/usr/lib/grassfield/tool && ! -e $pkgdir/usr/lib/grassfield/__pycache__ ]]; rc=$?; rm -rf "$w"; exit $rc' _ "$pk"
desc="the .install scriptlet runs the login check and is declared by the PKGBUILD"
check bash -c 'grep -q "grassfield-login-check" "$1/arch/grassfield-desktop.install" && grep -q "^  install=grassfield-desktop.install" "$1/arch/PKGBUILD"' _ "$pk"
if command -v vercmp >/dev/null; then
  up() { bash -c '. "$1"; post_upgrade "$2" "$3"' _ "$pk/arch/grassfield-desktop.install" "$1" "$2" 2>&1; }
  desc="the .install restart note is printed when upgrading from a version before the by-path shell (0.4.0-12 to 1.0.0rc1-1)"
  check grep -q "restart the shell once" <<<"$(up 1.0.0rc1-1 0.4.0-12)"
  desc="...and on every upgrade from the 0.4.0 series that started the shell by name (0.4.0-12 and older, whatever the new version)"
  check bash -c 'grep -q "restart the shell once" <<<"$1" && grep -q "restart the shell once" <<<"$2"' _ "$(up 0.4.0-13 0.4.0-12)" "$(up 0.4.0-13 0.3.9-1)"
  desc="...and not on later upgrades (1.0.0rc1-1 to 1.0.0rc1-2, 1.0.0 to 1.0.1) nor on a fresh upgrade call without an old version"
  check bash -c '! grep -q "restart the shell once" <<<"$1$2$3$4"' _ "$(up 1.0.0rc1-2 1.0.0rc1-1)" "$(up 0.4.0-14 0.4.0-13)" "$(up 1.0.1-1 1.0.0-1)" "$(up 1.0.1-1 "")"
  # ADR-0041 S2 (the opus review of 77a0ceb3, MINOR-1): the lock moved into grassfield-security; processes started before the
  # upgrade keep the earlier split until the next login.
  desc="the .install log-out note for the lock's own process is printed when upgrading from any build of 1.0.0rc7 or earlier (1.0.0rc7-1, 1.0.0rc7-4, 1.0.0rc6-2 to 1.0.0rc8-1; 1.0.0rc7-3 to 1.0.0-1)"
  check bash -c 'for o in "$@"; do grep -q "lock screen now runs in its own process" <<<"$o" || exit 1; done' _ "$(up 1.0.0rc8-1 1.0.0rc7-1)" "$(up 1.0.0rc8-1 1.0.0rc7-4)" "$(up 1.0.0rc8-1 1.0.0rc6-2)" "$(up 1.0.0-1 1.0.0rc7-3)"
  # ADR-0041 S3 (the opus review of S3, MINOR-3): the restart line restarts the UI alone first (its earlier polkit agent
  # leaves the session), then the bridge and the security process, never the three in one parallel transaction.
  desc="...its restart line: daemon-reload, then the UI alone, then grassfield-prompter and grassfield-security (the UI's earlier polkit agent gone before the security process's asks)"
  check bash -c 'grep -qF "(or: systemctl --user daemon-reload && systemctl --user restart grassfield-shell && systemctl --user restart grassfield-prompter grassfield-security)" <<<"$1" && ! grep -qE "restart [a-z -]*grassfield-security[a-z -]*grassfield-shell|restart grassfield-shell [a-z]" <<<"$1"' _ "$(up 1.0.0rc8-1 1.0.0rc7-1)"
  desc="...and not on later upgrades (1.0.0rc8-1 to 1.0.0rc8-2 or 1.0.0rc9-1, 1.0.0 to 1.0.1) nor without an old version"
  check bash -c '! grep -q "lock screen now runs in its own process" <<<"$1$2$3$4"' _ "$(up 1.0.0rc8-2 1.0.0rc8-1)" "$(up 1.0.0rc9-1 1.0.0rc8-1)" "$(up 1.0.1-1 1.0.0-1)" "$(up 1.0.0rc8-1 "")"
else
  echo "SKIP: vercmp not installed (the .install upgrade note)"
fi
desc="autostart runs the Omarchy post-boot hooks, the power profile and the lid reconcile (what Omarchy's autostart did)"
check bash -c 'grep -q "omarchy-hook post-boot" "$1" && grep -q "omarchy-powerprofiles-init" "$1" && grep -q "grassfield-lid reconcile" "$1"' _ "$auto"

# A user manager has no CAP_SETPCAP: it can drop a unit's capability bounding set only inside the user namespace that a
# mount, network or kernel protection makes it add (PrivateUsers=self). CapabilityBoundingSet= in a user unit without one
# fails every start at step CAPABILITIES (status 218): grassfield-prompter and grassfield-secrets-handover on rc1-16.
desc="every Grassfield user unit with CapabilityBoundingSet= also has an option that gives it a user namespace"
# The options are the list the prompter's unit must not have (above); a value of no, false or 0 gives no namespace.
check bash -c 'for f in "$1"/*.service; do grep -q "^CapabilityBoundingSet=" "$f" || continue
  grep -E "^(PrivateUsers|PrivateTmp|PrivateDevices|PrivateNetwork|NetworkNamespacePath|PrivateIPC|IPCNamespacePath|PrivateMounts|PrivatePIDs|MountAPIVFS|BindLogSockets|BindPaths|BindReadOnlyPaths|TemporaryFileSystem|RootDirectory|RootImage|ExtensionDirectories|ExtensionImages|ProtectSystem|ProtectHome|ProtectProc|ProcSubset|ProtectKernelTunables|ProtectKernelModules|ProtectKernelLogs|ProtectControlGroups|ProtectClock|ProtectHostname|ReadWritePaths|ReadOnlyPaths|InaccessiblePaths|ExecPaths|NoExecPaths)=" "$f" |
    grep -qvE "=(no|false|0|)$" || { echo "  $f" >&2; exit 1; }
done' _ "$pk/systemd"


# --- a helper that stopped for good says so (stability audit of 2026-12-30, ST-L09) --------------------------------------
# The five helper units ended silently at their start limit. Each names one small unit in OnFailure=; its program tells the
# person in plain words, only about a unit that is failed, and starts it again only at a click. Stubs only: the units'
# states are files ($hf/units/<unit>, none: active), notify-send answers $HF_ANSWER, at once or when $hf/release is there.
hf=$tmp/helper-failed
mkdir -p "$hf/bin" "$hf/lib" "$hf/units"
cp "$pk/bin/grassfield-helper-failed" "$hf/lib/"
printf '#!/bin/sh\n[ "${HF_GONE:-0}" = 1 ]\n' >"$hf/lib/session-gone"
cat >"$hf/bin/systemctl" <<'SH'
#!/bin/sh
echo "systemctl $*" >>"$HF_DIR/log"
for unit; do :; done
case "$*" in "--user show -p ActiveState --value "*) cat "$HF_DIR/units/$unit" 2>/dev/null || echo active ;; esac
SH
printf '#!/bin/sh\necho "busctl" >>"$HF_DIR/log"\n[ "${HF_SERVER:-1}" = 1 ]\n' >"$hf/bin/busctl"
cat >"$hf/bin/notify-send" <<'SH'
#!/bin/sh
line=notify-send; for a; do line="$line [$a]"; done  # (one write: several tell at once)
echo "$line" >>"$HF_DIR/log"
if [ "${HF_HOLD:-0}" = 1 ]; then n=0; while [ ! -e "$HF_DIR/release" ] && [ $n -lt 300 ]; do /usr/bin/sleep 0.05; n=$((n + 1)); done; fi
[ -z "${HF_ANSWER:-}" ] || echo "$HF_ANSWER"
SH
printf '#!/bin/sh\necho "sleep $*" >>"$HF_DIR/log"\nexec /usr/bin/sleep 0.05\n' >"$hf/bin/sleep"
chmod +x "$hf"/bin/* "$hf"/lib/*
helper_failed() { # <failed units, a space between> [VAR=value...]: what it ran in $hf/log, its journal lines in $hf/err
  rm -f "$hf"/units/* "$hf/release"; : >"$hf/log"
  local u; for u in $1; do echo failed >"$hf/units/$u.service"; done
  shift
  env PATH="$hf/bin:$PATH" HF_DIR="$hf" "$@" timeout 60 bash "$hf/lib/grassfield-helper-failed" 2>"$hf/err"
}
started() { grep -E "^systemctl --user (start|restart|reset-failed|stop|kill)" "$hf/log" | tr "\n" "|"; }
desc="a helper stopped for good: one notification in plain words, and nothing is started while the person has not clicked"
helper_failed grassfield-automount
check bash -c '[[ $(grep -c "^notify-send" "$1") == 1 && -z $2 ]] && grep -qF "[-A] [default=Start Again] [--] [A part of Grassfield stopped working] [USB drives and cards no longer open when you connect them. Click to start it again.]" "$1"' _ "$hf/log" "$(started)"
desc="a helper stopped for good: a click clears the failed state and starts that unit again, and no other"
helper_failed grassfield-battery-watch HF_ANSWER=default
check bash -c 'grep -qF "[You are no longer warned when the battery is low. Click to start it again.]" "$1" && [[ $2 == "systemctl --user reset-failed grassfield-battery-watch.service|systemctl --user start --no-block grassfield-battery-watch.service|" ]]' _ "$hf/log" "$(started)"
desc="a helper stopped for good: each of the five has its own sentence, in French too, and all five are told when all five stopped"
helper_failed "grassfield-automount grassfield-battery-watch grassfield-crash-watch grassfield-file-manager grassfield-portal-settings" GRASSFIELD_LANG=fr
check bash -c '[[ $(grep "^notify-send" "$1" | sort -u | wc -l) == 5 && $(grep -c "^notify-send.*Une partie de Grassfield a cessé de fonctionner.*Cliquez pour la relancer" "$1") == 5 ]] && ! grep -q "stopped working\|Click to" "$1"' _ "$hf/log"
desc="a failure systemd restarts from (no unit is failed) tells nothing"
helper_failed "" && echo activating >"$hf/units/grassfield-crash-watch.service" && : >"$hf/log" && env PATH="$hf/bin:$PATH" HF_DIR="$hf" bash "$hf/lib/grassfield-helper-failed" 2>"$hf/err"
check bash -c '! grep -q "^notify-send\|^busctl" "$1"' _ "$hf/log"
desc="a session that is ending tells nothing"
helper_failed grassfield-crash-watch HF_GONE=1
check bash -c '[[ ! -s $1 ]]' _ "$hf/log"
desc="it asks about its five units and no other, and never starts, stops or kills one by itself (other failed units of the session are not its business)"
helper_failed "grassfield-shell grassfield-security grassfield-menu-bridge grassfield-file-manager"
check bash -c '[[ $(grep -c "^notify-send" "$1") == 1 && -z $2 ]] && ! grep "^systemctl" "$1" | grep -vqE "^systemctl --user show -p ActiveState --value grassfield-(automount|battery-watch|crash-watch|file-manager|portal-settings)\.service$"' _ "$hf/log" "$(started)"
desc="a second helper that stops while the first notification waits for its click is told about too (the unit is active then: OnFailure= starts nothing)"
(for _ in $(seq 1 200); do grep -q "^sleep 10" "$hf/log" 2>/dev/null && break; sleep 0.05; done; echo failed >"$hf/units/grassfield-portal-settings.service"
  for _ in $(seq 1 200); do [[ $(grep -c "^notify-send" "$hf/log") -ge 2 ]] && break; sleep 0.05; done; : >"$hf/release") &
helper_failed grassfield-automount HF_HOLD=1 HF_ANSWER=default; wait
check bash -c '[[ $(grep -c "^notify-send" "$1") == 2 ]] && grep -q "Some apps no longer follow the appearance you chose" "$1" && grep -q "start --no-block grassfield-automount.service" "$1" && grep -q "start --no-block grassfield-portal-settings.service" "$1"' _ "$hf/log"
desc="without a notification server nothing is sent (no other daemon is started by D-Bus), the journal says how to start the unit, and the wait is bounded"
helper_failed grassfield-file-manager HF_SERVER=0
check bash -c '! grep -q "^notify-send" "$1" && [[ $(grep -c "^busctl" "$1") == 60 ]] && grep -q "no notification server" "$2"' _ "$hf/log" "$hf/err"
desc="each helper unit names the unit in OnFailure=, and no other unit does; it runs the program in the Grassfield session only, sandboxed, started by nothing else; the package installs both"
check bash -c 'for u in automount battery-watch crash-watch file-manager portal-settings; do grep -qx "OnFailure=grassfield-helper-failed.service" "$1/systemd/grassfield-$u.service" && grep -q "^StartLimitBurst=" "$1/systemd/grassfield-$u.service" || exit 1; done
  t="$1/systemd/grassfield-helper-failed.service"; [[ $(grep -l "grassfield-helper-failed" "$1"/systemd/*.service | grep -vc "grassfield-helper-failed.service$") == 5 ]] &&
  grep -qx "ExecStart=/usr/lib/grassfield/grassfield-helper-failed" "$t" && grep -qx "ConditionEnvironment=GRASSFIELD_SESSION=1" "$t" && grep -qx "NoNewPrivileges=yes" "$t" && grep -qx "ProtectHome=read-only" "$t" &&
  ! grep -q "^\[Install\]\|^Restart=\|^OnFailure=" "$t" && ! grep -q "helper-failed" "$2" && grep -Eq "^  for unit in (.* )?helper-failed( .*)?; do" "$1/arch/PKGBUILD" && [[ -x $1/bin/grassfield-helper-failed ]]' _ "$pk" "$root/config/hypr/grassfield/autostart.lua"

exit $fail
