#!/usr/bin/env bash
# The shell takes no realtime from PipeWire (the stability audit of 2026-11-30, bug 1.1): through RTKit, client.conf's
# libpipewire-module-rt clamped RLIMIT_RTTIME of the whole shell to 200 ms, soft and hard, every app the shell started inherited
# it, and the kernel SIGKILLed the ones whose realtime audio thread ran that long (Chromium in a Meet call; the shell itself).
#   1. grassfield-shell.service runs packaging/bin/grassfield-pipewire-client before the shell (ExecStartPre=-: a failure never
#      stops the shell) and selects its result with PIPEWIRE_CONFIG_NAME; the apps the shell starts never inherit the variable
#      (services/AppLaunch.js, which tests/unit/tst_applaunch.qml checks in detail).
#   2. The security process is no PipeWire client (it imports no PipeWire module and reaches none of the services that do): its
#      unit carries the same variable (the two units keep one environment) but generates nothing; this fails the day it becomes
#      one, so that its unit then generates the configuration before its own start too.
#   3. The generator, on fake configuration trees: the installed client.conf PipeWire would pick (the user's, /etc, /usr/share,
#      $PIPEWIRE_CONFIG_DIR alone, PIPEWIRE_NO_CONFIG), every drop-in in PipeWire's order, the no-rt drop-in last; a failure leaves
#      no configuration at all (PipeWire then loads its own client.conf), never a stale one.
#   4. With PipeWire installed, PipeWire itself is the oracle: `pw-config merge` gives every section of the generated
#      configuration equal to client.conf's but context.properties, which gains module.rt = false; and a real client (pw-cli,
#      no daemon needed) loads libpipewire-module-rt with client.conf and skips it with the generated one. SKIP lines otherwise.
# The runtime effect (child RTTIME 200000 and SIGKILL before, unlimited and alive after) was measured on the audit's RTKit bench.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/pw-client.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }
gen=$root/packaging/bin/grassfield-pipewire-client
unit=$root/packaging/systemd/grassfield-shell.service

# ---- 1. the unit and the launch path ----
desc="grassfield-shell.service selects %t/grassfield/pipewire/client.conf with PIPEWIRE_CONFIG_NAME, once"
check bash -c '[[ $(grep -c "^Environment=PIPEWIRE_CONFIG_NAME=" "$1") == 1 ]] && grep -qx "Environment=PIPEWIRE_CONFIG_NAME=%t/grassfield/pipewire/client.conf" "$1"' _ "$unit"
desc="the generator runs before the shell into that directory, and its failure never stops the shell (ExecStartPre=-)"
check grep -qx "ExecStartPre=-/usr/lib/grassfield/grassfield-pipewire-client %t/grassfield/pipewire" "$unit"
desc="the shell's command line is unchanged (the generator is not a wrapper around qs)"
check grep -qx "ExecStart=/usr/bin/qs -n -p /usr/share/grassfield/shell" "$unit"
desc="the generator is a packaged helper (packaging/bin goes to /usr/lib/grassfield) and executable"
check bash -c '[[ -x $1 ]] && grep -qF "find \"\$root/packaging/bin\" -maxdepth 1 -type f -exec install -m755 -t \"\$pkgdir/usr/lib/grassfield/\"" "$2"' _ "$gen" "$root/packaging/arch/PKGBUILD"
desc="the apps the shell starts in a scope of their own never inherit PIPEWIRE_CONFIG_NAME (AppLaunch.js scopedArgv: env -u before uwsm-app)"
check bash -c 'grep -qF "const SHELL_ONLY_ENV = [\"env\", \"-u\", \"PIPEWIRE_CONFIG_NAME\"];" "$1" && grep -qF "SHELL_ONLY_ENV.concat([\"uwsm-app\", \"--\"], a)" "$1"' _ "$root/shell/services/AppLaunch.js"
desc="nor do the session helpers it starts in a scope of their own (AppLaunch.js helperScopeArgv: env -u before systemd-run)"
check grep -qF 'SHELL_ONLY_ENV.concat(["systemd-run", "--user", "--scope"' "$root/shell/services/AppLaunch.js"

