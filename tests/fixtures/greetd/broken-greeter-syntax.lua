-- A greeter.lua that fails before its first statement runs (a syntax error): Hyprland would register no bind and add its
-- emergency binds. grassfield-greetd-start must refuse it with --verify-config (tests/shell/greetd_start.sh).
hl.on("hyprland.start", function()
  hl.exec_cmd("quickshell --path /usr/share/grassfield/greeter/ui/shell.qml"
end)
