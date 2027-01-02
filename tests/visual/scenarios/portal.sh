#!/usr/bin/env bash
# What an app asks through the portal (docs/specs/portals.md): a file to open and one to save, an app to open a file with, a printed
# page, an authorization; and the question of a passkey. Asked on the nested private bus as the portal's frontend asks; each is left
# unanswered and goes with its program. Captures: portal-NAME, passkey.
source "$(dirname "$0")/../lib.sh"
source "$(dirname "$0")/../a11y-lib.sh"
trap 'a11y_stop; vs_kill_clients' EXIT
a11y_session
handle=/org/freedesktop/portal/desktop/request/1_1/visual
folder="<b'$VS_FILES'>"
paper="{'PPDName': <'A4'>, 'Name': <'iso_a4'>, 'DisplayName': <'A4'>, 'Width': <210.0>, 'Height': <297.0>, 'MarginTop': <10.0>, 'MarginBottom': <10.0>, 'MarginLeft': <10.0>, 'MarginRight': <10.0>, 'Orientation': <'portrait'>}"

# GF_TEST_BUS_DIR: where the nested private bus has its socket (scripts/dev/shell-run.sh); a session's own bus is never there.
asked() { # asked INTERFACE.METHOD ARGUMENTS...: the portal's program alone, then the request
  local method=$1
  shift
  vs_kill_clients
  # No printer of the computer's: the sheet says that there is none.
  vs_spawn env GF_TEST_BUS=1 GF_TEST_BUS_DIR=/tmp CUPS_SERVER="$VS_STATE/no-cups" "$VS_DEV/build/grassfield-portal"
  vs_must "the portal" portal_up
  vs_spawn gdbus call --session --timeout 300 --dest org.freedesktop.impl.portal.desktop.grassfield --object-path /org/freedesktop/portal/desktop \
    --method "org.freedesktop.impl.portal.$method" "$handle" org.example.Writer "" "$@"
}
portal_up() { a11y_owned "$(a11y_bus)" org.freedesktop.impl.portal.desktop.grassfield; }
button() { # button NAME: the sheet's own button is there
  local pid
  pid=$(dbus-send --bus="$(a11y_bus)" --print-reply=literal --dest=org.freedesktop.DBus /org/freedesktop/DBus \
    org.freedesktop.DBus.GetConnectionUnixProcessID string:org.freedesktop.impl.portal.desktop.grassfield | awk '{ print $2 }')
  a11y_find "$pid" button "$(vs_name "$1")" --wait 0
}

asked FileChooser.OpenFile "Open" "{'current_folder': $folder}"
VS_MUST=${VS_MUST:-20} vs_must "the files to open" button Open
vs_capture portal-open
asked FileChooser.SaveFile "Save" "{'current_folder': $folder, 'current_name': <'Report.pdf'>}"
VS_MUST=${VS_MUST:-20} vs_must "the file to save" button Save
vs_capture portal-save
asked AppChooser.ChooseApplication "['org.grassfield.Files', 'org.grassfield.Preview', 'org.grassfield.Terminal']" "{'filename': <'table.csv'>, 'content_type': <'text/csv'>}"
VS_MUST=${VS_MUST:-20} vs_must "the apps" button Open
vs_capture portal-apps
asked Access.AccessDialog "Use the camera?" "Writer wants to use the camera." "You can change this in Settings." "{}"
VS_MUST=${VS_MUST:-20} vs_must "the authorization" button Allow
vs_capture portal-access
asked Print.PreparePrint "Report" "{'n-copies': <'1'>}" "$paper" "{'modal': <true>}"
VS_MUST=${VS_MUST:-20} vs_must "the sheet to print" button Cancel
vs_capture portal-print
vs_kill_clients
# The question of a passkey, as grassfield-passkeys gives it (apps/passkeys/src/consent.cpp).
vs_spawn sh -c 'printf "%s" "$1" | "$2"' sh '{"kind":"use","site":"example.com","accounts":["ada@example.com","work@example.com"]}' "$VS_DEV/build/grassfield-passkeys-window"
passkey() { a11y_find "$(vs_window_pid org.grassfield.Passkeys)" button "$(vs_name 'Sign In')" --wait 0; }
VS_MUST=${VS_MUST:-20} vs_must "the question of a passkey" passkey
vs_capture passkey
vs_kill_clients
