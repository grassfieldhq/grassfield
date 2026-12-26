#!/usr/bin/env python3
"""The session's keys on every keyboard layout Settings offers (ADR-0098, amendment of 2026-12-25; audit A3-03, A3-04, A3-05, A3-08,
A3-18, A3-21, A7-17, A11-42).

config/hypr/grassfield's bindings.lua and forwarding.lua run in a plain Lua interpreter against a stub of Hyprland's `hl`, for each layout;
the keys are then pressed the way Hyprland 0.57 matches them (a letter or a sign: the keysym the key gives without Shift, on the first
layout, or on the one in use with input.resolve_binds_by_sym; "code:N": the place; every bind that matches runs), with libxkbcommon
saying what each key gives. Checked:
  - one press does one thing: no two actions on one key;
  - every action can be reached, on the sign printed on the keyboard where it has one;
  - the application receives the digit or the sign, as the keyboard types it, and never an accented letter;
  - with two layouts the shortcuts follow the one in use.
It also keeps tests/unit/data/binds.json, what `hyprctl binds -j` answers in that session on a French and on a US keyboard (the shortcut
list's tests read it): `key_layouts.py --write` makes it again after a change of the binds.
Needs lua and libxkbcommon."""
import collections
import ctypes
import importlib.util
import json
import pathlib
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("signs", ROOT / "scripts/dev/gen-key-signs.py")
signs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(signs)

# The layouts a person of the countries Grassfield speaks to has: everything must be right on each. The others are checked too; what
# they may miss is listed in MAY_MISS.
MAIN = ["fr", "fr:oss", "fr:azerty", "fr:bepo", "fr:mac", "be", "ch:fr", "ch", "de", "at", "es", "latam", "it", "pt", "br", "ca", "ca:eng", "us",
        "us:intl", "us:dvorak", "us:colemak", "gb", "ie", "nl", "se", "no", "dk", "fi", "pl", "cz", "hu", "tr", "cm:azerty", "cm", "dz", "ma:french", "sn"]

FIXTURE = ROOT / "tests/unit/data/binds.json"

LUA = r"""
package.path = arg[1] .. "/config/hypr/?.lua;" .. package.path
local layouts = {}
for line in io.lines() do layouts[#layouts + 1] = line end
local function quote(s) return '"' .. tostring(s):gsub('[\\"]', "\\%0"):gsub("\n", " ") .. '"' end
for _, line in ipairs(layouts) do
  local kb_layout, kb_variant = line:match("^(%S+)|(%S*)$")
  for name in pairs(package.loaded) do if name:find("^grassfield%.") then package.loaded[name] = nil end end
  local binds, sent, config = {}, {}, {}
  local function proxy(path)
    return setmetatable({}, { __index = function(_, k) return proxy(path .. "." .. k) end,
                              __call = function(_, ...) return { dsp = path, args = { ... } } end })
  end
  hl = setmetatable({
    bind = function(keys, d, opts) binds[#binds + 1] = { keys = keys, d = d, opts = opts or {} } end,
    dispatch = function(d) sent[#sent + 1] = d end,
    timer = function() end,
    config = function(c) if c.input and c.input.resolve_binds_by_sym then config.by_sym = true end end,
    get_config = function(k) if k == "input.kb_layout" then return kb_layout elseif k == "input.kb_variant" then return kb_variant end end,
    get_active_window = function() return { class = "org.kde.kate" } end,
    get_layers = function() return { { mapped = true } } end,
  }, { __index = function() return function() end end })
  hl.dsp = proxy("dsp")
  require("grassfield.input")
  require("grassfield.bindings")
  require("grassfield.forwarding")
  require("grassfield.system")
  local out = {}
  for _, b in ipairs(binds) do
    -- Each bind is pressed alone (a place that yields to a sign runs when none did).
    sent = {}
    local d = b.d
    if type(d) == "function" and not b.opts.release then d() d = sent[1] end
    local what, mods, key = "", "", ""
    if type(d) == "table" and d.dsp then
      local a = d.args[1]
      what = d.dsp
      if type(a) == "table" then mods, key = a.mods or "", a.key or "" else what = what .. " " .. tostring(a) end
    end
    out[#out + 1] = "{" .. '"keys":' .. quote(b.keys) .. ',"about":' .. (b.opts.description and quote(b.opts.description) or "null") .. ',"what":' .. quote(what)
      .. ',"mods":' .. quote(mods) .. ',"key":' .. quote(key) .. ',"release":' .. tostring(b.opts.release == true)
      .. ',"locked":' .. tostring(b.opts.locked == true) .. ',"repeat":' .. tostring(b.opts.repeating == true) .. ',"mouse":' .. tostring(b.opts.mouse == true) .. "}"
  end
  print('{"by_sym":' .. tostring(config.by_sym == true) .. ',"binds":[' .. table.concat(out, ",") .. "]}")
end
"""

fail = 0


def check(ok, name, detail=""):
    global fail
    print(("PASS: " if ok else "FAIL: ") + name + ("" if ok or not detail else "\n      " + str(detail)[:1500]))
    fail |= not ok


