#!/bin/sh
# emoji-insert.sh GLYPH: puts GLYPH on the clipboard for the shell to paste into the focused window (Emoji & Characters,
# ADR-0045 OC-3; docs/specs/clipboard.md ES-7), run by shell/services/Emoji.qml once the window the panel opened over is
# active again. wl-copy copies the glyph with `--sensitive` (the clipboard history does not record it, PV-1); the shell then
# sends Ctrl+V (Ctrl+Shift+V in a terminal, as ClipboardLogic.pasteRequest does): Shift+Insert pastes the primary selection in
# foot and Chromium, or nothing when the terminal's primary-paste is off. Without wl-copy, or when it fails, wtype types the
# glyph when it is installed; without either nothing is done. The first line of output says which ran: "copied", "typed" or
# "missing" (the shell writes the journal line). GLYPH is only ever an argument, never evaluated. tests/shell/emoji_insert.sh.
glyph=$1
[ -n "$glyph" ] || exit 2
if command -v wl-copy >/dev/null 2>&1 && wl-copy --type text/plain --sensitive -- "$glyph"; then
  echo copied
  exit 0
fi
if command -v wtype >/dev/null 2>&1; then
  echo typed
  exec wtype -- "$glyph"
fi
echo missing
