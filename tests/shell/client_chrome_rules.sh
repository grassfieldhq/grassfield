#!/usr/bin/env bash
# ADR-0015 session rules, offline (no session): the window rules S1-S3 of config/hypr/grassfield/windows.lua are accepted by
# this Hyprland (`--verify-config`), a misspelled match key is refused (negative control: the check can fail), and the tag name
# is the same in the rule, the shell (shell/overview/ClientChrome.js) and the spec (docs/specs/compositor.md, P1).
# Exit 0 when every check passes; the verify-config checks SKIP (printed) without a Hyprland binary.
set -uo pipefail

root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fails=0
check() { if [[ $2 == 0 ]]; then echo "PASS $1"; else echo "FAIL $1"; fails=1; fi; }

rules=$root/config/hypr/grassfield/windows.lua
tag=$(sed -n 's/^var TAG = "\(.*\)";$/\1/p' "$root/shell/overview/ClientChrome.js")
[[ -n $tag ]]
check "the shell names the tag ($tag)" $?
grep -q "tag = \"+$tag\"" "$rules"
check "the session rule sets the same tag" $?
grep -q "$tag" "$root/docs/specs/compositor.md"
check "the spec (plugin work item P1) uses the same tag" $?
# Hyprland blurs again, at every frame, what is behind a window that floats and has an alpha channel: here every window floats.
off=$(grep -vE '^ *--' "$rules" | grep 'no_blur = true')
on=$(grep -vE '^ *--' "$rules" | grep 'no_blur = false')
[[ $off == *'match = { class = ".*" }'* && $(wc -l <<<"$off") == 1 && $on == *'match = { xdg_tag = "^file-panel$" }'* &&
  $on == *'match = { class = "^org\\.grassfield\\.Memos$", xdg_tag = "^memo:.*~$" }'* && $(wc -l <<<"$on") == 2 ]]
