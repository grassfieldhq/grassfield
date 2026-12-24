#!/usr/bin/env python3
"""What each Omarchy command Grassfield Store runs in Omarchy's terminal reaches, per supported Omarchy release (ADR-0080):
packaging/store/omarchy-setups.json, installed as /usr/share/grassfield/store/omarchy-setups.json and read by the Store
beside its catalog's own pins (ADR-0037 g).

  scripts/dev/omarchy-setup-pins.py --tree ROOT [--tree ROOT]...   write those releases (ROOT holds usr/bin, usr/share/omarchy)
  scripts/dev/omarchy-setup-pins.py --check [--tree ROOT]...       check the file, and those trees against it (no write)

A command's files: its own, then, transitively, each `omarchy-*` command it names and each file of Omarchy's folder it names
(`$OMARCHY_PATH/...`, `/usr/share/omarchy/...`; every file of a folder it names, Omarchy's bin/ and shell/ excepted: bin/ is
the path the commands come from, shell/ is named to call the running shell and stands as shell/shell.qml), and the helper a file
sources from its own folder. Only scripts name files, and their lines that are only comments
name nothing. A person reads the files of a release before its pins are
written: nothing the Store asks of them may sync the databases, download code or build from the AUR (omarchy-pkg-aur-add excepted,
the AUR's own command). Review: R12 (docs/specs/security.md)."""
import hashlib
import json
import os
import re
import sys

ROOT = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
FILE = os.path.join(ROOT, "packaging/store/omarchy-setups.json")
LOCKS = os.path.join(ROOT, "docs/upstream")
# The AUR's two commands, Get Flatpak's, and the recipes of the catalog's setups (grassfield-packages, catalog/).
COMMANDS = ["omarchy-pkg-add", "omarchy-pkg-aur-add", "omarchy-pkg-drop",
            "omarchy-install-browser", "omarchy-remove-browser",
            "omarchy-install-gaming-heroic", "omarchy-remove-gaming-heroic",
            "omarchy-install-gaming-steam", "omarchy-remove-gaming-steam"]
PATH = re.compile(r"[A-Za-z0-9_.+-]+(/[A-Za-z0-9_.+-]+){0,7}")
WORD = re.compile(r"(?<![\w.-])omarchy-[a-z0-9]+(?:-[a-z0-9]+)*(?![\w.-])")
NAMED = re.compile(r"(?:\$\{?OMARCHY_PATH\}?|/usr/share/omarchy)/([A-Za-z0-9_.+/-]+)")
SIBLING = re.compile(r"^\s*(?:source|\.)\s.*/([A-Za-z0-9_.+-]+\.sh)[\"']?\s*$", re.M)
FILES_MAX = 512


def fail(msg, code=2):
    print("omarchy-setup-pins: " + msg, file=sys.stderr)
    sys.exit(code)


def locks():
    """{newest migration: package version} of every supported release (its drift lock)."""
    out = {}
    for name in sorted(os.listdir(LOCKS)):
        if name.endswith(".lock"):
            text = open(os.path.join(LOCKS, name), encoding="utf-8").read()
            newest = re.search(r"^# omarchy-newest-migration ([0-9]+)$", text, re.M)
            version = re.search(r"^# omarchy-package (\S+)$", text, re.M)
            if newest and version:
                out[newest.group(1)] = version.group(1)
    return out