# ---- 2. the security process is no PipeWire client ----
desc="grassfield-security.service carries the same PIPEWIRE_CONFIG_NAME and generates nothing (no ExecStartPre= of the generator)"
check bash -c 'grep -qx "Environment=PIPEWIRE_CONFIG_NAME=%t/grassfield/pipewire/client.conf" "$1" && ! grep -q "grassfield-pipewire-client" "$1"' _ "$root/packaging/systemd/grassfield-security.service"
desc="the security process imports no PipeWire module and reaches none of the shell's PipeWire services (Audio, AppEnergy, SharePicker)"
check python3 -I - "$root/shell" <<'PY'
import os, re, sys
shell = sys.argv[1]
services = os.path.join(shell, "services")
singles = [l.split()[1] for l in open(os.path.join(services, "qmldir")) if l.startswith("singleton ")]
clients = {s for s in singles if "Quickshell.Services.Pipewire" in open(os.path.join(services, s + ".qml")).read()}
assert clients >= {"Audio", "AppEnergy", "SharePicker"}, clients  # the scan still sees the shell's own clients
texts = []
for base, _, files in os.walk(os.path.join(shell, "security")):
    texts += [open(os.path.join(base, f)).read() for f in files if f.endswith((".qml", ".js"))]
texts.append(open(os.path.join(shell, "security.qml")).read())
if any("Quickshell.Services.Pipewire" in t for t in texts):
    sys.exit("a security file imports Quickshell.Services.Pipewire")
used = lambda text: {s for s in singles if re.search(r"\b" + s + r"\.", text)}
todo, seen = set().union(*map(used, texts)), set()
while todo:
    s = todo.pop()
    if s not in seen:
        seen.add(s)
        todo |= used(open(os.path.join(services, s + ".qml")).read()) - seen
if seen & clients:
    sys.exit("the security process reaches %s: it is a PipeWire client and its unit needs the shell's configuration" % sorted(seen & clients))
PY

# ---- 3. the generator on fake trees ----
# A fake installation: DATA (/usr/share/pipewire), SYSCONF (/etc/pipewire), a home; `run` passes them as the generator's
# SYSCONFDIR and DATADIR, with a clean environment.
data=$tmp/usr-share-pipewire sysconf=$tmp/etc-pipewire home=$tmp/home out=$tmp/run/grassfield/pipewire
reset_tree() {
  rm -rf "$data" "$sysconf" "$home" "$tmp/run" "$tmp/xdg" "$tmp/envdir"
  mkdir -p "$data" "$sysconf" "$home"
  printf 'context.properties = { log.level = 0 }\n' >"$data/client.conf"
}
run() { env -i PATH="$PATH" HOME="$home" "$@" sh "$gen" "$out" "$sysconf" "$data"; }
target() { readlink "$out/client.conf"; }
drops() { (LC_ALL=C; cd "$out/client.conf.d" && for f in * .*.conf; do [[ -e $f || -L $f ]] || continue; printf '%s=%s ' "$f" "$(readlink "$f" || echo file)"; done); }

reset_tree
desc="only the packaged file: exit 0, DIR/client.conf links to it, and the only drop-in is the no-rt one, module.rt = false in context.properties"
rc=0; run >/dev/null || rc=$?
printf 'context.properties = {\n    module.rt = false\n}\n' >"$tmp/want-no-rt"
check bash -c '[[ $1 == 0 && $(readlink "$2/client.conf") == "$3/client.conf" && $(ls -A "$2/client.conf.d") == 9-grassfield-no-rt.conf ]] &&
  grep -v "^#" "$2/client.conf.d/9-grassfield-no-rt.conf" | cmp -s - "$4"' _ "$rc" "$out" "$data" "$tmp/want-no-rt"
desc="the files are private (0700 directories) and the generated DIR is made with its parents"
check bash -c '[[ $(stat -c %a "$1") == 700 && $(stat -c %a "$1/client.conf.d") == 700 && $(stat -c %a "$(dirname "$1")") == 700 ]]' _ "$out"

reset_tree; printf 'x\n' >"$sysconf/client.conf"; run >/dev/null
desc="an administrator's /etc/pipewire/client.conf wins over the packaged one"
check test "$(target)" = "$sysconf/client.conf"
mkdir -p "$home/.config/pipewire"; printf 'x\n' >"$home/.config/pipewire/client.conf"; run >/dev/null
desc="the user's ~/.config/pipewire/client.conf wins over /etc"
check test "$(target)" = "$home/.config/pipewire/client.conf"
mkdir -p "$tmp/xdg/pipewire"; printf 'x\n' >"$tmp/xdg/pipewire/client.conf"; run XDG_CONFIG_HOME="$tmp/xdg" >/dev/null
desc="\$XDG_CONFIG_HOME/pipewire/client.conf wins over ~/.config (conf.c get_homeconf_path)"
check test "$(target)" = "$tmp/xdg/pipewire/client.conf"
rm "$tmp/xdg/pipewire/client.conf"; run XDG_CONFIG_HOME="$tmp/xdg" >/dev/null
desc="with \$XDG_CONFIG_HOME set but holding no client.conf, ~/.config/pipewire is next"
check test "$(target)" = "$home/.config/pipewire/client.conf"

