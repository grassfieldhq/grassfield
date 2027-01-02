#!/usr/bin/env python3
"""What a specification names exists: the files it points to, the tokens and settings it quotes, the shortcuts it gives
(CLAUDE.md section 4, "Specs move with the code"; audit of 2026-12-26, A7-23 and A7-38).

  python3 -I tests/ci/doc_refs.py            check, exit 1 on a hit
  python3 -I tests/ci/doc_refs.py --selftest the rules on fixed samples

Read: docs/specs/, docs/design-system.md (sections 14 and 15 left out: the record of the lots names what each one retired), and the pages a
newcomer follows (README, CONTRIBUTING, SECURITY, docs/install.md, docs/compat.md, docs/testing/, docs/legal/, docs/owner-setup/).

- A path between backticks that starts with a top-level directory of this repository exists, or is one git ignores (a build product); and so
  does the target of a relative link. In the compositor's own pages a path may start at compositor/.
- `group.name` between backticks, where `group` is a group of ui/tokens/tokens.json or of the settings schema, is a token or a setting.
- `SUPER + X` between backticks is a shortcut of config/hypr/grassfield/bindings.lua or system.lua.

A page may name what is gone, planned or somebody else's, if it says so in the same paragraph or table row (GONE below). NOT_OURS lists the
dotted names that belong to another program."""
import fnmatch
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PAGES = ("README.md", "CONTRIBUTING.md", "SECURITY.md", "compositor/README.md", "docs/design-system.md", "docs/compat.md", "docs/install.md",
         "docs/dev-themes.md")
FOLDERS = ("docs/specs/", "docs/legal/", "docs/owner-setup/", "docs/testing/")
# Dated records: they say what was true on their day.
DATED = re.compile(r"^docs/testing/(?:ui-audit-|finish-plan-|decisions-|user-reported-|f1-reference-gaps|runs/)")
GONE = re.compile(r"\b(?:gone|went|go with|retired?|removed?|deleted?|dropped|renamed?|replaced|former(?:ly)?|was the|used to|no longer|not built|"
                  r"proposed|planned|not kept|in no tree|names? (?:it|them|the keys)|requested name)\b|→", re.I)
NOT_OURS = {
    "Hyprland's events and actions": ["window.open", "window.openLate", "window.close", "window.destroy", "window.active", "window.activate", "window.urgent",
                                      "window.updateRules", "window.move"],
    "systemd's units": ["session.slice"],
    "polkit's and NetworkManager's names": ["settings.modify.system"],
    "properties and functions of the code (an id, not a token)": ["capture.constraint", "panel.restHeight", "panel.gutter", "material.blurActive",
                                                                "selection.allowToken"],
}
# Paths of this repository that somebody makes later.
LATER = {"tests/visual/baselines": "the captures the owner approves; none yet (docs/testing/visual.md)"}
OURS_NOT = {n for names in NOT_OURS.values() for n in names}
FILE = re.compile(r"\.(?:lua|json|conf|md|sh|qml|css|lock|d|py|js|cpp|hpp|h|xml|service|desktop|png|svg|toml|ini|list|txt|html)$")
TICKS = re.compile(r"`([^`\n]+)`")
LINK = re.compile(r"\]\(([^)#\s]+)(?:#[^)\s]*)?\)")
KEY = re.compile(r"SUPER(?: ?\+ ?[A-Za-z0-9_:^]+)+")


def paragraphs(text):
    """[(first line, text)]: blocks between blank lines, list items and table rows apart."""
    out, block, start = [], [], 1
    for number, line in enumerate(text.split("\n") + [""], 1):
        fresh = not line.strip() or re.match(r"\s*(?:[-*|]|\d+[a-z]?\.)\s?", line) or line.startswith("#")
        if fresh and block:
            out.append((start, "\n".join(block)))
            block = []
        if line.strip():
            if not block:
                start = number
            block.append(line)
    return out


def dotted(tree, path=()):
    for name, value in tree.items():
        here = path + (name,)
        yield ".".join(here)
        if isinstance(value, dict):
            inner = value.get("value", value)
            if isinstance(inner, dict):
                yield from dotted(inner, here)


def settings(schema, path=()):
    for name, value in (schema.get("properties") or {}).items():
        here = path + (name,)
        yield ".".join(here)
        for part in (value, value.get("items"), value.get("additionalProperties")):
            if isinstance(part, dict):
                yield from settings(part, here)


def combo(keys):
    return frozenset(k.strip().upper().replace("CONTROL", "CTRL") for k in keys.split("+"))


def shortcuts(root):
    found = set()
    for name in ("bindings.lua", "system.lua"):
        text = (root / "config/hypr/grassfield" / name).read_text(encoding="utf-8")
        found |= {combo(k) for k in re.findall(r'"((?:SUPER|CTRL|ALT|SHIFT)[^"]*\+[^"]*)"', text)}
    return found


