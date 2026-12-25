#!/usr/bin/env bash
# grassfield-display-ddc (R-6.14.7, ADR-0079 section 3): the contrast and the input source of an external display for Settings >
# Displays. A ddcutil stub on PATH answers in ddcutil's own words (2.2.1 and 3.0.2 print the same lines), keeps what it is
# told in files and logs each command line. No display, no i2c bus and no ddcutil are touched.
set -uo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d "${GRASSFIELD_TEST_TMP:-${TMPDIR:-/tmp}}/display-ddc.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
tool=$root/packaging/bin/grassfield-display-ddc
fail=0
check() { # check DESCRIPTION COMMAND...
  local name=$1
  shift
  if "$@"; then echo "PASS: $name"; else echo "FAIL: $name"; fail=1; fi
}

mkdir -p "$tmp/bin" "$tmp/run"
cat >"$tmp/bin/ddcutil" <<'SH'
#!/bin/bash
echo "$*" >>"$FAKE/calls"
case "$*" in
"--skip-ddc-checks detect --brief") cat "$FAKE/detect" ;;
"--bus 7 --skip-ddc-checks getvcp 12 --brief") cat "$FAKE/contrast" ;;
"--bus 7 --skip-ddc-checks getvcp 60 --brief") cat "$FAKE/input" ;;
"--bus 7 --skip-ddc-checks capabilities --brief") cat "$FAKE/capabilities" ;;
"--bus 7 --skip-ddc-checks --noverify setvcp "*) exit "$(cat "$FAKE/set-exit")" ;;
*) exit 1 ;;
esac
SH
chmod +x "$tmp/bin/ddcutil"

reset() {
  rm -rf "$tmp/run/grassfield-display-ddc" "$tmp/calls"
  : >"$tmp/calls"
  echo 0 >"$tmp/set-exit"
  cat >"$tmp/detect" <<'T'
Display 1
   I2C bus:          /dev/i2c-4
   DRM connector:    card1-HDMI-A-1
   Monitor:          AAA:Other:1

Display 2
   I2C bus:          /dev/i2c-7
   DRM connector:    card1-DP-1
   Monitor:          GFD:Display 27:0001
T
  echo "VCP 12 C 40 80" >"$tmp/contrast"
  echo "VCP 60 SNC x0f" >"$tmp/input"
  echo "Unparsed capabilities string: (prot(monitor)type(lcd)model(D27)cmds(01 02 03 07 0C E3 F3)vcp(02 04 10 12 14(05 08 0B) 60(0F 11 12 1b) 62 D6(01 04))mccs_ver(2.1))" >"$tmp/capabilities"
}
# run ARGS...: the tool's answer in $out, its status in $status.
run() {
  out=$(FAKE=$tmp XDG_RUNTIME_DIR=${RUNDIR-$tmp/run} PATH=$tmp/bin:$PATH bash "$tool" "$@" 2>"$tmp/err")
  status=$?
}
answers() { [[ $status == 0 && $out == "$1" ]]; }
silent() { [[ $status == 1 && -z $out ]]; }
refused() { [[ $status == 2 && -z $out ]] && [[ ! -s $tmp/calls ]] && grep -q '^usage:' "$tmp/err"; }
calls() { [[ $(cat "$tmp/calls") == "$1" ]]; }

reset
run DP-1 contrast
check "the contrast is a whole percentage of the display's own range" answers 50
run DP-1 contrast 75%
check "a write takes the range of the last read, and says the level set" answers 75
check "without another detection or read: a drag is one command a step" calls "--skip-ddc-checks detect --brief
--bus 7 --skip-ddc-checks getvcp 12 --brief
--bus 7 --skip-ddc-checks --noverify setvcp 12 60"
check "what it keeps is the person's alone" bash -c '[[ $(stat -c %a "$1") == 700 && $(cat "$1/DP-1") == "7 80" ]]' _ "$tmp/run/grassfield-display-ddc"

reset
run DP-1 contrast 100%
check "a write with nothing kept finds the display and its range first" answers 100
check "and sets the maximum, never more" grep -qx -- "--bus 7 --skip-ddc-checks --noverify setvcp 12 80" "$tmp/calls"
echo 1 >"$tmp/set-exit"
run DP-1 contrast 10%
check "a write the display refuses says nothing" silent
check "and forgets the bus, so the next one finds it again" test ! -e "$tmp/run/grassfield-display-ddc/DP-1"

reset
RUNDIR='' run DP-1 contrast
check "without a runtime folder it still answers" answers 50

reset
run DP-1 input
check "the input in use, then those the display lists" answers "0F 0F 11 12 1B"
echo "VCP 60 CNC x00 x12 x01 x11" >"$tmp/input"
run DP-1 input
check "the low byte is the input, whatever the others hold" answers "11 0F 11 12 1B"
run DP-1 input 12
check "a change of input prints nothing" answers ""
check "it finds the display again and is not checked afterwards" bash -c '[[ $(tail -n 2 "$1") == "$2" ]]' _ "$tmp/calls" "--skip-ddc-checks detect --brief
--bus 7 --skip-ddc-checks --noverify setvcp 60 0x12"

reset
echo "VCP 12 ERR" >"$tmp/contrast"
run DP-1 contrast
check "a display without a contrast: nothing" silent
echo "VCP 12 C 120 100" >"$tmp/contrast"
run DP-1 contrast
check "a level above its own range: nothing" silent
echo "VCP 60 ERR" >"$tmp/input"
run DP-1 input
check "a display without inputs: nothing" silent
reset
echo "Unparsed capabilities string: (prot(monitor)vcp(02 10 12 160(0F 11) 60 62))" >"$tmp/capabilities"
run DP-1 input
check "a display that does not list its inputs: nothing" silent
{ printf 'Unparsed capabilities string: (vcp('; head -c 400000 /dev/zero | tr '\0' 'A'; printf ' 60(0F 11)))\n'; } >"$tmp/capabilities"
run DP-1 input
check "an endless list is not read to its end" silent
reset
run DP-3 contrast
check "a display that is not there: nothing" silent
check "and no other display is asked" calls "--skip-ddc-checks detect --brief"
: >"$tmp/detect"
run DP-1 input 11
check "no bus: no change of input" silent
out=x status=0
out=$(FAKE=$tmp XDG_RUNTIME_DIR=$tmp/run PATH=$(dirname "$(type -P awk)"):$(dirname "$(type -P bash)") bash "$tool" DP-1 contrast 2>/dev/null) || status=$?
if ! type -P ddcutil >/dev/null; then check "without ddcutil: nothing" silent; fi

reset
for bad in "-x contrast" "../DP-1 contrast" "DP1 contrast" "DP-1" "DP-1 volume" "DP-1 contrast 101%" "DP-1 contrast 5" "DP-1 contrast +5%" "DP-1 input 0" "DP-1 input 00" "DP-1 input 0f" "DP-1 input 0x11" "DP-1 input 11 12"; do
  read -ra argv <<<"$bad"
  run "${argv[@]}"
  check "refused before anything runs: $bad" refused
done
exit "$fail"
