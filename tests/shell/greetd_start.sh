#!/usr/bin/env bash
# ADR-0071: greetd's start on Omarchy 4.6 (packaging/greetd/grassfield-greetd-start, its drop-in, the greeter launcher).
# The derived configuration against Omarchy's own (tests/fixtures/greetd/omarchy-*.toml: what omarchy-system-login of
# Omarchy v4.6.0 writes, autologin on and off, before its PAM service exists, after --reset), every fail-safe path to
# Omarchy's unchanged configuration, and the crash fallback. Runs as the user against a fixture root: no greetd, no root.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/greetd.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }
pk=$root/packaging/greetd
fxd=$root/tests/fixtures/greetd
start=$pk/grassfield-greetd-start
derive() { sh "$start" derive "$1"; }
# The scripts' test hooks act only in a development process that is not root (ADR-0019); the owner's terminal says
# GRASSFIELD_SESSION=1.
export GRASSFIELD_DEV=1
unset GRASSFIELD_SESSION

# ---- derive: the two commands swapped, every other line as it is ----------------------------------------------------
expect_swapped() { # <fixture>: the derived file is the fixture with the two commands replaced, plus a two-line header
  local want got all
  want=$(sed -e 's|^command = "/usr/share/omarchy/default/splash/greeter|command = "/usr/lib/grassfield/greetd/greeter|' \
    -e 's|^command = "/usr/share/omarchy/default/splash/login-session"$|command = "/usr/lib/grassfield/greetd/login-session"|' "$1")
  all=$(derive "$1") # read once: a pipe closed early by head would fail the whole line (pipefail) when the computer is busy
  got=$(tail -n +3 <<<"$all")
  [[ $got == "$want" && $(head -n 2 <<<"$all") == *"# Written by grassfield-greetd-start"* ]]
}
for f in omarchy-autologin omarchy-no-autologin omarchy-no-general omarchy-reset; do
  desc="derive $f: only the greeter and autologin commands change (vt, text_mode, service, users kept)"
  check expect_swapped "$fxd/$f.toml"
done
desc="derive autologin: the greeter keeps Omarchy's user argument, the autologin user and PAM service are Omarchy's"
out=$(derive "$fxd/omarchy-autologin.toml")
check bash -c 'grep -qx "command = \"/usr/lib/grassfield/greetd/greeter alice\"" <<<"$1" && grep -qx "user = \"alice\"" <<<"$1" &&
  grep -qx "service = \"omarchy-login\"" <<<"$1" && grep -qx "vt = 1" <<<"$1" && grep -qx "text_mode = false" <<<"$1" &&
  [[ $(grep -c "^command" <<<"$1") == 2 ]] && ! grep -q omarchy/default/splash <<<"$1"' _ "$out"
desc="derive no-autologin: no [initial_session] appears"
check bash -c '! derive_out=$(sh "$1" derive "$2") || ! grep -q "initial_session" <<<"$derive_out"' _ "$start" "$fxd/omarchy-no-autologin.toml"
desc="derive reset (no user named): the greeter runs with no argument, as Omarchy's"
check bash -c 'sh "$1" derive "$2" | grep -qx "command = \"/usr/lib/grassfield/greetd/greeter\""' _ "$start" "$fxd/omarchy-reset.toml"

refused() { # <file>: derive fails and prints nothing on stdout
  local o rc=0
  o=$(sh "$start" derive "$1" 2>/dev/null) || rc=$?
  [[ $rc != 0 && -z $o ]]
}
mk() { printf '%b' "$2" >"$tmp/$1.toml"; echo "$tmp/$1.toml"; }
base='[terminal]\nvt = 1\n\n[default_session]\ncommand = "/usr/share/omarchy/default/splash/greeter alice"\nuser = "greeter"\n'
desc="refused: a missing file"
check refused "$tmp/none.toml"
desc="refused: an empty file"
check refused "$(mk empty '')"
desc="refused: a corrupt file (no [default_session])"
check refused "$(mk corrupt '\x00\x01garbage\n[terminal\nvt = \n')"
desc="refused: another greeter (not Omarchy's: tuigreet)"
check refused "$(mk tuigreet '[terminal]\nvt = 1\n[default_session]\ncommand = "tuigreet --cmd sway"\nuser = "greeter"\n')"
desc="refused: Omarchy's greeter path followed by a shell word (only a user name may follow)"
check refused "$(mk inject '[terminal]\nvt = 1\n[default_session]\ncommand = "/usr/share/omarchy/default/splash/greeter alice; reboot"\nuser = "greeter"\n')"
desc="refused: an autologin command that is not Omarchy's login-session"
check refused "$(mk autoother "$base"'\n[initial_session]\ncommand = "sway"\nuser = "alice"\n')"
desc="refused: two commands in [default_session], a second [default_session], an unknown section, a command elsewhere"
check refused "$(mk twocmd "$base"'command = "/usr/share/omarchy/default/splash/greeter bob"\n')"
check refused "$(mk twosec "$base$base")"
check refused "$(mk unknown "$base"'\n[extra]\nkey = 1\n')"
check refused "$(mk elsewhere '[terminal]\nvt = 1\ncommand = "x"\n[default_session]\ncommand = "/usr/share/omarchy/default/splash/greeter"\n')"
# The review's cases (R12, 2026-12-09): only what omarchy-system-login writes passes the allowlist.
for f in "$fxd"/bad-*.toml; do
  desc="refused (allowlist): ${f##*/}"
  check refused "$f"
