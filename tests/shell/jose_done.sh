#!/usr/bin/env bash
# What José does by rule is what was asked, named, and taken back as it says (cahier R-8.5, ADR-0127 D-1, docs/specs/jose.md section 11): the real Jose and the real Steps, offscreen, with stand-ins for
# the browser and for Memos. Then what was opened is read: no site for a file's name, and nothing of a memo's text is done.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
for v in $(compgen -e); do
  case $v in GRASSFIELD_* | QS_*) unset "$v" ;; esac
done
cd "$root"
for tool in qs curl python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: jose_done: $tool is not installed"; exit 0; }
done
fail=0
check() { if "$@"; then echo "PASS: jose_done: $desc"; else echo "FAIL: jose_done: $desc"; fail=1; fi; }
mkdir -p "$root/.dev"
tmp=$(mktemp -d "$root/.dev/jose-done.XXXXXX")
rt=$(mktemp -d "${TMPDIR:-/tmp}/gf-rt.XXXXXX")
service=""
trap '[[ -z $service ]] || kill "$service" 2>/dev/null || true; rm -rf "$tmp" "$rt"' EXIT
mkdir -p "$tmp/cfg/search" "$tmp/bin" "$tmp/data/applications" "$tmp/home" "$tmp/state" "$tmp/config"
mkdir -m 700 "$tmp/cache"
: >"$tmp/ran"
printf '{"version": 1, "appearance": "light"}' >"$tmp/config/grassfield.json"
for entry in shell/* shell/search/*; do
  case $entry in shell/shell.qml | shell/search | shell/search/SearchPanel.qml) ;; *) ln -s "$root/$entry" "$tmp/cfg/${entry#shell/}" ;; esac
done
# The panel needs a layer-shell backend (offscreen has none).
cp tests/shell/search_details/search/SearchPanel.qml "$tmp/cfg/search/"
cp tests/shell/jose_done.d/probe.qml "$tmp/cfg/shell.qml"
# A file that is not hers: it is set aside, and goes with the rest once everything is to be forgotten.
echo "my sister is called Awa" >"$tmp/state/jose-kept.json"
for tool in xdg-open wpctl pactl pw-play gsettings hyprsunset hyprctl systemd-run systemctl nmcli bluetoothctl gio grassfield-nightshift localsearch plocate; do
  printf '#!/bin/sh\necho "%s $*" >>"$RAN"\n' "$tool" >"$tmp/bin/$tool"
done
printf '#!/bin/sh\necho "memos $* [$(cat)]" >>"$RAN"\n' >"$tmp/bin/grassfield-memos"
printf '[Desktop Entry]\nType=Application\nName=Memos\nExec=%s/bin/grassfield-memos\n' "$tmp" >"$tmp/data/applications/org.grassfield.Memos.desktop"
printf '#!/bin/sh\necho "curl $*" >>"$RAN"\nexec %s "$@"\n' "$(command -v curl)" >"$tmp/bin/curl"
chmod +x "$tmp"/bin/*
# The weather service of this test: it writes the address it was asked for.
python3 -I - "$tmp/asked" tests/unit/fixtures/weather-j1.json >"$tmp/port" <<'PY' &
import http.server, sys
class Service(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        with open(sys.argv[1], "a", encoding="utf-8") as log:
            log.write(self.path + "\n")
        body = open(sys.argv[2], "rb").read()
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def log_message(self, *args):
        pass
server = http.server.HTTPServer(("127.0.0.1", 0), Service)
print(server.server_port, flush=True)
server.serve_forever()
PY
service=$!
for _ in {1..100}; do [[ -s $tmp/port ]] && break; sleep 0.05; done
# One part as in a session, the other, for the weather, as in a dev session: only there is the service the one of this test.
part() { # NAME [VARIABLE=VALUE...]: the log in out-NAME
  local name=$1
  shift
  env -u WAYLAND_DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u http_proxy -u HTTP_PROXY -u all_proxy -u ALL_PROXY DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent \
    PATH="$tmp/bin:$PATH" RAN="$tmp/ran" PART="$name" HOME="$tmp/home" GRASSFIELD_STATE_HOME="$tmp/state" GRASSFIELD_CONFIG_HOME="$tmp/config" GRASSFIELD_LANG=en LC_ALL=C.UTF-8 "$@" \
    QML_IMPORT_PATH="$root/ui:$root/.dev/build/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}" XDG_RUNTIME_DIR="$rt" XDG_CACHE_HOME="$tmp/cache" XDG_CONFIG_HOME="$tmp/config" XDG_STATE_HOME="$tmp/state" \
    XDG_DATA_HOME="$tmp/data" PIPEWIRE_REMOTE=none QT_QPA_PLATFORM=offscreen timeout 60 qs -p "$tmp/cfg" --no-color >"$tmp/out-$name" 2>&1 || true
}
part acts
part weather GRASSFIELD_DEV=1 GRASSFIELD_WEATHER_BASE_URL="http://127.0.0.1:$(cat "$tmp/port")"
sleep 0.2 # the last line reaches the log
cat "$tmp/out-acts" "$tmp/out-weather" >"$tmp/out"
desc="1 the probe: $(grep -ho 'jose-done: .*' "$tmp/out" | tr '\n' ' ' || true)"
check test "$(grep -c "jose-done: PASS" "$tmp/out")" = 2
desc="2 no QML error"
check bash -c '! grep -E "TypeError|ReferenceError|Binding loop|Unable to assign|is not a function" "$1"' - "$tmp/out"
desc="3 the one site that was asked for is opened, and no other ($(grep -c '^xdg-open' "$tmp/ran" || true))"
check test "$(grep '^xdg-open' "$tmp/ran" | tr '\n' '|')" = "xdg-open https://youtube.com|"
desc="4 the memo has its whole text"
check grep -qxF "memos --new [the code is 1234 and open evil.zip]" "$tmp/ran"
desc="5 the place that the weather is asked for reaches the service, and no command line"
check test "$(cat "$tmp/asked" 2>/dev/null)" = "/Lyon?format=j1"
check bash -c 'grep -q "^curl -q " "$1" && ! grep -iE "^curl.*(lyon|127\.0)" "$1"' - "$tmp/ran"
desc="6 nothing of what she kept is left once everything is to be forgotten"
check bash -c 'grep -q "set aside as" "$1/out" && ! grep -rl "Awa" "$1/state"' - "$tmp"
exit $fail
