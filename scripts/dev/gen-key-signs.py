#!/usr/bin/env python3
"""Writes config/hypr/grassfield/keysigns.lua: what each key of the letter block gives, alone and with Shift, on every layout
that types Latin letters (xkeyboard-config, through libxkbcommon: what the compositor itself reads).

A shortcut is named by a sign ("-", "/") or by a place (the third digit key). The same key can be both on one keyboard and
neither on the next, and Hyprland has no way to ask at the time it reads its configuration. config/hypr/grassfield/keys.lua
chooses the keys with this table, and the shortcut list (ui/Grassfield/Ui/Bindings.js) names them as they are printed.

Run it when xkeyboard-config changes (Arch: python3 scripts/dev/gen-key-signs.py). tests/shell/key_layouts.py checks the keys the
session gets on every layout against libxkbcommon."""
import ctypes
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "config/hypr/grassfield/keysigns.lua"
LIST = pathlib.Path("/usr/share/X11/xkb/rules/base.lst")
# The X keycodes, in the order of the strings: the digits and the two keys after them, the three rows of letters, the key above Tab,
# the one beside Return, the one beside the left Shift, and the one before the right Shift (Brazil).
CODES = [*range(10, 22), *range(24, 36), *range(38, 49), 49, 51, *range(52, 62), 94, 97]
# A dead key shows the accent printed on it. Never a sign a shortcut is bound to: a dead key is not that sign.
DEAD = {"dead_grave": "`", "dead_acute": "´", "dead_circumflex": "^", "dead_tilde": "~", "dead_diaeresis": "¨", "dead_cedilla": "¸",
        "dead_abovering": "˚", "dead_caron": "ˇ", "dead_abovedot": "˙", "dead_ogonek": "˛", "dead_doubleacute": "˝", "dead_macron": "¯",
        "dead_breve": "˘", "dead_currency": "¤"}


class Names(ctypes.Structure):
    _fields_ = [(n, ctypes.c_char_p) for n in ("rules", "model", "layout", "variant", "options")]


class Xkb:
    """The few calls of libxkbcommon this needs."""

    def __init__(self):
        x = self.x = ctypes.CDLL("libxkbcommon.so.0")
        void, u32, integer, text = ctypes.c_void_p, ctypes.c_uint32, ctypes.c_int, ctypes.c_char_p
        for name, result, arguments in (
                ("xkb_context_new", void, [integer]),
                ("xkb_context_set_log_level", None, [void, integer]),
                ("xkb_keymap_new_from_names", void, [void, ctypes.POINTER(Names), integer]),
                ("xkb_keymap_unref", None, [void]),
                ("xkb_keymap_key_get_syms_by_level", integer, [void, u32, u32, u32, ctypes.POINTER(ctypes.POINTER(u32))]),
                ("xkb_keysym_get_name", integer, [u32, text, ctypes.c_size_t]),
                ("xkb_keysym_to_utf32", u32, [u32])):
            function = getattr(x, name)
            function.restype, function.argtypes = result, arguments
        self.context = x.xkb_context_new(0)
        x.xkb_context_set_log_level(self.context, 0)

    def keymap(self, layout, variant):
        names = Names(b"evdev", b"pc105", layout.encode(), variant.encode(), b"")
        return self.x.xkb_keymap_new_from_names(self.context, ctypes.byref(names), 0)

    def sym(self, keymap, code, level, group=0):
        found = ctypes.POINTER(ctypes.c_uint32)()
        count = self.x.xkb_keymap_key_get_syms_by_level(keymap, code, group, level, ctypes.byref(found))
        return found[0] if count == 1 else 0

    def name(self, sym):
        buffer = ctypes.create_string_buffer(64)
        self.x.xkb_keysym_get_name(sym, buffer, 64)
        return buffer.value.decode()

    def shown(self, sym):
        """The one character printed for a keysym, a space for none."""
        name = self.name(sym) if sym else ""
        if name.startswith("dead_"):
            return DEAD.get(name, " ")
        point = self.x.xkb_keysym_to_utf32(sym) if sym else 0
        return chr(point) if point > 32 and chr(point).isprintable() else " "


def offered():
    """(layout, variant) of every input source Settings offers (base.lst, as apps/settings/qml/Keyboard.js reads it)."""
    text, out, section = LIST.read_text(encoding="utf-8"), [], ""
    for line in text.splitlines():
        head = re.match(r"^!\s*(\w+)", line)
        if head:
            section = head[1]
        elif section == "layout" and (m := re.match(r"^\s+(\S+)\s+\S", line)) and m[1] != "custom":
            out.append((m[1], ""))
        elif section == "variant" and (m := re.match(r"^\s+(\S+)\s+([^:\s]+):", line)):
            out.append((m[2], m[1]))
    return out


def quoted(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main():
    xkb, rows = Xkb(), {}
    for layout, variant in offered():
        keymap = xkb.keymap(layout, variant)
        if not keymap:
            continue
        plain, shifted = ("".join(xkb.shown(xkb.sym(keymap, code, level)) for code in CODES) for level in (0, 1))
        xkb.x.xkb_keymap_unref(keymap)
        # A layout of another script is never the first of a session (input.lua, M.latin_first): no shortcut is read with it.
        if sum(letter in plain for letter in "abcdefghijklmnopqrstuvwxyz") >= 15:
            rows.setdefault((plain, shifted), []).append(layout + (":" + variant if variant else ""))
    lines = ["-- Generated by scripts/dev/gen-key-signs.py from xkeyboard-config: do not edit.",
             "-- What each key gives alone and with Shift, on every layout that types Latin letters: { layouts, alone, with Shift }, one",
             "-- character per key (a space: nothing to print) in the order of `codes` (X keycodes). Read by keys.lua, and as text by",
             "-- ui/Grassfield/Ui/Bindings.js (one row per line).",
             "return {", "codes = { " + ", ".join(map(str, CODES)) + " },"]
    lines += ["{ " + ", ".join(quoted(t) for t in (" ".join(names), *signs)) + " }," for signs, names in rows.items()]
    OUT.write_text("\n".join([*lines, "}", ""]), encoding="utf-8")
    print(f"{OUT.relative_to(ROOT)}: {sum(map(len, rows.values()))} layouts, {len(rows)} rows, {OUT.stat().st_size} bytes")


if __name__ == "__main__":
    sys.exit(main())