done
desc="refused: no vt, or an [initial_session] without its command"
check refused "$(mk novt '[terminal]\n[default_session]\ncommand = "/usr/share/omarchy/default/splash/greeter"\n')"
check refused "$(mk nocmd "$base"'\n[initial_session]\nuser = "alice"\n')"

# ---- start: a fixture root, stub binaries, the dry run prints the greetd command ------------------------------------
fx=$tmp/root
bin=$tmp/bin
real_hypr=$(command -v Hyprland || echo /nonexistent/Hyprland)
# A greetd that only says it ran (for the runs where the dry-run hook must be ignored).
mkdir -p "$tmp/stubgreetd"; printf '#!/bin/sh\necho "stub greetd $*"\n' >"$tmp/stubgreetd/greetd"; chmod +x "$tmp/stubgreetd/greetd"
setup() {
  rm -rf "$fx"
  mkdir -p "$fx/etc/greetd" "$fx/usr/lib/grassfield/greetd" "$fx/usr/share/grassfield/greeter/ui" "$fx/run" "$bin"
  cp "$fxd/omarchy-autologin.toml" "$fx/etc/greetd/config.toml"
  for s in greeter login-session; do cp "$pk/$s" "$fx/usr/lib/grassfield/greetd/"; done
  cp "$root/packaging/bin/grassfield-login" "$fx/usr/lib/grassfield/"
  cp "$pk/greeter.lua" "$fx/usr/share/grassfield/greeter/"
  : >"$fx/usr/share/grassfield/greeter/ui/shell.qml"
  for c in quickshell greetd; do printf '#!/bin/sh\nexit 0\n' >"$bin/$c"; chmod +x "$bin/$c"; done
  # Hyprland: its --verify-config is the real one when Hyprland is installed (the greeter config check), else "config ok".
  printf '#!/bin/sh\nif [ "$1" = --verify-config ] && [ -x %s ]; then exec %s "$@"; fi\necho "config ok"\n' "$real_hypr" "$real_hypr" >"$bin/Hyprland"
  chmod +x "$bin/Hyprland"
}
run_start() { GRASSFIELD_GREETD_ROOT=$fx GRASSFIELD_GREETD_DRY_RUN=1 GRASSFIELD_GREETD_UPTIME=${up:-100} PATH="$bin:$PATH" sh "$start" 2>"$tmp/err"; }
up=100
setup
sum=$(sha256sum "$fx/etc/greetd/config.toml")
desc="start: greetd runs with --config on the derived file, which equals derive's output; Omarchy's file is untouched"
out=$(run_start)
check bash -c '[[ $1 == "greetd --config $2/run/grassfield-greetd/config.toml" ]] && cmp -s <(sh "$3" derive "$2/etc/greetd/config.toml") "$2/run/grassfield-greetd/config.toml" && [[ $(sha256sum "$2/etc/greetd/config.toml") == "$4" ]]' _ "$out" "$fx" "$start" "$sum"
desc="start: the journal line says the login screen is Grassfield's"
check grep -q "the login screen is Grassfield's" "$tmp/err"
desc="start: greetd.conf wins over config.toml, as greetd reads them"
cp "$fxd/omarchy-no-autologin.toml" "$fx/etc/greetd/greetd.conf"
up=1000 run_start >/dev/null
check bash -c '! grep -q initial_session "$1/run/grassfield-greetd/config.toml"' _ "$fx"
rm "$fx/etc/greetd/greetd.conf"

