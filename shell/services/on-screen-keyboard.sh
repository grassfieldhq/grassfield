#!/bin/sh
# on-screen-keyboard.sh on SOURCES | off (shell/services/OnScreenKeyboard.qml): squeekboard, the keyboard on the screen, started and shown, or
# stopped. SOURCES: the keyboard layouts in the form it reads them, GNOME's setting of the input sources ("[('xkb','fr')]"), the one in use
# first. Its service is its package's own (D-Bus activated: `start` returns once it answers).
unit=mobi.phosh.OSK.service
a11y=org.gnome.desktop.a11y.applications
case $1 in
on)
    gsettings set org.gnome.desktop.input-sources sources "$2" || exit 1
    gsettings set $a11y screen-keyboard-enabled true
    # A session that ended under it left it as failed.
    systemctl --user reset-failed $unit 2>/dev/null
    systemctl --user start $unit || exit 1
    # Its name is there a moment before its window can be: asked until it says it is shown, three seconds at most.
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        busctl --user call sm.puri.OSK0 /sm/puri/OSK0 sm.puri.OSK0 SetVisible b true >/dev/null
        sleep 0.3
        [ "$(busctl --user get-property sm.puri.OSK0 /sm/puri/OSK0 sm.puri.OSK0 Visible)" = "b true" ] && break
    done
    ;;
off)
    systemctl --user stop $unit
    gsettings reset $a11y screen-keyboard-enabled
    gsettings reset org.gnome.desktop.input-sources sources
    ;;
*)
    echo "usage: on-screen-keyboard.sh on SOURCES | off" >&2
    exit 2
    ;;
esac
