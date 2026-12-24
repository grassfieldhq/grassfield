#!/usr/bin/env bash
# ADR-0081: packaging/bin/grassfield-display-use, the displays turned off or made mirrors in Settings > Displays, against a fake
# hyprctl that keeps the displays' state and answers `monitors all`:
#  * nothing asked of Hyprland without such a choice; off and mirror applied once, then found as they are (idempotent);
#  * the last lit display is never turned off, the panel under a closed lid does not count as lit, and a laptop's panel comes back
#    when the external display goes; a mirror without its source is an ordinary display;
#  * a trial stands in place of the kept choices until its deadline; taken back, the display is given back, the rules of
#    Settings > Displays applied after it; a display this program did not turn off is left alone;
#  * hostile files (Lua, control characters, long keys, too many lines) apply nothing;
#  * displays.lua takes the #use lines for comments; grassfield-lid runs it after its own decision.
# The rules themselves on a real Hyprland are the on-screen check's (docs/specs/settings.md, Displays).
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/display-use.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if "$@"; then echo "PASS: display_use: $desc"; else echo "FAIL: display_use: $desc"; sed 's/^/  /' "$tmp/calls"; fail=1; fi; }
mkdir -p "$tmp/bin" "$tmp/run" "$tmp/config/grassfield"
cat >"$tmp/bin/hyprctl" <<'P'
#!/usr/bin/python3 -I
import json, os, re, sys
here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
state = json.load(open(here + "/state"))
if sys.argv[1:] == ["-j", "monitors", "all"]:
    print(json.dumps(state)); sys.exit(0)
line = sys.argv[2]
open(here + "/calls", "a").write(line + "\n")
m = re.fullmatch(r'hl\.monitor\(\{ output = "([^"]+)", (.*) \}\)', line)
if m:
    name, rest = m.group(1), m.group(2)
    for o in state:
        if o["name"] == name:
            if "disabled = true" in rest: o["disabled"] = True
            if "disabled = false" in rest: o["disabled"] = False
            src = re.search(r'mirror = "([^"]*)"', rest)
            if src: o["mirrorOf"] = next((str(x["id"]) for x in state if x["name"] == src.group(1)), "none")
    if not any(not o["disabled"] for o in state): open(here + "/calls", "a").write("BLACK\n")
    json.dump(state, open(here + "/state", "w"))