omarchy_start() { # <why pattern>: greetd runs with no argument (Omarchy's configuration) and the journal says why
  local o
  o=$(run_start) && [[ $o == "greetd " ]] && grep -q "$1" "$tmp/err" && grep -q "greetd runs Omarchy's login screen" "$tmp/err"
}
for f in /usr/lib/grassfield/greetd/greeter /usr/lib/grassfield/greetd/login-session /usr/lib/grassfield/grassfield-login \
  /usr/share/grassfield/greeter/greeter.lua /usr/share/grassfield/greeter/ui/shell.qml; do
  setup; rm "$fx$f"
  desc="fail safe: $f missing: Omarchy's configuration"
  check omarchy_start "$f is missing"
done
setup; rm "$bin/quickshell"
desc="fail safe: quickshell not installed: Omarchy's configuration"
# A PATH with only the tools the script uses (the host's quickshell must not be found).
mkdir -p "$tmp/minbin"
for c in sh awk cut mkdir chmod tail mv rm head cat id; do ln -sf "$(command -v "$c")" "$tmp/minbin/$c"; done
ln -sf "$bin/Hyprland" "$tmp/minbin/Hyprland"; ln -sf "$bin/greetd" "$tmp/minbin/greetd"
check bash -c 'o=$(GRASSFIELD_GREETD_ROOT=$1 GRASSFIELD_GREETD_DRY_RUN=1 PATH=$2 "$2/sh" "$3" 2>"$4"); [[ $o == "greetd " ]] && grep -q "quickshell is not installed" "$4"' _ "$fx" "$tmp/minbin" "$start" "$tmp/err"
setup; printf '[terminal]\nvt = 1\n[default_session]\ncommand = "tuigreet"\n' >"$fx/etc/greetd/config.toml"
desc="fail safe: a configuration Omarchy did not write: unchanged, and the reason is in the journal"
check omarchy_start "cannot be taken over (the login screen is not Omarchy's greeter)"
setup; rm "$fx/etc/greetd/config.toml"
desc="fail safe: no configuration at all: greetd as it would start"
check omarchy_start "cannot be taken over"
setup; ln -s "$tmp/elsewhere" "$fx/run/grassfield-greetd"
desc="fail safe: the run directory is a link: Omarchy's, nothing written through it"
check bash -c 'o=$(GRASSFIELD_GREETD_ROOT=$1 GRASSFIELD_GREETD_DRY_RUN=1 PATH="$2:$PATH" sh "$3" 2>/dev/null); [[ $o == "greetd " ]] && [[ ! -e $4/elsewhere ]]' _ "$fx" "$bin" "$start" "$tmp"

# ---- a greeter config that fails at its top level is never started (R12 review, round 2: Hyprland's emergency binds) ----
if [[ -x $real_hypr ]]; then
  for f in "$fxd"/broken-greeter-*.lua; do
    setup; cp "$f" "$fx/usr/share/grassfield/greeter/greeter.lua"
    desc="emergency config: ${f##*/} fails --verify-config: Omarchy's login screen, and the journal says why"
    check omarchy_start "greeter.lua does not load on this Hyprland"
  done
  setup
  desc="emergency config: the shipped greeter.lua passes --verify-config: Grassfield's login screen"
  check bash -c '[[ $(GRASSFIELD_GREETD_ROOT=$1 GRASSFIELD_GREETD_DRY_RUN=1 GRASSFIELD_GREETD_UPTIME=7000 PATH="$2:$PATH" sh "$3" 2>/dev/null) == "greetd --config "* ]]' _ "$fx" "$bin" "$start"
  desc="emergency config: the check leaves no runtime directory behind"
  check test ! -e "$fx/run/grassfield-greetd/verify"
else
  echo "SKIP: Hyprland is not installed (the greeter config check is not exercised)"
fi
desc="emergency config: as root the check runs as greeter with no new privileges and no capabilities (--verify-config runs top-level code)"
check bash -c 'l=$(grep -A2 "setpriv --reuid=greeter" "$1" | tr -d "\\\\\n"); for f in --regid=\"\$vgid\" --clear-groups --no-new-privs --inh-caps=-all --bounding-set=-all "env -i"; do [[ $l == *"$f"* ]] || { echo "missing $f"; exit 1; }; done; grep -q "timeout -k 5 30 setpriv" "$1"' _ "$start"
desc="emergency config: greeter.lua's first statement is a bind (an error further down keeps a bind registered)"
check bash -c '[[ $(grep -v "^ *--" "$1" | grep -v "^ *$" | head -n 1) == "hl.bind(\"SUPER + CTRL + ALT + SHIFT + F24\", hl.dsp.exec_cmd(\"true\"))" ]]' _ "$pk/greeter.lua"