check "no window has a blur behind it (opaque, and all of them float: report of 2026-12-28) but the portal's panels (the print sheet is drawn in Mist) and a translucent memo" $?
# S2: the maximize exemption is exactly the client-chrome matches (reviewer 2026-10-23: any xdg-tagged window was exempt):
# Grassfield's apps with an xdg tag, and the third-party list of GF-056 (ADR-0015 amendment 2026-10-25).
cc_class=$(sed -n 's/.*name = "gf-client-chrome", match = { class = "\([^"]*\)", xdg_tag = "\.+" }.*/\1/p' "$rules")
[[ -n $cc_class ]]
check "the client-chrome rule matches a class list and any xdg tag" $?
tp_class=$(sed -n 's/.*name = "gf-client-chrome-third-party", match = { class = "\([^"]*\)" }, tag = "+grassfield-client-chrome".*/\1/p' "$rules")
[[ $tp_class == '^('*')$' ]]
check "the third-party client-chrome rule matches a class list (GF-056)" $? "$tp_class"
tp_re=${tp_class//\\\\/\\}
okc=0
for id in md.obsidian.Obsidian org.gnome.Evince org.gnome.Nautilus sanaga com.anthropic.Claude grassfield-notes; do [[ $id =~ $tp_re ]] || okc=1; done
for id in sanaga-beta xsanaga com.anthropic.ClaudeHelper com_anthropic_Claude; do [[ $id =~ $tp_re ]] && okc=1; done
for id in chromium google-chrome google-chrome-beta chrome-example.com__-Default firefox org.mozilla.firefox; do [[ $id =~ $tp_re ]] && okc=1; done
check "the third-party list holds Obsidian, Evince, Nautilus, Sanaga (owner report on rc13) and Notes (audit of 2026-12-24); no longer Firefox (rc7 audit, ADR-0015 amendment 2026-11-08) nor Chromium and Google Chrome (their system title bar had no controls; amendment 2026-12-09), never an app window (chrome-<site>-Default)" $okc
# P9c (ADR-0015 amendment 2026-12-09): Chromium and Google Chrome carry the plugin's mark, not the client-chrome tag; the plugin
# gives them the tag only while their xdg request is client_side (core drawsOwnTitlebar, compositor/tests/ClientChromeTest.cpp).
csd_tag=$(sed -n 's/.*inline constexpr std::string_view kCsdTag = "\([^"]*\)";.*/\1/p' "$root/compositor/src/core/ClientChrome.hpp")
[[ -n $csd_tag && $csd_tag != "$tag" ]]
check "the plugin names a mark of its own for P9c ($csd_tag), not the client-chrome tag" $?
csd_class=$(sed -n 's/.*name = "gf-csd-chrome", match = { class = "\([^"]*\)" }, tag = "+'"$csd_tag"'" }).*/\1/p' "$rules")
[[ $csd_class == '^('*')$' ]]
check "the rule gf-csd-chrome puts that mark on a class list" $? "$csd_class"
csd_re=${csd_class//\\\\/\\}
okc=0
for id in chromium google-chrome google-chrome-beta brave-browser microsoft-edge vivaldi-stable helium; do [[ $id =~ $csd_re ]] || okc=1; done
for id in chrome-example.com__-Default brave-example.com__-Default chromium-browser firefox md.obsidian.Obsidian; do [[ $id =~ $csd_re ]] && okc=1; done
check "the mark goes to Chromium and the browsers built on it (A11-16), not to a web app's window nor another browser" $okc
if grep -v "^ *--" "$rules" | grep "gf-csd-chrome" | grep -q "tag = \"+$tag\""; then
  check "gf-csd-chrome never sets the client-chrome tag itself (it would withhold the capsule)" 1
else
  check "gf-csd-chrome never sets the client-chrome tag itself (it would withhold the capsule)" 0
fi
# Chromium's Picture in picture sets no app id and a localized title (ADR-0015 amendment 2026-12-09, measured nested in en,
# fr, de, es): no rule names it (a title list would miss every other language); the plugin marks it through the browser's
# connection (core csdChrome).
if grep -v "^ *--" "$rules" | grep -qiE "picture.?in.?picture|Bild im Bild|Imagen en imagen"; then
  check "no window rule names Picture in picture by its (localized) title" 1
else
  check "no window rule names Picture in picture by its (localized) title" 0
fi
grep -q "bool csdChrome(bool marked, bool noAppId, bool clientHasMarkedWindow);" "$root/compositor/src/core/ClientChrome.hpp"
check "the plugin marks a window without an app id of a marked client (core csdChrome)" $?
grep -q "$csd_tag" "$root/docs/specs/compositor.md"
check "the spec (plugin work item P9c) uses the same mark" $?
# Firefox keeps the maximize exemption (its own zoom control, when it draws its own frame), outside the tag list.
ff_inner='firefox|firefox_firefox|org\\.mozilla\\.firefox' # as written in the Lua source (escaped dots)
# Every Grassfield app that draws its own chrome (its main.cpp makes a ChromeTagger, apps/windowchrome.h) is in the rule,
# under each app id it gives itself; Glance alone has its own rule, which tags it client chrome (no plugin titlebar) while it
# keeps its decorations (integrator, PR #47: Activity Monitor showed two sets of lights; UI audit of 2026-12-12, O3: no more
# `decorate = false`). A missing app gets the plugin's titlebar over its toolbar.
cc_re=${cc_class//\\\\/\\}
glance_re=$(sed -n 's/.*name = "gf-glance", match = { class = "\([^"]*\)" }.*tag = "+grassfield-client-chrome".*/\1/p' "$rules")
glance_re=${glance_re//\\\\/\\}
ids=$(grep -l "ChromeTagger" "$root"/apps/*/src/main.cpp | xargs grep -h "setDesktopFileName" \
  | grep -o 'QStringLiteral("org\.grassfield\.[A-Za-z.]*")' | sed 's/QStringLiteral("\(.*\)")/\1/' | sort -u)
missing=""
for id in $ids; do
  [[ $id =~ $cc_re || ( -n $glance_re && $id =~ $glance_re ) ]] || missing+=" $id"
done
[[ -n $ids && -z $missing ]]
rc=$?
check "every Grassfield app drawing its own chrome is in the client-chrome rule ($(echo $ids | wc -w) ids)" $rc
[[ -n $missing ]] && echo "  missing:$missing"
! grep -v "^ *--" "$rules" | grep -v "gf-bare" | grep -q "decorate = false"
check "no window rule turns decorations off (Glance keeps its border, shadow and rim; UI audit of 2026-12-12, O3)" $?
[[ ! org.grassfield.NotAnApp =~ $cc_re ]]
check "negative control: an id outside the list does not match the rule" $?
cc_inner=${cc_class#^}; cc_inner=${cc_inner%\$}
tp_inner=${tp_class#^(}; tp_inner=${tp_inner%)\$}
csd_inner=${csd_class#^(}; csd_inner=${csd_inner%)\$}
grep -qF "name = \"gf-no-maximize-event\", match = { class = \"negative:^($cc_inner|$csd_inner|$tp_inner|$ff_inner)\$\", xdg_tag = \"negative:^terminal(-settings)?\$\" }, suppress_event = \"maximize\"" "$rules"
check "S2: every other class keeps the maximize suppression (negation of the lists, the Chromium mark's and Firefox), but the Terminal's own tag" $?
# ADR-0102: a Terminal started with an application id of its launcher's choice is known by its tag alone.
grep -qF "name = \"gf-client-chrome-terminal\", match = { xdg_tag = \"^terminal(-settings)?\$\" }, tag = \"+$tag\"" "$rules"
check "a window tagged terminal or terminal-settings draws its own chrome whatever its class (ADR-0102)" $?
grep -qF "name = \"gf-no-maximize-event-untagged\", match = { class = \"negative:^($csd_inner|$tp_inner|$ff_inner)\$\", xdg_tag = \"negative:.+\" }, suppress_event = \"maximize\"" "$rules"
check "S2: a window without an xdg tag, not in the third-party list or the Chromium mark's and not Firefox keeps the maximize suppression" $?
if grep -v "^ *--" "$rules" | grep 'suppress_event = "maximize"' | grep -v 'gf-no-maximize-event' | grep -q .; then
  check "S2: no other rule touches the maximize suppression" 1
else
  check "S2: no other rule touches the maximize suppression" 0
fi
# One radius for every window (ADR-0024 C-1): the info windows' rule and the third-party rule set decoration.rounding's.
radius=$(sed -n 's/^    rounding = \([0-9][0-9]*\),.*/\1/p' "$root/config/hypr/grassfield/looknfeel.lua" | head -n 1)
[[ -n $radius ]]
check "decoration.rounding is set (${radius:-none})" $?
grep -q "name = \"gf-client-chrome-info-rounding\".*xdg_tag = \"^info\\\$\".*rounding = $radius })" "$rules"
check "windows of role info get the one window radius ${radius:-?} (S3, ADR-0024)" $?
grep -q "name = \"gf-third-party-rounding\".*rounding = $radius })" "$rules"
check "third-party windows get the one window radius ${radius:-?} (ADR-0024 C-1)" $?
if grep -v "^ *--" "$rules" | grep "decorate *= *false" | grep -v "gf-glance\|gf-bare" | grep -q .; then
  check "no rule but Glance's and the bare window's (a drawing of its own: Chromium's bar) uses decorate = false (it drops the border and the shadow)" 1
else
  check "no rule but Glance's and the bare window's (a drawing of its own: Chromium's bar) uses decorate = false (it drops the border and the shadow)" 0
fi

hypr=$(command -v Hyprland || true)
if [[ -z $hypr ]]; then
  echo "SKIP verify-config: no Hyprland binary"
  exit $fails
fi
# Hyprland refuses to start without XDG_RUNTIME_DIR (a CI job, a cron run): it gets one of its own, and a scratch HOME so the
# user's own ~/.config/hypr files are not part of what is verified.
mkdir -p "$tmp/home" "$tmp/run" && chmod 700 "$tmp/run"
verify() { # <config dir> -> exit 0 when "config ok"
  HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" GRASSFIELD_CONFIG_DIR=$1 "$hypr" --verify-config --config "$1/session.lua" 2>&1 |
    sed -n '/Config parsing result/,$p' | grep -qx 'config ok'
}
verify "$root/config/hypr"
check "Hyprland --verify-config accepts the rules (S1-S3)" $?
cp -r "$root/config/hypr" "$tmp/hypr"
sed -i 's/xdg_tag = "\.+"/xdg_tagg = ".+"/' "$tmp/hypr/grassfield/windows.lua"
verify "$tmp/hypr"
[[ $? != 0 ]]
check "negative control: a misspelled match key is refused" $?
exit $fails