reset_tree
mkdir -p "$data/client.conf.d" "$sysconf/client.conf.d" "$home/.config/pipewire/client.conf.d"
for d in "$data" "$sysconf" "$home/.config/pipewire"; do printf 'stream.properties = { }\n' >"$d/client.conf.d/50-a.conf"; done
printf 'x\n' >"$sysconf/client.conf.d/10-b.conf"; printf 'x\n' >"$sysconf/client.conf.d/README"; printf 'x\n' >"$data/client.conf.d/.hidden.conf"
ln -s "$tmp/nowhere.conf" "$home/.config/pipewire/client.conf.d/70-dangling.conf"
run >/dev/null
want="0-.hidden.conf=$data/client.conf.d/.hidden.conf 0-50-a.conf=$data/client.conf.d/50-a.conf 1-10-b.conf=$sysconf/client.conf.d/10-b.conf 1-50-a.conf=$sysconf/client.conf.d/50-a.conf 2-50-a.conf=$home/.config/pipewire/client.conf.d/50-a.conf 2-70-dangling.conf=$home/.config/pipewire/client.conf.d/70-dangling.conf 9-grassfield-no-rt.conf=file "
desc="every drop-in of every level is linked with its level first (0 /usr/share, 1 /etc, 2 the user's), *.conf only (hidden ones too, as scandir), a dangling one kept (PipeWire skips it), the no-rt one last"
check test "$(drops)" = "$want"
mkdir -p "$tmp/xdg/pipewire/client.conf.d"; printf 'x\n' >"$tmp/xdg/pipewire/client.conf.d/60-x.conf"; run XDG_CONFIG_HOME="$tmp/xdg" >/dev/null
desc="the user's drop-ins come from \$XDG_CONFIG_HOME/pipewire when it has client.conf.d, as PipeWire's"
check bash -c '[[ $1 == *"2-60-x.conf=$2/xdg/pipewire/client.conf.d/60-x.conf "* && $1 != *"2-50-a.conf"* ]]' _ "$(drops)" "$tmp"
run >/dev/null
desc="a run rebuilds the drop-ins from nothing: one gone from the system is gone from DIR"
check bash -c '[[ $1 != *60-x.conf* ]]' _ "$(drops)"

reset_tree; mkdir -p "$tmp/envdir/client.conf.d"; printf 'x\n' >"$tmp/envdir/client.conf"; printf 'x\n' >"$tmp/envdir/client.conf.d/20-e.conf"
mkdir -p "$data/client.conf.d"; printf 'x\n' >"$data/client.conf.d/50-a.conf"; printf 'x\n' >"$sysconf/client.conf"
run PIPEWIRE_CONFIG_DIR="$tmp/envdir" >/dev/null
desc="\$PIPEWIRE_CONFIG_DIR alone is read when it is set, for the file and its drop-ins"
check bash -c '[[ $1 == "$2/envdir/client.conf" && $3 == "0-20-e.conf=$2/envdir/client.conf.d/20-e.conf 9-grassfield-no-rt.conf=file " ]]' _ "$(target)" "$tmp" "$(drops)"
rm "$tmp/envdir/client.conf"
desc="\$PIPEWIRE_CONFIG_DIR without client.conf: no configuration (PipeWire finds none there either), exit 1"
check bash -c '! env -i PATH="$PATH" HOME="$1" PIPEWIRE_CONFIG_DIR="$2/envdir" sh "$3" "$4" "$5" "$6" 2>/dev/null && [[ ! -e $4/client.conf && ! -L $4/client.conf ]]' _ "$home" "$tmp" "$gen" "$out" "$sysconf" "$data"
run PIPEWIRE_NO_CONFIG=true >/dev/null
desc="PIPEWIRE_NO_CONFIG=true: only the packaged file and its drop-ins, as PipeWire"
check bash -c '[[ $1 == "$2/client.conf" && $3 == "0-50-a.conf=$2/client.conf.d/50-a.conf 9-grassfield-no-rt.conf=file " ]]' _ "$(target)" "$data" "$(drops)"