def problems_in(page, text, known):
    """[(line, message)] of one page."""
    out = []
    for start, block in paragraphs(text):
        excused = GONE.search(block) is not None
        for m in TICKS.finditer(block):
            word, line = m.group(1), start + block.count("\n", 0, m.start())
            path = re.fullmatch(r"((?:%s)/[A-Za-z0-9_.@+/-]*?)/?(?::\d[\d:,-]*)?" % known["tops"], word)
            if path:
                base = path.group(1).rstrip("/")
                candidates = [base] + (["compositor/" + base] if "compositor" in page else [])
                if not excused and not any(c in known["files"] or c in known["dirs"] or c in LATER or known["ignored"](c) for c in candidates):
                    out.append((line, "`%s` is not in the repository" % word))
                continue
            name = re.fullmatch(r"([a-z][A-Za-z]*)(?:\.[A-Za-z0-9*]+)+", word)
            if name and name.group(1) in known["groups"] and not FILE.search(word) and word not in OURS_NOT and not excused:
                if word not in known["names"] and not ("*" in word and any(fnmatch.fnmatchcase(n, word) for n in known["names"])):
                    out.append((line, "`%s` is neither a token nor a setting" % word))
            elif KEY.fullmatch(word) and not excused and combo(word) not in known["keys"] and "mouse" not in word:
                out.append((line, "`%s` is not a shortcut of the session" % word))
        for m in LINK.finditer(block):
            target = m.group(1)
            if "://" in target or target.startswith(("mailto:", "../../")) or excused:
                continue
            where = (Path(page).parent / target).as_posix()
            parts = []
            for part in where.split("/"):
                parts = parts[:-1] if part == ".." else parts + ([part] if part not in (".", "") else [])
            where = "/".join(parts)
            if where not in known["files"] and where not in known["dirs"]:
                out.append((start + block.count("\n", 0, m.start()), "the link to %s leads nowhere" % target))
    return out


def know(root):
    listed = subprocess.check_output(["git", "-C", str(root), "ls-files", "--cached", "--others", "--exclude-standard"], text=True).splitlines()
    files = {f for f in listed if (root / f).exists() or (root / f).is_symlink()}
    dirs = {"/".join(f.split("/")[:i]) for f in files for i in range(1, f.count("/") + 1)}
    tokens = set(dotted(json.loads((root / "ui/tokens/tokens.json").read_text(encoding="utf-8"))))
    names = tokens | set(settings(json.loads((root / "config/schema/grassfield.schema.json").read_text(encoding="utf-8"))))

    def ignored(path):
        return subprocess.run(["git", "-C", str(root), "check-ignore", path, path + "/"], stdout=subprocess.DEVNULL, check=False).returncode == 0
    return {"files": files, "dirs": dirs, "tops": "|".join(sorted(re.escape(d) for d in dirs if "/" not in d)), "names": names,
            "groups": {n for n in names if "." not in n}, "keys": shortcuts(root), "ignored": ignored}


def pages(files):
    return sorted(f for f in files if f in PAGES or (f.startswith(FOLDERS) and f.endswith(".md") and not DATED.match(f)))


def selftest():
    known = {"files": {"shell/a.qml", "docs/x.md", "compositor/tests/T.cpp"}, "dirs": {"shell", "docs", "compositor", "compositor/tests"},
             "tops": "shell|docs|compositor|tests", "names": {"dock", "dock.size", "dock.layoutA"}, "groups": {"dock"},
             "keys": {combo("SUPER + CTRL + H")}, "ignored": lambda p: p.startswith("compositor/build")}
    cases = [
        ("docs/s.md", "See `shell/a.qml:12` and `shell/`.", 0), ("docs/s.md", "See `shell/b.qml`.", 1),
        ("docs/s.md", "`shell/b.qml` is gone.", 0), ("docs/s.md", "- `shell/b.qml` here\n- that one is gone", 1),
        ("docs/s.md", "`compositor/build/x.so`", 0), ("docs/specs/compositor.md", "`tests/T.cpp`", 0), ("docs/s.md", "`tests/T.cpp`", 1),
        ("docs/s.md", "`dock.size` `dock.layout*` `dock.lua`", 0), ("docs/s.md", "`dock.colour`", 1), ("docs/s.md", "`dock.colour`, retired", 0),
        ("docs/s.md", "`SUPER+CTRL+H` `SUPER + CTRL + H`", 0), ("docs/s.md", "`SUPER+N`", 1),
        ("docs/s.md", "[a](x.md) [b](https://x.org) [c](#d)", 0), ("docs/s.md", "[a](y.md)", 1),
    ]
    for page, text, expected in cases:
        got = problems_in(page, text, known)
        assert len(got) == expected, (page, text, got)
    print("doc_refs selftest: ok")


def main(argv):
    selftest()
    if "--selftest" in argv:
        return 0
    known, bad, count = know(ROOT), 0, 0
    for page in pages(known["files"]):
        text = (ROOT / page).read_text(encoding="utf-8")
        if page == "docs/design-system.md":
            head, rest = text.split("\n## 14.", 1)
            record, tail = rest.split("\n## 16.", 1)
            text = head + "\n" * (record.count("\n") + 2) + tail
        count += 1
        for line, message in problems_in(page, text, known):
            print("%s:%d: %s" % (page, line, message))
            bad += 1
    if count < 30:
        print("doc_refs: only %d pages found: the list of pages is wrong" % count)
        return 1
    print("doc_refs: %s" % ("%d problem(s)" % bad if bad else "%d pages: every file, token, setting and shortcut they name exists" % count))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
