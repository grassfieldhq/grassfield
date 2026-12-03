#!/usr/bin/env python3
"""Merge design-tokens.json (the direction change's new and changed tokens) into ui/tokens/tokens.json.

  python3 -I scripts/dev/apply-design-tokens.py ui/tokens/design-tokens.json ui/tokens/tokens.json [--except PATH,...]
  python3 ui/tools/gen-tokens.py

--except leaves the named leaves (dotted paths) as they are, for a token whose new value needs the component of a later lot.
Lot 1 ran it with `--except window.closeColor,window.minimizeColor,window.zoomColor`: those are the capsule's hover colours
(Terre and the accent, under a white glyph); while the traffic lights still draw a black glyph over them it would read 2.5:1,
under gate A2's 3:1, so they move in lot 2 with the capsule that draws them (docs/design-system.md § 14).

Leaves are {value, source}; a leaf of the overlay replaces the leaf at the same path, a new path is added. Nothing is removed:
the retired tokens (docs/design-system.md, section 15) go with the lots that stop reading them.

tokens.json keeps its layout: groups indented by two spaces, one leaf per line, so a merge shows as the leaves it changes
(`--selftest` checks that writing the file back unchanged gives the same bytes).
"""
import json
import re
import sys


def is_leaf(node):
    return isinstance(node, dict) and "value" in node


def merge(dst, src, skip=(), path=()):
    for key, value in src.items():
        here = path + (key,)
        if isinstance(value, dict) and not is_leaf(value):
            merge(dst.setdefault(key, {}), value, skip, here)
        elif ".".join(here) not in skip:
            dst[key] = value


MEMBER = re.compile(r'^ *("(?:[^"\\]|\\.)*"): (.*?),?$')


def written_leaves(text):
    """The text of each leaf as tokens.json writes it ({path tuple: JSON text}), so an unchanged leaf keeps its bytes
    (0.10 stays 0.10)."""
    found, path = {}, []
    for line in text.splitlines()[1:]:
        if line.strip() in ("}", "},"):
            path = path[:-1]
            continue
        m = MEMBER.match(line)
        if not m:
            continue
        key, rest = json.loads(m.group(1)), m.group(2)
        if rest == "{":
            path.append(key)
        else:
            found[tuple(path) + (key,)] = rest
    return found


def same(a, b):
    """Equal as JSON values, types included: Python's 1 == 1.0 == True would keep the old text of a value that changed type
    (an int that becomes a real changes the generated QML property's type). Key order of an object does not matter."""
    if type(a) is not type(b):
        return False
    if isinstance(a, dict):
        return a.keys() == b.keys() and all(same(a[k], b[k]) for k in a)
    if isinstance(a, list):
        return len(a) == len(b) and all(same(x, y) for x, y in zip(a, b))
    return a == b


def dumps(node, depth=0, path=(), written=None):
    """tokens.json's own layout: a leaf, or any non-object, on one line; an object of objects one member per line."""
    written = written or {}
    if not isinstance(node, dict) or is_leaf(node) or not node:
        old = written.get(path)
        if old is not None and same(json.loads(old), node):
            return old
        return json.dumps(node, ensure_ascii=False)
    pad = "  " * (depth + 1)
    items = [f"{pad}{json.dumps(k, ensure_ascii=False)}: {dumps(v, depth + 1, path + (k,), written)}" for k, v in node.items()]
    return "{\n" + ",\n".join(items) + "\n" + "  " * depth + "}"


def selftest(tokens_path):
    with open(tokens_path, encoding="utf-8") as f:
        text = f.read()
    assert dumps(json.loads(text), written=written_leaves(text)) + "\n" == text, "tokens.json does not round-trip through dumps()"
    tree = {"a": {"b": {"value": 1, "source": "x"}}}
    merge(tree, {"a": {"b": {"value": 2, "source": "y"}, "c": {"value": 3, "source": "z"}}})
    assert tree == {"a": {"b": {"value": 2, "source": "y"}, "c": {"value": 3, "source": "z"}}}
    merge(tree, {"a": {"b": {"value": 9, "source": "w"}, "d": {"value": 4, "source": "v"}}}, skip={"a.b"})
    assert tree["a"]["b"] == {"value": 2, "source": "y"} and tree["a"]["d"] == {"value": 4, "source": "v"}, "--except keeps a leaf"
    # A value that only changes type is written, not kept (1 -> 1.0, 0 -> false, 1 -> true); the same value keeps its text.
    for old, new in ((1, 1.0), (0, False), (1, True), ([1], [1.0])):
        text = '{\n  "g": {\n    "t": {"value": %s, "source": "x"}\n  }\n}' % json.dumps(old)
        assert dumps({"g": {"t": {"value": new, "source": "x"}}}, written=written_leaves(text)) != text, (old, new)
    kept = '{\n  "g": {\n    "t": {"value": 0.10, "source": "x"}\n  }\n}'
    assert dumps(json.loads(kept), written=written_leaves(kept)) == kept, "0.10 keeps its text"
    print("PASS: apply-design-tokens selftest")


def main():
    if sys.argv[1:2] == ["--selftest"]:
        selftest(sys.argv[2] if len(sys.argv) > 2 else "ui/tokens/tokens.json")
        return
    overlay_path, tokens_path = sys.argv[1], sys.argv[2]
    skip = set()
    if sys.argv[3:4] == ["--except"]:
        skip = {p for p in sys.argv[4].split(",") if p}
    with open(overlay_path, encoding="utf-8") as f:
        overlay = json.load(f)
    with open(tokens_path, encoding="utf-8") as f:
        text = f.read()
    tokens = json.loads(text)
    merge(tokens, overlay, skip)
    with open(tokens_path, "w", encoding="utf-8") as f:
        f.write(dumps(tokens, written=written_leaves(text)) + "\n")


if __name__ == "__main__":
    main()