P
chmod +x "$tmp/bin/hyprctl"
T=$'\t'
panel='desc:BOE 0x0BCA' dell='desc:Dell Inc. DELL U2720Q 7XXXX'
state() { # names of the connected displays
  python3 -I - "$tmp/state" "$@" <<'P'
import json, sys
known = {"eDP-1": "BOE 0x0BCA", "DP-3": "Dell Inc. DELL U2720Q 7XXXX", "HDMI-A-1": "Twin", "HDMI-A-2": "Twin"}
json.dump([{"id": i, "name": n, "description": known[n], "disabled": False, "mirrorOf": "none"} for i, n in enumerate(sys.argv[2:])], open(sys.argv[1], "w"))
P
}
is() { # name -> "off", "mirror N" or "on"
  python3 -I -c 'import json, sys
s = {o["name"]: o for o in json.load(open(sys.argv[1]))}; o = s[sys.argv[2]]
print("off" if o["disabled"] else "on" if o["mirrorOf"] == "none" else "mirror " + next(n for n, x in s.items() if str(x["id"]) == o["mirrorOf"]))' "$tmp/state" "$1"
}
conf() { printf '%s\n' "$@" >"$tmp/config/grassfield/displays.conf"; }
use() { : >"$tmp/calls"; env -i PATH="$tmp/bin:$PATH" HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" XDG_CONFIG_HOME="$tmp/config" "$root/packaging/bin/grassfield-display-use" "$@"; }
calls() { wc -l <"$tmp/calls"; }
black() { ! grep -q BLACK "$tmp/calls"; }

state eDP-1 DP-3
conf "v1${T}$dell${T}preferred${T}0x0${T}1${T}0"
use
desc="no choice of that kind: Hyprland is not asked for anything"
check test "$(calls)" = 0
conf "v1${T}$dell${T}preferred${T}0x0${T}1${T}0" "#use${T}off${T}$panel"
use
desc="a display turned off"
check test "$(is eDP-1)/$(is DP-3)" = off/on
use
desc="applied again, nothing changes"
check test "$(calls)" = 0
state eDP-1
use
desc="the external display went: the laptop's panel is lit, never the last display off"
check test "$(is eDP-1)" = on
state eDP-1 DP-3
use
desc="the external display is back: the choice holds again"
check test "$(is eDP-1)" = off
conf "#use${T}off${T}$panel" "#use${T}off${T}$dell"
state eDP-1 DP-3
use
desc="every display turned off: none is"
check test "$(is eDP-1)/$(is DP-3)" = on/on
conf "#use${T}mirror${T}$dell${T}$panel"
state eDP-1 DP-3
use
desc="a mirror, without the ordinary place and scale of its own"
check test "$(is DP-3)" = "mirror eDP-1"
use
desc="applied again, nothing changes (mirror)"
check test "$(calls)" = 0
echo eDP-1 >"$tmp/run/grassfield-lid-internal-off"
use
desc="the lid closed on the source: the mirror is an ordinary display, not black"
check test "$(is DP-3)" = on
conf "#use${T}off${T}$dell"
use
desc="the lid closed: the only lit display is not turned off"
check test "$(is DP-3)" = on
rm "$tmp/run/grassfield-lid-internal-off"
state eDP-1
conf "#use${T}mirror${T}$panel${T}$dell"
use
desc="a mirror whose source is not there stays an ordinary display"
check test "$(is eDP-1)/$(calls)" = on/0
state HDMI-A-1 HDMI-A-2
conf "#use${T}off${T}output:HDMI-A-2"
use
desc="one of two identical displays, by its connector"
check test "$(is HDMI-A-1)/$(is HDMI-A-2)" = on/off

# A trial, and its end.
state eDP-1 DP-3; rm -f "$tmp/run/grassfield-display-use"
conf "v1${T}$dell${T}preferred${T}0x0${T}1${T}0"
printf 'trial abcd1234 until %s\n#use\toff\t%s\n' "$(($(date +%s) + 15))" "$dell" >"$tmp/run/grassfield-display-trial.conf"
use
desc="a trial is applied in place of the kept choices"
check test "$(is DP-3)" = off
: >"$tmp/run/grassfield-display-trial.conf"
use
desc="the trial taken back: the display is lit, and its rules applied after it"
check bash -c '[[ $1 == on ]] && tail -n 1 "$2" | grep -q "d.apply"' _ "$(is DP-3)" "$tmp/calls"
for until in "$(($(date +%s) - 1))" "$(($(date +%s) + 3600))"; do
  printf 'trial abcd1234 until %s\n#use\toff\t%s\n' "$until" "$dell" >"$tmp/run/grassfield-display-trial.conf"
  use
  desc="a trial past its deadline, or too far ahead, is none ($until)"
  check test "$(is DP-3)" = on
done
rm "$tmp/run/grassfield-display-trial.conf"
python3 -I -c 'import json, sys; s = json.load(open(sys.argv[1])); s[1]["disabled"] = True; json.dump(s, open(sys.argv[1], "w"))' "$tmp/state"
conf "#use${T}off${T}desc:Another"
use
desc="a display that monitors.lua disables is left as it is"
check test "$(is DP-3)/$(calls)" = off/0

# Hostile files.
state eDP-1 DP-3
conf "#use${T}off${T}desc:x\" }) os.execute(\"touch $tmp/run/owned\") --" "#use${T}off${T}output:DP-3\"" "#use${T}off" "#use${T}mirror${T}$dell${T}$dell" "#use${T}off${T}desc:$(printf 'a%.0s' {1..200})" "#use${T}on${T}$dell"
use
desc="lines that are not of the form apply nothing"
check test "$(calls)" = 0
{ head -c 9000 /dev/zero | tr '\0' '#'; printf '\n#use\toff\t%s\n' "$dell"; } >"$tmp/config/grassfield/displays.conf"
use
desc="at most 8 KiB of the file are read"
check test "$(calls)" = 0
desc="no display was ever the last one turned off"
check black
use extra >/dev/null 2>&1; rc=$?
desc="an argument is refused"
check test $rc = 2

if command -v lua >/dev/null; then
  conf "#use${T}off${T}$panel" "v1${T}$dell${T}preferred${T}0x0${T}1${T}0"
  desc="displays.lua takes the line for a comment and applies the others"
  check test "$(env -i PATH="$PATH" HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/config" REPO="$root" lua -e 'n = 0; hl = { monitor = function() n = n + 1 end }; package.path = os.getenv("REPO") .. "/config/hypr/?.lua;" .. package.path; local M = require("grassfield.displays"); print(n .. "/" .. #M.problems)')" = 1/0
fi
printf '#!/bin/sh\necho used >>"%s/used"\n' "$tmp" >"$tmp/bin/use"; chmod +x "$tmp/bin/use"
env -u GRASSFIELD_SESSION GRASSFIELD_DEV=1 GRASSFIELD_LID_SETTLE=0 PATH="$tmp/bin:$PATH" XDG_RUNTIME_DIR="$tmp/run" GRASSFIELD_LID_PROC="$tmp/none" GRASSFIELD_DRM="$tmp/none" \
  GRASSFIELD_LID_USE="$tmp/bin/use" bash "$root/packaging/bin/grassfield-lid" reconcile
desc="grassfield-lid runs it after its decision"
check grep -qx used "$tmp/used"
exit $fail