# ---- the test hooks never act outside a development process -------------------------------------------------------------
desc="hooks: without GRASSFIELD_DEV=1 the root prefix and the dry run are ignored (greetd starts as on the machine: Omarchy's)"
setup
check bash -c 'o=$(env -u GRASSFIELD_DEV GRASSFIELD_GREETD_ROOT=$1 GRASSFIELD_GREETD_DRY_RUN=1 PATH="$2:$PATH" sh "$3" 2>&1); [[ $o == *"/usr/lib/grassfield/greetd/greeter is missing"* && ! -e $1/run/grassfield-greetd ]]' _ "$fx" "$tmp/stubgreetd" "$start"
desc="hooks: in the Grassfield session (GRASSFIELD_SESSION=1) they are ignored too"
check bash -c 'o=$(GRASSFIELD_SESSION=1 GRASSFIELD_GREETD_ROOT=$1 GRASSFIELD_GREETD_DRY_RUN=1 PATH="$2:$PATH" sh "$3" 2>&1); [[ $o == *"/usr/lib/grassfield/greetd/greeter is missing"* && ! -e $1/run/grassfield-greetd ]]' _ "$fx" "$tmp/stubgreetd" "$start"

# ---- the crash fallback: greetd started again and again with Grassfield's login screen --------------------------------
setup
desc="crash fallback: two starts within 300 s are Grassfield's; the third is Omarchy's and marks the boot"
o1=$(up=100 run_start); o2=$(up=110 run_start); o3=$(up=120 run_start)
check bash -c '[[ $1 == greetd\ --config* && $2 == greetd\ --config* && $3 == "greetd " && -e $4/run/grassfield-greetd/fallback ]]' _ "$o1" "$o2" "$o3" "$fx"
desc="crash fallback: later starts in the same boot stay Omarchy's, and say why"
check omarchy_start "did not come up earlier in this boot"
setup
desc="crash fallback: starts spread over more than 300 s (a restart after sleep, a logout) stay Grassfield's"
o1=$(up=100 run_start); o2=$(up=500 run_start); o3=$(up=900 run_start)
check bash -c '[[ $1 == greetd\ --config* && $2 == greetd\ --config* && $3 == greetd\ --config* && ! -e $4/run/grassfield-greetd/fallback ]]' _ "$o1" "$o2" "$o3" "$fx"
desc="crash fallback: the record keeps at most five starts"
for u in 1000 1400 1800 2200 2600 3000; do up=$u run_start >/dev/null; done
check bash -c '[[ $(wc -l <"$1/run/grassfield-greetd/starts") -le 5 ]]' _ "$fx"
desc="crash fallback: a refused configuration is not counted as a Grassfield start"
setup; printf '[terminal]\nvt = 1\n' >"$fx/etc/greetd/config.toml"
up=100 run_start >/dev/null; up=101 run_start >/dev/null; up=102 run_start >/dev/null
check bash -c '[[ ! -e $1/run/grassfield-greetd/starts && ! -e $1/run/grassfield-greetd/fallback ]]' _ "$fx"

# ---- the drop-in ------------------------------------------------------------------------------------------------------
dropin=$pk/zz-grassfield.conf
desc="drop-in: resets ExecStart, then starts the script when executable, else greetd as greetd.service does"
check bash -c 'mapfile -t e < <(grep "^ExecStart=" "$1"); [[ ${#e[@]} == 2 && ${e[0]} == "ExecStart=" && ${e[1]} == *"[ -x /usr/lib/grassfield/greetd/grassfield-greetd-start ]"*"exec /usr/lib/grassfield/greetd/grassfield-greetd-start; fi; exec greetd'"'"'" ]]' _ "$dropin"
desc="drop-in: sorts after Omarchy 4.6's greetd drop-ins (10-omarchy-wait-drm.conf, 20-omarchy-shutdown-splash.conf)"
check bash -c '[[ $(printf "%s\n" 10-omarchy-wait-drm.conf 20-omarchy-shutdown-splash.conf zz-grassfield.conf | LC_ALL=C sort | tail -n 1) == zz-grassfield.conf ]]'
desc="drop-in: the guard's shell line falls back to greetd when the script is missing (run with stubs)"
cmdline=$(sed -n "s/^ExecStart=\/bin\/sh -c '\(.*\)'\$/\1/p" "$dropin")
mkdir -p "$tmp/gbin"; printf '#!/bin/sh\necho stock-greetd "$@"\n' >"$tmp/gbin/greetd"; chmod +x "$tmp/gbin/greetd"
check bash -c '[[ $(PATH="$1:$PATH" sh -c "${2//\/usr\/lib\/grassfield/$3}") == "stock-greetd" ]]' _ "$tmp/gbin" "$cmdline" "$tmp/missing"
desc="drop-in: only [Service] ExecStart lines (no other greetd behaviour changes: restart policy, ordering stay greetd's and Omarchy's)"
check bash -c '[[ $(grep -v "^#" "$1" | grep -v "^$" | grep -vc "^\[Service\]$\|^ExecStart=") == 0 ]]' _ "$dropin"
if command -v systemd-analyze >/dev/null 2>&1; then
  desc="drop-in: systemd parses greetd.service with it (systemd-analyze verify on a stand-in unit)"
  mkdir -p "$tmp/units/greetd.service.d"
  printf '[Unit]\nDescription=greetd stand-in\n[Service]\nType=simple\nExecStart=/usr/bin/true\nRestart=always\n' >"$tmp/units/greetd.service"
  cp "$dropin" "$tmp/units/greetd.service.d/"
  rc=0; SYSTEMD_UNIT_PATH=$tmp/units: systemd-analyze verify --man=no --generators=no "$tmp/units/greetd.service" >"$tmp/verify.out" 2>&1 || rc=$?
  if grep -q 'Failed to setup working directory' "$tmp/verify.out"; then
    echo "SKIP: $desc (systemd-analyze cannot run in this sandbox)"
  else
    check bash -c '[[ $1 == 0 ]] && ! grep -q zz-grassfield "$2" || { cat "$2"; false; }' _ "$rc" "$tmp/verify.out"
  fi
