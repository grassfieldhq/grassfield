#!/usr/bin/env bash
# The backlight the shell sets (shell/services/Brightness.qml, its `finder` command run as it is, over made-up /sys/class trees): the
# display's own one. Omarchy's omarchy-hw-display names it; without that command the same order holds, and a Touch Bar is never it.
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
python3 -I - "$tmp" >"$tmp/finder.sh" <<'P'
import json, re, sys
source = open("shell/services/Brightness.qml", encoding="utf-8").read()
found = re.search(r'id: finder\s+command: \["sh", "-c", ("(?:[^"\\]|\\.)*")\]', source)
command = json.loads(found.group(1))
assert "/sys/class" in command
print(command.replace("/sys/class", sys.argv[1] + "/class"))
P
mkdir "$tmp/bin"
fail=0
picks() { # picks WANTED DEVICE... : the finder's first line over these backlights
  local wanted=$1 got d
  shift
  rm -rf "$tmp/class"
  mkdir -p "$tmp/class/backlight" "$tmp/class/leds/tpacpi::kbd_backlight"
  for d in "$@"; do mkdir "$tmp/class/backlight/$d"; done
  got=$(PATH="$tmp/bin:/usr/bin:/bin" sh "$tmp/finder.sh")
  if [[ $got == "$wanted"$'\n'"tpacpi::kbd_backlight" ]]; then echo "PASS [$*] -> ${wanted:-none}"; else echo "FAIL [$*]: ${got//$'\n'/ | }, wanted $wanted"; fail=1; fi
}
hide() { printf '#!/bin/sh\nexit 1\n' >"$tmp/bin/omarchy-hw-display"; chmod +x "$tmp/bin/omarchy-hw-display"; }
hide
picks intel_backlight acpi_video0 intel_backlight
picks amdgpu_bl1 acpi_video0 amdgpu_bl1
picks intel_backlight appletb_backlight intel_backlight
picks gmux_backlight amdgpu_bl1 gmux_backlight
picks acpi_video0 acpi_video0
picks nvidia_0 nvidia_0
picks "" appletb_backlight
picks ""
# Omarchy's own answer wins (the platform's displays.conf may prefer another one), but only when that backlight exists.
printf '#!/bin/sh\necho nvidia_0\n' >"$tmp/bin/omarchy-hw-display"
picks nvidia_0 intel_backlight nvidia_0
picks intel_backlight intel_backlight
exit $fail
