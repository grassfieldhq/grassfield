-- A greeter.lua that calls an API this Hyprland does not have (as a rename in a later Hyprland would): a top-level runtime
-- error. grassfield-greetd-start must refuse it with --verify-config (tests/shell/greetd_start.sh).
hl.bind_renamed("SUPER + CTRL + ALT + SHIFT + F24", hl.dsp.exec_cmd("true"))
hl.on("hyprland.start", function()
  hl.exec_cmd("quickshell --path /usr/share/grassfield/greeter/ui/shell.qml")
end)