else
  echo "SKIP: systemd-analyze is not installed"
fi

# ---- the greeter launcher -----------------------------------------------------------------------------------------------
g=$tmp/groot
mkdir -p "$g/etc" "$g/usr/share/omarchy/default/splash"
me=$(id -un)
greeter() { env -u LANG GRASSFIELD_GREETER_ROOT=$g GRASSFIELD_GREETER_DRY_RUN=1 XDG_RUNTIME_DIR=$tmp/rt bash "$pk/greeter" "$@"; }
printf 'KEYMAP=fr\nXKBLAYOUT="fr"\nXKBVARIANT=""\n' >"$g/etc/vconsole.conf"
printf 'LANG=fr_FR.UTF-8\n' >"$g/etc/locale.conf"
desc="greeter: the named user, vconsole.conf's layouts, locale.conf's LANG, Hyprland with Grassfield's greeter config"
out=$(greeter "$me")
check bash -c 'grep -qx "GRASSFIELD_GREETER_USER=$2" <<<"$1" && grep -qx "GRASSFIELD_GREETER_XKBLAYOUT=fr" <<<"$1" && grep -qx "LANG=fr_FR.UTF-8" <<<"$1" &&
  [[ $(tail -n 1 <<<"$1") == "Hyprland --config /usr/share/grassfield/greeter/greeter.lua" ]]' _ "$out" "$me"
