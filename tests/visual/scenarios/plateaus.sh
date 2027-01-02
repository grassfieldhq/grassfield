#!/usr/bin/env bash
# Plateaus (cahier des charges section 6.5; docs/design-system.md 12.14) with three groups (three apps of one terminal each):
# the current group in front, the two others staged on their tiers at the bottom left, the front tier larger, each plate with
# its group's icon and name; then the Quick Settings tile. The IPC target and the plugin's feature keep the name "stages".
# Needs the compositor plugin (stages-available); without it the scenario fails at the wait (the toggle and the plateaus do
# not exist then: that is the degraded rule, not a capture).
source "$(dirname "$0")/../lib.sh"
vs_session
vs_reset
vs_group_foot() {
  local app=$1 title=$2 size=$3
  vs_spawn foot -c "$VS_HERE/fixtures/foot.ini" --app-id "$app" -T "$title" --window-size-chars "$size" \
    sh -c "printf '%s\\n' '$title' 'Grassfield visual fixture'; exec sleep 100000"
}
vs_group_foot gf-group-a 'Group A' 60x16
vs_wait_clients 1
vs_group_foot gf-group-b 'Group B' 64x18
vs_wait_clients 2
vs_group_foot gf-group-c 'Group C' 70x20
vs_wait_clients 3
vs_ipc stages enable true
# The shell pushes the flag, maps the plateaus and sends op:on: "ready <output>=2" is two groups on tiers.
staged() { [[ $(vs_ipc stages status) =~ ^ready\ (.*,)?"$VS_OUTPUT"=2(,|$) ]]; }
VS_MUST=${VS_MUST:-20} vs_must "two groups on their tiers" staged
VS_SETTLE=2 vs_capture plateaus
vs_ipc menubar open controlcenter "$VS_OUTPUT"
vs_must "Quick Settings" vs_popup_is controlcenter
VS_SETTLE=1.5 vs_capture plateaus-quicksettings
vs_ipc menubar close >/dev/null || true
vs_ipc stages enable false
