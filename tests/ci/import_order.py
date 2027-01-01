#!/usr/bin/env python3
"""The order of the imports of the shell's QML files, which decides how long the session takes to start (ADR-0056, amendment 5).

  python3 -I tests/ci/import_order.py            check the tree, exit 1 on any file in another order
  python3 -I tests/ci/import_order.py --fix      put the imports in order (the lines are moved, never changed)
  python3 -I tests/ci/import_order.py --selftest the rule on fixed samples

Qt looks a type's name up in the imports from the last one to the first. A library (QtQuick, Quickshell, Grassfield.Ui) knows
its names; a folder of the shell is listed on the disk for each name it does not have, and Qt remembers at most 100 names of
a folder: past 100 files (shell/services has 240 with the compiled ones) it lists the whole folder again, for each name, in
each file. One start listed shell/platform and shell/services 6900 times, which was 44 % of the processor time of loading the
shell (measured 2026-12-28, Qt 6.12.1). So a name must be found before a folder that does not have it is asked:

  1. the shell's own folders (`import qs.<module>`, `import "<folder>"`) come before every library;
  2. among them qs.platform is the first and qs.services, which most names come from, the last;
  3. a file of shell/services that imports qs.platform names qs.services too: its own folder is otherwise asked after it.

An import with `as` and a JavaScript import are not looked names up in: they stay where they are. No name of a module of the
shell is also a name of a library the same file imports (checked on Qt 6.12.1 and Quickshell 0.3.0 when the rule came): the order
changes no meaning. The check goes on, since the library's type would now be the one that is read: a file of the shell that has the name
of a type of Grassfield.Ui, or of a library imported beside its folder as this computer has it installed, is refused. shell/security and security.qml are left alone: that process loads them by `qs:` addresses, which Qt never lists.
"""
import re
import subprocess
import sys
import tempfile
from pathlib import Path

IMPORT = re.compile(r"^\s*import\s+(\S+)(.*)$")
FIRST, LAST = "qs.platform", "qs.services"


def is_folder(line):
    """A folder of the shell whose types the file uses by their bare names."""
    m = IMPORT.match(line)
    if not m or re.match(r"\s+as\s", m[2]):
        return False
    return m[1].startswith("qs.") or (m[1].startswith('"') and not re.search(r'\.m?js"$', m[1]))


def rank(line):
    name = IMPORT.match(line)[1]
    return 0 if name == FIRST else 2 if name == LAST else 1


def ordered(text, in_services):
    """The text with its imports in order."""
    lines = text.split("\n")
    at = []
    for i, line in enumerate(lines):
        if IMPORT.match(line):
            at.append(i)
        elif line.strip() and not re.match(r"\s*(//|/\*|\*|pragma\s)", line):
            break
    folders = [lines[i] for i in at if is_folder(lines[i])]
    names = {IMPORT.match(line)[1] for line in folders}
    if in_services and FIRST in names and LAST not in names:
        folders.append(f"import {LAST}")
    if not folders:
        return text
    rest = [line for i, line in enumerate(lines) if not (i in at and is_folder(line))]
    rest[at[0]:at[0]] = sorted(folders, key=rank)
    return "\n".join(rest)