desc="greeter: the boot splash's frame is adopted only while Omarchy's splash hold says so"
o1=$(greeter "$me"); mkdir -p "$g/run/omarchy-splash-hold"; : >"$g/run/omarchy-splash-hold/adopt"; o2=$(greeter "$me"); rm -r "$g/run"
check bash -c '! grep -q AQ_SPLASH_ADOPT <<<"$1" && grep -qx "AQ_SPLASH_ADOPT=1" <<<"$2"' _ "$o1" "$o2"
desc="the login screen and the session give a slow picture one second before Qt takes the window for hidden (it redraws for ever otherwise)"
check bash -c 'grep -qx "QT_WAYLAND_FRAME_CALLBACK_TIMEOUT=1000" <<<"$1" && [[ $(env -i PATH="$PATH" sh -c ". \"\$1\"; printf %s \"\$QT_WAYLAND_FRAME_CALLBACK_TIMEOUT\"" _ "$2") == 1000 ]]' _ "$o1" "$root/packaging/uwsm/env-grassfield"
desc="the login screen draws its text in grey, as the session does (VQ-045: orange and blue edges on every letter)"
check bash -c 'want=$(env -i PATH="$PATH" sh -c ". \"\$1\"; printf %s \"\$QSG_DISTANCEFIELD_ANTIALIASING\"" _ "$2"); [[ $want == gray ]] && grep -qx "QSG_DISTANCEFIELD_ANTIALIASING=$want" <<<"$1"' _ "$o1" "$root/packaging/uwsm/env-grassfield"
desc="a value the person has set for it is kept in the session"
check bash -c '[[ $(env -i PATH="$PATH" QT_WAYLAND_FRAME_CALLBACK_TIMEOUT=200 sh -c ". \"\$1\"; printf %s \"\$QT_WAYLAND_FRAME_CALLBACK_TIMEOUT\"" _ "$1") == 200 ]]' _ "$root/packaging/uwsm/env-grassfield"
desc="greeter: Omarchy's layout helper, when present, orders the layouts (a Latin one first)"
printf '#!/bin/sh\necho XKBLAYOUT=us,ru\necho XKBVARIANT=,phonetic\n' >"$g/usr/share/omarchy/default/splash/layouts"; chmod +x "$g/usr/share/omarchy/default/splash/layouts"
out=$(greeter "$me")
check bash -c 'grep -qx "GRASSFIELD_GREETER_XKBLAYOUT=us,ru" <<<"$1" && grep -qx "GRASSFIELD_GREETER_XKBVARIANT=,phonetic" <<<"$1"' _ "$out"
# A1-01: Omarchy keeps the system's locale in English and each person's language in files of their own; the login screen asks
# AccountsService, where grassfield-login-language writes it. busctl is a stand-in.
mkdir -p "$tmp/acc" "$g/usr/share/X11/xkb/rules" "$g/usr/share/grassfield/shell/platform"
cat >"$tmp/acc/busctl" <<'SH'
#!/bin/sh
echo "$*" >>"$ACC_LOG"
[ -n "$ACC_LANG" ] || exit 1
case "$*" in *FindUserByName*) echo 'o "/org/freedesktop/Accounts/User1000"' ;; *Language) printf 's "%s"\n' "$ACC_LANG" ;; esac
SH
chmod +x "$tmp/acc/busctl"
printf '! model\n  pc105   Generic\n\n! layout\n  us              English (US)\n  fr              French\n\n! variant\n  oss             fr: French (alt.)\n' >"$g/usr/share/X11/xkb/rules/evdev.lst"
printf 'import sys\nfor n in sys.argv[2:]: print({"French": "Français", "French (alt.)": "Français (variante)", "English (US)": "Anglais (US)"}.get(n, n) if sys.argv[1] == "fr_FR" else n)\n' >"$g/usr/share/grassfield/shell/platform/layout-names.py"
printf '#!/bin/sh\necho XKBLAYOUT=fr,us\necho XKBVARIANT=oss,\n' >"$g/usr/share/omarchy/default/splash/layouts"
export ACC_LOG=$tmp/acc/log
lgreeter() { : >"$ACC_LOG"; ACC_LANG="$1" PATH="$tmp/acc:$PATH" LANG=en_US.UTF-8 bash -c 'GRASSFIELD_GREETER_ROOT=$1 GRASSFIELD_GREETER_DRY_RUN=1 XDG_RUNTIME_DIR=$2 bash "$3" "$4"' _ "$g" "$tmp/rt" "$pk/greeter" "$me"; }
desc="greeter: the account's own language wins over the system's locale, and names the keyboard layouts"
out=$(lgreeter fr_FR.UTF-8)
check bash -c 'grep -qx "LANG=fr_FR.UTF-8" <<<"$1" && grep -q "^GRASSFIELD_GREETER_LANGUAGES=.*$2:fr_FR" <<<"$1" && grep -q "^GRASSFIELD_GREETER_XKBNAMES=fr_FR|Français (variante)|Anglais (US)" <<<"$1"' _ "$out" "$me"
desc="greeter: no answer from AccountsService: the system's locale, asked once, never waited for again"
out=$(lgreeter "")
check bash -c 'grep -qx "LANG=en_US.UTF-8" <<<"$1" && grep -qx "GRASSFIELD_GREETER_LANGUAGES=" <<<"$1" && [[ $(wc -l <"$2") == 1 ]]' _ "$out" "$ACC_LOG"
desc="greeter: a language that is not a locale name reaches nothing"
out=$(lgreeter 'fr_FR";reboot;"')
check bash -c 'grep -qx "LANG=en_US.UTF-8" <<<"$1" && grep -qx "GRASSFIELD_GREETER_LANGUAGES=" <<<"$1"' _ "$out"
desc="grassfield-login-language: the language of Omarchy's file, else the session's, written once; the file is read, never run"
ll() { : >"$ACC_LOG"; env -u XDG_CONFIG_HOME HOME="$tmp/llhome" ACC_LANG="$1" LANG="$2" PATH="$tmp/acc:$PATH" bash "$root/packaging/bin/grassfield-login-language" >/dev/null 2>&1; { grep -o 'SetLanguage s .*' "$ACC_LOG" || true; } | tail -n 1; }
mkdir -p "$tmp/llhome/.config/uwsm/env.d"
f=$tmp/llhome/.config/uwsm/env.d/50-omarchy-language
a=$(ll en_US.UTF-8 de_DE.UTF-8); printf '# The session language\nexport LANG=fr_FR.UTF-8\ntouch %s/ran\n' "$tmp" >"$f"; b=$(ll en_US.UTF-8 de_DE.UTF-8); c=$(ll fr_FR.UTF-8 de_DE.UTF-8)
printf 'export LANG="$(touch %s/ran)"\n' "$tmp" >"$f"; d=$(ll en_US.UTF-8 C.UTF-8)
check bash -c '[[ "$1|$2|$3|$4" == "SetLanguage s de_DE.UTF-8|SetLanguage s fr_FR.UTF-8||" && ! -e $5/ran ]]' _ "$a" "$b" "$c" "$d" "$tmp"
desc="greeter: a layout value that is not an XKB name never reaches Hyprland or the UI"
printf '#!/bin/sh\necho "XKBLAYOUT=us\\";os.execute(\\"x\\")--"\n' >"$g/usr/share/omarchy/default/splash/layouts"
out=$(greeter "$me")
check bash -c 'grep -qx "GRASSFIELD_GREETER_XKBLAYOUT=" <<<"$1"' _ "$out"
desc="greeter: without GRASSFIELD_DEV=1 the fixture root and the dry run are ignored (it would start Hyprland: a stub here)"
mkdir -p "$tmp/hbin"; printf '#!/bin/sh\nif [ "$1" = --verify-config ]; then echo asked >>"%s/judged"; [ -e "%s/refuse" ] && exit 1; echo "config ok"; exit 0; fi\necho "stub Hyprland $*"\n' "$tmp" "$tmp" >"$tmp/hbin/Hyprland"; mkdir -p "$tmp/rt"; printf '#!/bin/sh\nshift; exec "$@"\n' >"$tmp/hbin/systemd-cat"; chmod +x "$tmp/hbin/Hyprland" "$tmp/hbin/systemd-cat"
check bash -c '[[ $(env -u GRASSFIELD_DEV GRASSFIELD_GREETER_ROOT=$1 GRASSFIELD_GREETER_DRY_RUN=1 XDG_RUNTIME_DIR=$2/rt PATH="$3:$PATH" bash "$4" "$5") == "stub Hyprland --config /usr/share/grassfield/greeter/greeter.lua" ]]' _ "$g" "$tmp" "$tmp/hbin" "$pk/greeter" "$me"
desc="greeter: Hyprland is asked first whether it loads the configuration (not judged on this computer yet); refused, no login screen starts"
check bash -c '[[ -s $1/judged ]] && : >"$1/refuse" && ! o=$(env -u GRASSFIELD_DEV XDG_RUNTIME_DIR=$1/rt PATH="$2:$PATH" bash "$3" "$4" 2>/dev/null) && [[ -z $o ]] && [[ -z $(ls "$1/rt") ]]' _ "$tmp" "$tmp/hbin" "$pk/greeter" "$me"
desc="greeter: judged already, it is not asked again until Hyprland, the configuration or a package changes"
mkdir -p "$g/run/grassfield-greetd" "$g/usr/share/grassfield/greeter" "$g/var/lib/pacman/local"; cp "$pk/greeter.lua" "$g/usr/share/grassfield/greeter/"; rm -f "$tmp/refuse"
hg() { : >"$tmp/judged"; GRASSFIELD_GREETER_ROOT=$g XDG_RUNTIME_DIR=$tmp/rt PATH="$tmp/hbin:$PATH" bash "$pk/greeter" "$me" >/dev/null 2>&1; wc -l <"$tmp/judged"; }
a=$(hg); GRASSFIELD_GREETD_ROOT=$g PATH="$tmp/hbin:$PATH" sh "$start" verify || a=refused; b=$(hg); touch -d '2001-01-01' "$g/var/lib/pacman/local"; c=$(hg)
check test "$a $b $c" = "1 0 1"
desc="verify: a configuration Hyprland does not load is refused, and nothing says that it was judged"
: >"$tmp/refuse"; rc=0; GRASSFIELD_GREETD_ROOT=$g PATH="$tmp/hbin:$PATH" sh "$start" verify || rc=$?; rm "$tmp/refuse"
check test "$rc $([[ -e $g/run/grassfield-greetd/verified ]] && echo judged)" = "1 "
desc="greeter: a user name that is no account, or no name at all, gives the first person's account (as Omarchy's greeter)"
first=$(getent passwd | awk -F: '$3 >= 1000 && $3 < 60000 && $7 !~ /(nologin|false)$/ { print $1; exit }')
o1=$(greeter 'nobody-here-x'); o2=$(greeter 'a;b'); o3=$(greeter)
check bash -c 'for o in "$2" "$3" "$4"; do grep -qx "GRASSFIELD_GREETER_USER=$1" <<<"$o" || exit 1; done' _ "$first" "$o1" "$o2" "$o3"
# Owner decision Q-31 (ADR-0071 A-14): the account picker's list.
desc="greeter: the picker's accounts are the person accounts (login.defs' UID range, no nologin or false shell), as login:Name, the dry run's last list"
want=$(getent passwd | awk -F: '$3 >= 1000 && $3 <= 60000 && $7 !~ /(nologin|false)$/ { n = $5; sub(/,.*/, "", n); gsub(/[[:cntrl:]]/, "", n); print $1 ":" n }' | head -n 24 | paste -sd ';')
out=$(greeter "$me")
check bash -c 'grep -qxF "GRASSFIELD_GREETER_ACCOUNTS=$2" <<<"$1" && [[ $(grep -c "^GRASSFIELD_GREETER_ACCOUNTS=" <<<"$1") == 1 ]]' _ "$out" "$want"
desc="greeter: login.defs' UID_MIN and UID_MAX bound the accounts and the default account (none above every UID: no account at all)"
printf '# useradd\nUID_MIN\t\t999999998\nUID_MAX 999999999\n' >"$g/etc/login.defs"
out=$(greeter 'nobody-here-x')
check bash -c 'grep -qx "GRASSFIELD_GREETER_ACCOUNTS=" <<<"$1" && grep -qx "GRASSFIELD_GREETER_USER=" <<<"$1"' _ "$out"
desc="greeter: a login.defs value that is not a number is ignored (the default range)"
printf 'UID_MIN 1000;rm\nUID_MAX x\n' >"$g/etc/login.defs"
out=$(greeter "$me")
check bash -c 'grep -qxF "GRASSFIELD_GREETER_ACCOUNTS=$2" <<<"$1"' _ "$out" "$want"
rm "$g/etc/login.defs"