class Board:
    """What the keys of a layout list give, by libxkbcommon."""

    def __init__(self, xkb, sources):
        layout, variant = ",".join(s.split(":")[0] for s in sources), ",".join((s.split(":") + [""])[1] for s in sources)
        self.xkb, self.keymap = xkb, xkb.keymap(layout, variant)
        self.spec = f"{layout}|{variant}"
        self.signs = {(g, lv): {} for g in range(len(sources)) for lv in (0, 1)}
        self.names = {g: {} for g in range(len(sources))}
        for (group, level), row in self.signs.items():
            for code in range(9, 256):
                sym = xkb.sym(self.keymap, code, level, group)
                if sym:
                    row[code] = xkb.shown(sym)
                    if level == 0:
                        self.names[group][code] = xkb.name(sym).lower()

    def codes(self, name, group):
        return [c for c, n in self.names[group].items() if n == name.lower()]


def pressed(binds, board, group):
    """{(modifiers, code): [bind]}, as Hyprland matches a press with layout `group` deciding for the signs."""
    out = collections.defaultdict(list)
    for b in binds:
        *mods, key = [t.strip() for t in b["keys"].split("+")]
        if b["release"] or key.startswith(("mouse", "switch", "XF86")):
            continue
        for code in [int(key[5:])] if key.startswith("code:") else board.codes(key, group):
            out[frozenset(m.upper() for m in mods), code].append(b)
    return out


def answered(binds):
    """`hyprctl binds -j` for these binds (the fields the list reads)."""
    masks, out = {"SHIFT": 1, "CTRL": 4, "ALT": 8, "SUPER": 64}, []
    for b in binds:
        *mods, key = [t.strip() for t in b["keys"].split("+")]
        code = int(key[5:]) if key.startswith("code:") else 0
        out.append({"locked": b["locked"], "mouse": b["mouse"], "release": b["release"], "repeat": b["repeat"], "has_description": b["about"] is not None,
                    "modmask": sum(masks[m.upper()] for m in mods), "submap": "", "key": "" if code else key, "keycode": code,
                    "description": b["about"] or ""})
    return out


def typed(b, board):
    """What the application reads of a forwarded key: the sign it gives on the first layout, with Shift when it is sent."""
    level = 1 if "SHIFT" in b["mods"] or "MOD2" in b["mods"] else 0  # NumLock gives a keypad key its digit
    key = b["key"]
    if key.startswith("code:"):
        return board.signs[0, level].get(int(key[5:]), "")
    names = {"minus": "-", "equal": "=", "plus": "+", "comma": ","}
    return names.get(key, key)


def action(b):
    return b["what"] + " " + b["mods"] + " " + b["key"]


