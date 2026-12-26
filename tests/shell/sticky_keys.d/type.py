"""Types keys on a keyboard made by libxkbcommon and compares what comes out (tests/shell/sticky_keys.sh)."""
import ctypes as c
import sys

xkb = c.CDLL("libxkbcommon.so.0")
pointer, u32 = c.c_void_p, c.c_uint32
for name, result, args in (
        ("xkb_context_new", pointer, [c.c_int]), ("xkb_keymap_new_from_names", pointer, [pointer, pointer, c.c_int]),
        ("xkb_state_new", pointer, [pointer]), ("xkb_state_key_get_utf32", u32, [pointer, u32]),
        ("xkb_state_update_key", c.c_int, [pointer, u32, c.c_int]), ("xkb_state_serialize_mods", u32, [pointer, c.c_int])):
    getattr(xkb, name).restype, getattr(xkb, name).argtypes = result, args
EFFECTIVE = 8  # XKB_STATE_MODS_EFFECTIVE
KEYS = {"shift": 50, "rshift": 62, "ctrl": 37, "rctrl": 105, "alt": 64, "altgr": 108, "super": 133, "rsuper": 134, "a": 38, "e": 26}
SHIFT, CTRL, ALT, SUPER = 0x1, 0x4, 0x8, 0x40


class Names(c.Structure):
    _fields_ = [(k, c.c_char_p) for k in ("rules", "model", "layout", "variant", "options")]


def keyboard(layout, options):
    names = Names(None, None, layout.encode(), None, options.encode())
    keymap = xkb.xkb_keymap_new_from_names(xkb.xkb_context_new(0), c.byref(names), 0)
    if not keymap:
        sys.exit(f"FAIL: no keymap for {layout} with {options}")
    return xkb.xkb_state_new(keymap)


def typed(layout, options, keys):
    """[(character, modifiers)] of the letters of `keys`; "+shift" holds a key down, "-shift" lets it go."""
    state, out = keyboard(layout, options), []
    for key in keys.split():
        if key[0] in "+-":
            xkb.xkb_state_update_key(state, KEYS[key[1:]], int(key[0] == "+"))
            continue
        code = KEYS[key]
        if len(key) == 1:
            out.append((chr(xkb.xkb_state_key_get_utf32(state, code)), xkb.xkb_state_serialize_mods(state, EFFECTIVE)))
        xkb.xkb_state_update_key(state, code, 1)
        xkb.xkb_state_update_key(state, code, 0)
    return out


STICKY = "grassfield:sticky_keys"
fail = 0


def check(what, got, want):
    global fail
    fail += got != want
    print(("PASS: " if got == want else f"FAIL (got {got}, want {want}): ") + what)


def letters(*args):
    return "".join(ch for ch, _ in typed(*args))


def mods(*args):
    return [m for _, m in typed(*args)]


xkb.xkb_context_include_path_get.restype, xkb.xkb_context_include_path_get.argtypes = c.c_char_p, [pointer, c.c_uint]
context = xkb.xkb_context_new(0)
xkb.xkb_context_num_include_paths.argtypes = [pointer]
if not any(b"/packaging/xkb/" in xkb.xkb_context_include_path_get(context, i) for i in range(xkb.xkb_context_num_include_paths(context))):
    print("SKIP: this libxkbcommon reads no extension folders (before 1.13)")
    sys.exit(0)
for layout, a, capital in (("us", "a", "A"), ("fr", "q", "Q")):
    for options in (STICKY, "omarchy:shift_caps_compose," + STICKY, "compose:caps," + STICKY):
        name = f"{layout} [{options}]"
        for shift in ("shift", "rshift"):
            check(f"{name}: {shift} let go holds for one key", letters(layout, options, f"{shift} a a"), capital + a)
        check(f"{name}: twice holds until a third press", letters(layout, options, "shift shift a a shift a"), capital * 2 + a)
        check(f"{name}: held down it works as always", letters(layout, options, "+shift a a -shift a"), capital * 2 + a)
        for key, mask in (("ctrl", CTRL), ("rctrl", CTRL), ("alt", ALT), ("super", SUPER), ("rsuper", SUPER)):
            check(f"{name}: {key} holds for one key", mods(layout, options, f"{key} a a"), [mask, 0])
        check(f"{name}: two keys add up", mods(layout, options, "super shift a a"), [SUPER | SHIFT, 0])
check("fr: AltGr holds for one key", letters("fr", STICKY, "altgr e e"), "€e")
check("us: the right Alt is Alt", mods("us", STICKY, "altgr a a"), [ALT, 0])
check("without the option nothing holds", letters("fr", "compose:caps", "shift a altgr e"), "qe")
sys.exit(1 if fail else 0)