# ---- the greeter's Hyprland configuration --------------------------------------------------------------------------------
if command -v Hyprland >/dev/null 2>&1; then
  desc="greeter.lua: this Hyprland accepts it (--verify-config, two layouts), and refuses an unknown key (negative control)"
  ok_out=$(GRASSFIELD_GREETER_XKBLAYOUT=us,fr GRASSFIELD_GREETER_XKBVARIANT=, timeout 60 Hyprland --verify-config --config "$pk/greeter.lua" 2>&1 || true)
  printf 'hl.config({ misc = { grassfield_no_such_key = true } })\n' >"$tmp/neg.lua"
  bad_out=$(timeout 60 Hyprland --verify-config --config "$tmp/neg.lua" 2>&1 || true)
  check bash -c 'grep -qx "config ok" <<<"$1" && ! grep -qx "config ok" <<<"$2"' _ "$ok_out" "$bad_out"
  desc="greeter.lua: the greeter is registered before any setting, and every setting block is protected (pcall)"
  check bash -c 'on=$(grep -n "^hl.on(\"hyprland.start\"" "$1" | cut -d: -f1); first=$(grep -n "hl.config\|^set(" "$1" | head -n 1 | cut -d: -f1); [[ -n $on && $on -lt $first ]] && ! grep -v "^ *--" "$1" | grep -q "^hl.config"' _ "$pk/greeter.lua"
  desc="greeter.lua: a refused setting does not keep the greeter from starting (a bad key next to it, --verify-config still sees hl.on)"
  sed 's/disable_hyprland_logo = true,/disable_hyprland_logo = true, grassfield_no_such_key = true,/' "$pk/greeter.lua" >"$tmp/bad-greeter.lua"
  bad2=$(timeout 60 Hyprland --verify-config --config "$tmp/bad-greeter.lua" 2>&1 || true)
  check bash -c 'grep -q "grassfield_no_such_key" <<<"$1" && ! grep -qi "hl.on\|exec_cmd" <<<"$1"' _ "$bad2"
  desc="greeter.lua: runs only the greeter UI by its installed path, then ends Hyprland"
  check grep -qF "hl.exec_cmd(\"quickshell --path /usr/share/grassfield/greeter/ui/shell.qml; hyprctl dispatch 'hl.dsp.exit()'\")" "$pk/greeter.lua"
else
  echo "SKIP: Hyprland is not installed (greeter.lua not verified)"
fi

# ---- the session the greeter and autologin start -------------------------------------------------------------------------
desc="login-session: runs grassfield-login by its absolute path and nothing else"
check bash -c '[[ $(grep -v "^#" "$1" | grep -c "exec ") == 2 ]] && ! grep -v "^#" "$1" | grep "exec " | grep -v "/usr/lib/grassfield/grassfield-login start$" | grep -q .' _ "$pk/login-session"

exit $fail
