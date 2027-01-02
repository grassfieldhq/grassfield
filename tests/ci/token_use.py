#!/usr/bin/env python3
"""Every token of ui/tokens/tokens.json is read by something: QML, C++, a script, a generator, a test, or another token's ref
(docs/design-system.md: a value with no reader is a rule nobody draws). UI audit of January 2027, VQ-103.

  python3 -I tests/ci/token_use.py [--selftest]

A token counts as read when its name is written somewhere outside the docs, the token files and what gen-tokens.py generates from them: in
QML's form (Tokens.controlToolIconSize), in the plugin's (kControlToolIconSize), in a shell file's (cursor_busy_track, plymouth_field_width),
as its path ("mist.grainDark", mist["grainTile"]), or as the ref of another token. Groups whose tokens are read by a name put together at run time are in
COMPOSED, each with the file that does it. Exit 0 ok, 1 a token nobody reads."""
import json
import re
import subprocess
import sys

COMPOSED = {
    "artwork.": "ui/Grassfield/Ui/Artwork.js",
    "jose.scarf": "ui/Grassfield/Ui/Scarves.js",
    "memos.": "apps/memos/qml/MemoLogic.js",
    "color.": "ui/Grassfield/Ui/Appearance.qml",
}
GENERATED = re.compile(r"Tokens\.hpp$|branding/cursors/tokens\.sh$|packaging/plymouth/tokens\.sh$|ui/Grassfield/Ui/Tokens\.qml$|^docs/|^ui/tokens/|^CHANGELOG")
TEXT = re.compile(r"\.(qml|js|mjs|cpp|cc|hpp|h|py|sh|lua|in|frag|vert)$")
SELF = "tests/ci/token_use.py"


def leaves(node, path):
    if isinstance(node, dict) and "value" in node:
        yield path
    elif isinstance(node, dict):
        for name, child in node.items():
            yield from leaves(child, path + [name])


def forms(path):
    cap = [p[0].upper() + p[1:] for p in path]
    camel = path[0] + "".join(cap[1:])
    snake = re.sub(r"(?<=[a-z0-9])([A-Z])", r"_\1", camel).lower()
    out = {camel, "k" + "".join(cap), snake, snake.upper()}
    if path[0] == "boot":
        out.add("plymouth_" + snake[len("boot_"):])
    return out


def unread(tokens, code):
    words = set(re.findall(r"\w+", code))
    dotted = set(re.findall(r"\b\w+(?:\.\w+)+\b", code)) | {"%s.%s" % m for m in re.findall(r'(\w+)(?:"\])?\["(\w+)"\]', code)}
    refs = set(re.findall(r'"ref": "([^"]+)"', json.dumps(tokens)))
    out = []
    for path in leaves({k: v for k, v in tokens.items() if isinstance(v, dict)}, []):
        dot = ".".join(path)
        if not (forms(path) & words or dot in dotted or dot in refs or any(dot.startswith(c) for c in COMPOSED)):
            out.append(dot)
    return out


def sources():
    files = subprocess.run(["git", "ls-files"], capture_output=True, text=True, check=True).stdout.splitlines()
    return [f for f in files if TEXT.search(f) and not GENERATED.search(f) and f != SELF]


def selftest():
    def leaf(**kw):
        return {"value": 1, "source": "s", **kw}
    tokens = {"version": 1, "a": {"oneSize": leaf(), "two": leaf(), "three": leaf(ref="a.four"), "four": leaf(), "five": leaf(), "six": leaf(), "seven": leaf()},
              "boot": {"fieldWidth": leaf()}, "jose": {"scarfPink": leaf()}}
    code = 'Tokens.aOneSize kATwo plymouth_field_width "a.five" a.sixth tokens["a"]["seven"] Tokens.aThreeMore aThree'
    got = unread(tokens, code)
    ok = got == ["a.six"]
    print("token_use selftest: %s" % ("ok" if ok else "FAIL: %s, expected ['a.six']" % got))
    return 0 if ok else 1


def main(argv):
    if argv == ["--selftest"]:
        return selftest()
    with open("ui/tokens/tokens.json", encoding="utf-8") as f:
        tokens = json.load(f)
    parts = []
    for path in sources():
        try:
            with open(path, encoding="utf-8", errors="ignore") as f:
                parts.append(f.read())
        except FileNotFoundError:  # removed in the working tree, still in the index
            continue
    for prefix, reader in COMPOSED.items():
        with open(reader, encoding="utf-8") as f:
            if not re.search(r"\b([tT]okens|T)\s*\[|[tT]okens\.color", f.read()):
                print("FAIL: token_use: %s no longer reads the %s* tokens by a composed name" % (reader, prefix))
                return 1
    dead = unread(tokens, "\n".join(parts))
    for dot in dead:
        print("FAIL: token_use: %s is read by nothing: remove it, or use it" % dot)
    if not dead:
        print("token_use: every token is read")
    return 1 if dead else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