reset_tree; run >/dev/null; rm "$data/client.conf"
desc="fail-safe: with no client.conf anywhere, the old DIR/client.conf is removed (never a stale configuration) and the exit status is 1"
check bash -c '! env -i PATH="$PATH" HOME="$1" sh "$2" "$3" "$4" "$5" 2>"$6" && [[ ! -e $3/client.conf && ! -L $3/client.conf ]] && grep -q "uses PipeWire'"'"'s own client.conf" "$6"' _ "$home" "$gen" "$out" "$sysconf" "$data" "$tmp/err"
reset_tree; mkdir -p "$tmp/run/grassfield"; printf 'x\n' >"$tmp/run/grassfield/pipewire"
desc="fail-safe: a DIR that cannot be made leaves no configuration and exit 1"
check bash -c '! env -i PATH="$PATH" HOME="$1" sh "$2" "$3" "$4" "$5" 2>/dev/null && [[ ! -e $3/client.conf ]]' _ "$home" "$gen" "$out" "$sysconf" "$data"
desc="a relative DIR is refused"
check bash -c '! env -i PATH="$PATH" HOME="$1" sh "$2" rel/dir 2>/dev/null && [[ ! -e rel ]]' _ "$home" "$gen"

# ---- 4. PipeWire is the oracle ----
if command -v pw-config >/dev/null && command -v pw-cli >/dev/null && [[ -r /usr/share/pipewire/client.conf ]]; then
  for scenario in drop-in user-file; do
    h=$tmp/oracle-$scenario; o=$h/run/pipewire; rm -rf "$h"; mkdir -p "$h/.config/pipewire/client.conf.d"
    printf 'context.properties = { default.clock.quantum-limit = 4096 }\nstream.properties = { node.latency = 512/48000 }\n' >"$h/.config/pipewire/client.conf.d/50-user.conf"
    if [[ $scenario == user-file ]]; then
      { cat /usr/share/pipewire/client.conf; printf 'filter.properties = { node.latency = 256/48000 }\n'; } >"$h/.config/pipewire/client.conf"
    fi
    pwenv=(env -i PATH="$PATH" HOME="$h" XDG_RUNTIME_DIR="$h/run" PIPEWIRE_REMOTE="$h/no-daemon")
    "${pwenv[@]}" sh "$gen" "$o"
    same=1
    for section in context.properties context.spa-libs context.modules filter.properties stream.properties stream.rules alsa.properties alsa.rules; do
      a=$("${pwenv[@]}" pw-config -N -n client.conf merge "$section" 2>&1 || true)
      b=$("${pwenv[@]}" pw-config -N -n "$o/client.conf" merge "$section" 2>&1 || true)
      if [[ $section == context.properties ]]; then
        # pw-config prints the merged properties as a JSON object: the one difference is module.rt = false, added.
        python3 -I -c 'import json, sys; a, b = json.loads(sys.argv[1]), json.loads(sys.argv[2]); sys.exit(not ("module.rt" not in a
          and b.pop("module.rt", None) is False and a == b and len(a) > 0))' "$a" "$b" || { same=0; echo "  differs in $section ($scenario): $a / $b"; }
      elif [[ $a != "$b" ]]; then
        same=0; echo "  differs in $section ($scenario)"; diff <(echo "$a") <(echo "$b") | head -6
      fi
    done
    desc="PipeWire's own merge ($scenario): every section of the generated configuration equals client.conf's, context.properties but for module.rt = false"
    check test "$same" = 1
  done
  h=$tmp/oracle-drop-in
  pwenv=(env -i PATH="$PATH" HOME="$h" XDG_RUNTIME_DIR="$h/run" PIPEWIRE_REMOTE="$h/no-daemon" PIPEWIRE_DEBUG=4)
  before=$("${pwenv[@]}" timeout 10 pw-cli info 0 2>&1 || true)
  after=$("${pwenv[@]}" PIPEWIRE_CONFIG_NAME="$h/run/pipewire/client.conf" timeout 10 pw-cli info 0 2>&1 || true)
  desc="a real PipeWire client loads libpipewire-module-rt with client.conf, and skips it with the generated configuration (no daemon needed)"
  check bash -c 'grep -q "pw_context_load_module().*name:libpipewire-module-rt" <<<"$1" && ! grep -q "name:libpipewire-module-rt" <<<"$2" &&
    grep -q "loaded config .*9-grassfield-no-rt.conf" <<<"$2" && grep -q "name:libpipewire-module-protocol-native" <<<"$2"' _ "$before" "$after"
else
  echo "SKIP: PipeWire (pw-config, pw-cli, /usr/share/pipewire/client.conf) is not installed: the oracle checks did not run"
fi

exit $fail