def main():
    if not shutil.which("lua"):
        print("SKIP: no Lua interpreter")
        return 0
    xkb = signs.Xkb()
    table = (ROOT / "config/hypr/grassfield/keysigns.lua").read_text(encoding="utf-8")
    known = {n for line in table.splitlines() if line.startswith('{ "') for n in line.split('"')[1].split()}
    offered = [l + (":" + v if v else "") for l, v in signs.offered()]
    singles = [n for n in dict.fromkeys(MAIN + [o for o in offered if o in known]) if n in known]
    pairs = [("fr", "us"), ("us", "fr"), ("de", "us"), ("fr", "de"), ("ch:fr", "de"), ("fr", "fr:bepo"), ("fr", "ru"), ("us", "ru")]
    boards = [Board(xkb, [s]) for s in singles] + [Board(xkb, list(p)) for p in pairs]
    ran = subprocess.run(["lua", "-e", "arg={[1]=" + json.dumps(str(ROOT)) + "}\n" + LUA], input="\n".join(b.spec for b in boards) + "\n",
                         capture_output=True, text=True, check=False, env={"PATH": "/usr/bin:/bin", "HOME": "/nonexistent", "GRASSFIELD_SESSION": "1"})
    check(ran.returncode == 0, "the bindings load for every layout", ran.stderr)
    if ran.returncode:
        return 1
    results = [json.loads(line) for line in ran.stdout.splitlines()]
    missing = [m for m in MAIN if m not in known]
    check(not missing or set(missing) <= {"latam", "sn", "ie"}, "the main layouts are in the table", missing)

    fixture = json.dumps({n: answered(results[singles.index(n)]["binds"]) for n in ("fr", "us")}, indent=0, ensure_ascii=False) + "\n"
    if "--write" in sys.argv:
        FIXTURE.write_text(fixture, encoding="utf-8")
    check(FIXTURE.is_file() and FIXTURE.read_text(encoding="utf-8") == fixture, "tests/unit/data/binds.json is this session's (key_layouts.py --write)")

    wanted = {b["about"] for b in results[singles.index("us")]["binds"] if b["about"] and not b["release"]}
    twice, lost, wrong, unsigned = collections.defaultdict(list), {}, collections.defaultdict(list), collections.defaultdict(list)
    for name, board, result in zip(singles, boards, results):
        keys = pressed(result["binds"], board, 0)
        for (mods, code), binds in keys.items():
            if len({action(b) for b in binds}) > 1 or len(binds) > 1:
                twice[name].append(f"{'+'.join(sorted(mods))}+[{code} {board.signs[0, 0].get(code)}]: " + " / ".join(b["keys"] + " " + str(b["about"]) for b in binds))
            for b in binds:
                if b["what"] != "dsp.send_key_state":
                    continue
                got, about = typed(b, board), b["about"] or ""
                if about == "Tab or view 1 to 9 in the application" and got not in "123456789" or about.startswith("Actual size") and got != "0":
                    wrong[name].append(f"{b['keys']} sends {got!r}")
                if about.startswith("Zoom out") and got not in ("-", "KP_Subtract") or about.startswith("Zoom in") and got not in ("=", "+", "KP_Add"):
                    wrong[name].append(f"{b['keys']} sends {got!r}")
        reached = {b["about"] for binds in keys.values() for b in binds}
        lost[name] = sorted(a for a in wanted - reached if "XF86" not in a and a not in media(results[0]["binds"]))
        # The nine numbers, one by one.
        for about, count in (("Tab or view 1 to 9 in the application", 9), ("Go to Desktop 1 to 9", 9), ("Move the window to Desktop 1 to 9", 9),
                             ("Bring plateau 1 to 4 forward", 4)):
            n = len({action(b) for binds in keys.values() for b in binds if b["about"] == about})
            if n != count:
                lost[name].append(f"{about}: {n}")
        # The sign printed on the keyboard does what the list says, typed as the keyboard types it.
        for sign, mods, about in (("-", "SUPER", "Zoom out in the application"), ("-", "SUPER ALT", "Zoom out"), ("+", "SUPER", "Zoom in in the application"),
                                  ("/", "SUPER", "Keyboard shortcuts")):
            held = set(mods.split())
            hits = [b["about"] for level in (0, 1) for code, s in board.signs[0, level].items() if s == sign and code in signs.CODES
                    for b in keys.get((frozenset(held | ({"SHIFT"} if level else set())), code), [])]
            # Shift with the third to sixth digit keys takes a screenshot; the sheet and the zoom keep Super+F1 and the keypad there.
            if about not in hits and not any(str(h).startswith("Screenshot") for h in hits) and any(s == sign for level in (0, 1) for s in board.signs[0, level].values()):
                unsigned[name].append(f"{mods}+{sign}")

    main_set = [m for m in MAIN if m in singles]
    show = lambda d, names: {n: d[n] for n in names if d.get(n)}
    check(not show(twice, singles), "one press does one thing on every layout", show(twice, singles))
    check(not show(lost, main_set), "every action has a key on the main layouts", show(lost, main_set))
    others = show(lost, [s for s in singles if s not in main_set and s not in MAY_MISS])
    check(not others, f"and on the others ({len(singles)} layouts, {len(MAY_MISS)} of them may miss one)", others)
    check(not show(wrong, singles), "the application receives the digit or the sign, never an accented letter", show(wrong, singles))
    check(not show(unsigned, main_set), "-, + and / work where they are printed, on the main layouts", show(unsigned, main_set))

    # Two layouts: the shortcut follows the one in use, and the application (which Hyprland gives the first layout while a key is
    # forwarded) receives that letter.
    bad = []
    for sources, board, result in zip(pairs, boards[len(singles):], results[len(singles):]):
        latin = all(s in known for s in sources)
        if result["by_sym"] != latin:
            bad.append(f"{sources}: resolve_binds_by_sym {result['by_sym']}")
        for group in range(len(sources) if latin else 1):
            keys = pressed(result["binds"], board, group)
            for letter in "acsz":
                for code in board.codes(letter, group):
                    hits = [b for b in keys[frozenset({"SUPER"}), code] if b["what"] == "dsp.send_key_state"]
                    if [typed(b, board).lower() for b in hits] != [letter]:
                        bad.append(f"{sources} with {sources[group]} in use: Super+{letter} sends {[typed(b, board) for b in hits]}")
    check(not bad, "with two layouts Super with a letter is the letter of the layout in use", bad)
    return fail


def media(binds):
    """Actions that only a media key has."""
    by = collections.defaultdict(list)
    for b in binds:
        by[b["about"]].append("XF86" in b["keys"] or "mouse:" in b["keys"])
    return {a for a, keys in by.items() if all(keys)}


# Variants whose letters or digits are where no key is left for one of the actions (each still has the menus and the pointer): the
# phonetic alphabets without Q and W, and the layouts for programmers and one-handed typing that put a sign on a digit's own key.
MAY_MISS = {"us:dvp", "pl:dvp", "fr:dvorak", "de:dvorak", "in:iipa", "lt:std", "lt:lekp", "lt:lekpa", "lt:ratise", "vn:fr", "pt:nativo-epo", "br:nativo-epo",
            "lv:ergonomic", "lk:us", "lt:ibm"}

if __name__ == "__main__":
    sys.exit(main())