class Tree:
    def __init__(self, root):
        self.root = root

    def path(self, rel):
        return os.path.join(self.root, "usr", rel) if rel.startswith("bin/") else os.path.join(self.root, "usr/share/omarchy", rel)

    def names(self, rel):
        try:
            with open(self.path(rel), encoding="utf-8") as f:
                text = f.read()
        except UnicodeDecodeError:
            return set()
        if not text.startswith("#!") and not rel.endswith(".sh"):
            return set()  # data (a translation, a policy, a page) runs nothing
        text = "\n".join(line for line in text.split("\n") if not line.lstrip().startswith("#"))
        out = {"bin/" + w for w in WORD.findall(text) if os.path.isfile(self.path("bin/" + w))}
        for named in NAMED.findall(text):
            named = named.rstrip("/.")
            if named == "":
                continue
            full = self.path(named)
            if os.path.isfile(full):
                out.add(named)
            elif named == "shell":
                out.add("shell/shell.qml")
            elif os.path.isdir(full) and named != "bin":
                for folder, _, files in os.walk(full):
                    out.update(os.path.relpath(os.path.join(folder, f), self.path("")) for f in files)
        if not rel.startswith("bin/"):
            for name in SIBLING.findall(text):
                sibling = os.path.join(os.path.dirname(rel), name)
                if os.path.isfile(self.path(sibling)):
                    out.add(sibling)
        return out

    def closure(self, command):
        seen, todo = set(), ["bin/" + command]
        if not os.path.isfile(self.path(todo[0])):
            return None
        while todo:
            rel = todo.pop()
            if rel in seen:
                continue
            if not PATH.fullmatch(rel):
                fail("%s: %s is not a path the Store accepts" % (command, rel))
            seen.add(rel)
            if rel != "shell/shell.qml":
                todo += self.names(rel)
        return sorted(seen)

    def release(self, versions):
        folder = os.path.join(self.root, "usr/share/omarchy/migrations")
        newest = max((n[:-3] for n in os.listdir(folder) if re.fullmatch(r"[0-9]{1,20}\.sh", n)), key=int, default="")
        if newest not in versions:
            fail("%s: its newest migration %s.sh is in no drift lock (an Omarchy release Grassfield does not support yet)" % (self.root, newest))
        files, commands = {}, {}
        for command in COMMANDS:
            closure = self.closure(command)
            if closure is None:
                continue
            commands[command] = closure
            for rel in closure:
                with open(self.path(rel), "rb") as f:
                    files[rel] = hashlib.sha256(f.read()).hexdigest()
        if len(files) > FILES_MAX:
            fail("%s: %d files" % (self.root, len(files)))
        return {"omarchy": versions[newest], "commands": commands, "files": dict(sorted(files.items()))}


def problems(data, versions):
    out = []
    if data.get("version") != 1 or not isinstance(data.get("releases"), list):
        return ["not a version 1 file"]
    listed = [r.get("omarchy") for r in data["releases"]]
    for version in versions.values():
        if listed.count(version) != 1:
            out.append("the supported release %s is listed %d times" % (version, listed.count(version)))
    for release in data["releases"]:
        name = release.get("omarchy")
        files, commands = release.get("files", {}), release.get("commands", {})
        if name not in versions.values():
            out.append("%s is not a supported release" % name)
        used = set()
        for command, needs in commands.items():
            used.update(needs)
            if command not in COMMANDS or "bin/" + command not in needs:
                out.append("%s: %s does not name its own file" % (name, command))
        for required in ("omarchy-pkg-add", "omarchy-pkg-aur-add", "omarchy-pkg-drop"):
            if required not in commands:
                out.append("%s: %s is missing" % (name, required))
        if used != set(files):
            out.append("%s: the files and the commands' lists differ" % name)
        for rel, digest in files.items():
            if not PATH.fullmatch(rel) or ".." in rel.split("/") or not re.fullmatch(r"[0-9a-f]{64}", str(digest)):
                out.append("%s: %s" % (name, rel))
    return out


def main(argv):
    check, trees = "--check" in argv, []
    args = [a for a in argv if a != "--check"]
    while args:
        if args[0] != "--tree" or len(args) < 2:
            fail("usage: omarchy-setup-pins.py [--check] [--tree ROOT]...")
        trees.append(args[1])
        args = args[2:]
    if not check and not trees:
        fail("nothing to write: give --tree (or --check)")
    versions = locks()
    fresh = [Tree(t).release(versions) for t in trees]
    data = json.load(open(FILE, encoding="utf-8")) if os.path.exists(FILE) else {"version": 1, "releases": []}
    if check:
        found = problems(data, versions)
        for release in fresh:
            if release not in data["releases"]:
                found.append("%s: the tree differs from the file" % release["omarchy"])
        for p in found:
            print("FAIL: " + p)
        if not found:
            print("omarchy-setup-pins: ok (%s)" % ", ".join("%s: %d files" % (r["omarchy"], len(r["files"])) for r in data["releases"]))
        return 1 if found else 0
    names = {r["omarchy"] for r in fresh}
    data["releases"] = sorted([r for r in data["releases"] if r["omarchy"] not in names] + fresh, key=lambda r: [int(n) for n in re.findall(r"\d+", r["omarchy"])])
    with open(FILE + ".new", "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1, ensure_ascii=False)
        f.write("\n")
    os.replace(FILE + ".new", FILE)
    for r in fresh:
        print("omarchy-setup-pins: %s: %d files, %s" % (r["omarchy"], len(r["files"]), ", ".join("%s %d" % (c.removeprefix("omarchy-"), len(n)) for c, n in r["commands"].items())))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