def files():
    out = subprocess.run(["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "shell/*.qml"], stdout=subprocess.PIPE, check=True)
    for name in sorted(set(out.stdout.decode().split("\0"))):
        path = Path(name)
        if name and path.is_file() and path.parts[1] not in ("security", "security.qml"):
            yield path


UI = Path("ui/Grassfield/Ui/qmldir")


def shared(paths, qmldir):
    """The files of the shell that have the name of a type of Grassfield.Ui, or of a script that it gives a name to: both are read before a folder's."""
    names = {words[1] if words[0] in ("singleton", "internal") else words[0]
             for words in (line.split() for line in qmldir.splitlines()) if len(words) >= 2 and words[-1].endswith((".qml", ".js"))}
    assert "Tokens" in names or len(names) < 5, "no type read in " + str(UI)
    return sorted(str(path) for path in paths if path.stem in names)


INSTALLED = [Path("/usr/lib/qt6/qml")]


def exports(uri, roots, seen=None):
    """The names of the types of an installed module and of those it imports for its reader; none when it is not installed."""
    seen = set() if seen is None else seen
    if uri in seen:
        return set()
    seen.add(uri)
    names = set()
    for root in roots:
        folder = root / uri.replace(".", "/")
        qmldir = folder / "qmldir"
        if not qmldir.is_file():
            continue
        text = qmldir.read_text(encoding="utf-8")
        for words in (line.split() for line in text.splitlines()):
            if len(words) >= 3 and words[-1].endswith(".qml"):
                names.add(words[1] if words[0] == "singleton" else words[0])
            elif len(words) >= 2 and words[0] == "import":
                names |= exports(words[1], roots, seen)
        for types in folder.glob("*.qmltypes"):
            for found in re.finditer(r"exports: \[(.*?)\]", types.read_text(encoding="utf-8"), re.S):
                names |= {name.split("/")[-1].split()[0] for name in re.findall(r'"([^"]+)"', found[1])}
    return names


def beside(paths, shell, roots):
    """The types of the shell that a file reads beside a library with a type of that name: {type file: library}."""
    known, clashes = {}, {}
    for path in paths:
        lines = [IMPORT.match(line) for line in path.read_text(encoding="utf-8").split("\n") if IMPORT.match(line)]
        lines = [m for m in lines if not re.match(r"\s+as\s", m[2])]
        folders = [path.parent] + [shell.joinpath(*m[1].split(".")[1:]) for m in lines if m[1].startswith("qs.")]
        for uri in (m[1] for m in lines if not m[1].startswith(("qs.", '"'))):
            if uri not in known:
                known[uri] = exports(uri, roots)
            for folder in folders:
                for file in folder.glob("*.qml"):
                    if file.stem in known[uri]:
                        clashes[str(file)] = uri
    return clashes, {uri for uri, names in known.items() if names}


def selftest():
    sample = ("pragma Singleton\nimport QtQuick\nimport qs.services // why\nimport qs.lib\nimport qs.lock as Lock\nimport \"A.js\" as A\n"
              "import qs.platform\nimport \"model\"\nimport Quickshell\n\n// A comment\nItem {\n    text: \"import qs.x\"\n}\n")
    want = ("pragma Singleton\nimport qs.platform\nimport qs.lib\nimport \"model\"\nimport qs.services // why\nimport QtQuick\nimport qs.lock as Lock\n"
            "import \"A.js\" as A\nimport Quickshell\n\n// A comment\nItem {\n    text: \"import qs.x\"\n}\n")
    assert ordered(sample, False) == want, ordered(sample, False)
    assert ordered(want, False) == want and ordered(want, True) == want
    own = "import QtQuick\nimport qs.platform\nItem {}\n"
    assert ordered(own, False) == "import qs.platform\nimport QtQuick\nItem {}\n"
    assert ordered(own, True) == "import qs.platform\nimport qs.services\nimport QtQuick\nItem {}\n"
    alone = "import QtQuick\nimport \"A.js\" as A\nItem {}\n"
    assert ordered(alone, True) == alone
    ui = "module X\nsingleton Mode 1.0 Mode.qml\nPushButton 1.0 PushButton.qml\ninternal Rim Rim.qml\nArt 1.0 Art.js\nclassname Plug\n"
    assert shared([Path("shell/a/Mode.qml"), Path("shell/a/Rim.qml"), Path("shell/a/Plug.qml"), Path("shell/a/Push.qml"), Path("shell/a/Art.qml")], ui) == ["shell/a/Art.qml", "shell/a/Mode.qml", "shell/a/Rim.qml"]
    with tempfile.TemporaryDirectory() as tmp:
        shell, lib = Path(tmp, "shell"), Path(tmp, "lib")
        for name, text in {"shell/dock/Dock.qml": "import qs.services\nimport Quick\nimport Named as N\nItem {}\n", "shell/services/Mode.qml": "", "shell/services/Mine.qml": "",
                           "shell/services/Named.qml": "", "lib/Quick/qmldir": "module Quick\nimport Core auto\n", "lib/Core/core.qmltypes": 'exports: ["Core/Mode 2.0"]',
                           "lib/Core/qmldir": "module Core\n", "lib/Named/qmldir": "module Named\nNamed 1.0 Named.qml\n"}.items():
            Path(tmp, name).parent.mkdir(parents=True, exist_ok=True)
            Path(tmp, name).write_text(text, encoding="utf-8")
        assert beside([shell / "dock/Dock.qml"], shell, [lib]) == ({str(shell / "services/Mode.qml"): "Quick"}, {"Quick"})
    print("PASS: import_order.py --selftest")


def main():
    if sys.argv[1:] == ["--selftest"]:
        return selftest()
    if sys.argv[1:] not in ([], ["--fix"]):
        sys.exit(__doc__)
    wrong = 0
    paths = list(files())
    count = len(paths)
    same = shared(paths, UI.read_text(encoding="utf-8"))
    clashes, compared = beside(paths, Path("shell"), INSTALLED)
    for name, library in sorted({**clashes, **dict.fromkeys(same, "Grassfield.Ui")}.items()):
        print(f"{name}: a type of {library} has this name, and it would be the one that is read: take another", file=sys.stderr)
    same = set(same) | set(clashes)
    for path in paths:
        text = path.read_text(encoding="utf-8")
        new = ordered(text, path.parts[1] == "services" and len(path.parts) == 3)
        if new == text:
            continue
        wrong += 1
        if sys.argv[1:]:
            path.write_text(new, encoding="utf-8")
        else:
            print(f"{path}: the imports are not in order; run `python3 -I tests/ci/import_order.py --fix`", file=sys.stderr)
    if sys.argv[1:]:
        print(f"{wrong} of {count} files put in order")
    elif wrong or same:
        sys.exit(f"FAIL: {wrong + len(same)} of {count} files")
    else:
        print(f"PASS: the imports of {count} files are in order; names compared with Grassfield.Ui and {len(compared)} installed libraries")


if __name__ == "__main__":
    main()
