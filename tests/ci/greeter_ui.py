#!/usr/bin/env python3
"""The login greeter's UI stays a login screen (ADR-0071): it authenticates one account through greetd and starts one fixed command.

  python3 -I tests/ci/greeter_ui.py             check packaging/greetd/ui
  python3 -I tests/ci/greeter_ui.py --selftest  the checks on planted mutants of the real files

packaging/greetd/ui is run by Quickshell as the `greeter` user (no home) under greetd. The same discipline as the SDDM theme
(tests/ci/login_themes.py), written for a Quickshell greeter:
  - exactly shell.qml, Login.qml, Login.js and GreeterScreen.qml; imports from a short list (QtQuick, Quickshell, Quickshell.Io,
    Quickshell.Wayland, Quickshell.Services.Greetd, Grassfield.I18n, Grassfield.Ui, Login.js);
  - no log call (console.*, print), file, network, URL, dynamic code, Loader, local storage or key handler but Escape;
  - one Process, in shell.qml, whose command is the one fixed argv `hyprctl switchxkblayout all <index>`; no execDetached;
  - Greetd: createSession once with the validated account, respond once with the held copy (emptied in the next statement),
    launch once with exactly ["/usr/lib/grassfield/greetd/login-session"], [], true; no other member but available, state and
    cancelSession; the one absolute path of the files is that command;
  - the typed password: one TextInput in Password echo mode (never assigned), read only by length, except in the one function
    that copies it once to a local, empties the field and gives the copy to Login.begin(); the held copy is assigned only that
    copy or "", emptied by every end of an attempt (Login.end: cancel, field emptied) and by the failure, error and launch
    handlers; Escape cancels; the field is read-only (not disabled) while busy.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
UI = ROOT / "packaging" / "greetd" / "ui"
FILES = {"shell.qml", "Login.qml", "Login.js", "GreeterScreen.qml"}
IMPORTS = {"QtQuick", "Quickshell", "Quickshell.Io", "Quickshell.Wayland", "Quickshell.Services.Greetd", "Grassfield.I18n",
           "Grassfield.Ui", '"Login.js"'}
GREETD_MEMBERS = {"available", "state", "createSession", "respond", "cancelSession", "launch"}
SESSION_CALL = '["/usr/lib/grassfield/greetd/login-session"], [], true'
FORBIDDEN = [
    (r"\bconsole\s*\.", "a log call"),
    (r"(?<![\w.])print\s*\(", "a log call"),
    (r"\bFileView\b", "a file"),
    (r"\bXMLHttpRequest\b", "a network or file request"),
    (r"\bQt\s*\.\s*openUrlExternally\b", "an external URL"),
    (r"\bLoader\b", "a Loader"),
    (r"\bQt\s*\.\s*(?:createComponent|createQmlObject|include)\b", "dynamic code"),
    (r"\bLocalStorage\b", "local storage"),
    (r"\bQt\s*\.\s*labs\b", "a Qt.labs module"),
    (r"\bexecDetached\b|\bQuickshell\s*\.\s*exec\b", "a command started outside the one Process"),
    (r"[\"'`](?:https?|ftp)://", "a network URL"),
    (r"file://", "a file URL"),
    (r"\bgetText\s*\(", "a read of the typed text"),
    (r"\b(?:displayText|preeditText)\b", "a read of the typed text"),
    (r"\bselectedText\b(?!Color)", "a read of the typed text"),
    (r"\.\s*(?:copy|cut)\s*\(\s*\)", "a copy of the typed text"),
    (r"\bKeys\s*\.(?!onEscapePressed\b)", "a key handler other than Escape"),
    (r"\bevent\s*\.\s*text\b", "a read of a typed key"),
    (r"\b(?:source|echoMode)\s*=(?!=)", "an assigned source or echo mode"),
    (r"\b(?:children|data|resources|contentChildren|contentData|activeFocusItem|focusItem|childAt)\b", "a walk of the object tree"),
]


def strip_comments(src):
    out, i, n = [], 0, len(src)
    while i < n:
        c = src[i]
        if c in "\"'`":
            j = i + 1
            while j < n and src[j] != c:
                j += 2 if src[j] == "\\" else 1
            out.append(src[i:j + 1])
            i = j + 1
        elif src.startswith("//", i):
            while i < n and src[i] != "\n":
                i += 1
        elif src.startswith("/*", i):
            j = src.find("*/", i + 2)
            i = n if j < 0 else j + 2
        else:
            out.append(c)
            i += 1
    return "".join(out)


def block_at(code, brace):
    """The text between the "{" at `brace` and its matching "}" (strings skipped)."""
    depth, i, n = 0, brace, len(code)
    while i < n:
        c = code[i]
        if c in "\"'`":
            j = i + 1
            while j < n and code[j] != c:
                j += 2 if code[j] == "\\" else 1
            i = j + 1
            continue
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return code[brace + 1:i]
        i += 1
    return code[brace + 1:]


def function_body(code, name):
    m = re.search(r"\bfunction\s+%s\s*\([^)]*\)\s*(?::\s*\w+\s*)?\{" % re.escape(name), code)
    return block_at(code, m.end() - 1) if m else None


def check(files):
    """Problems of the greeter given as {name: text}."""
    problems = []
    if set(files) != FILES:
        problems.append("greeter files are %s, expected %s" % (sorted(files), sorted(FILES)))
    code = {n: strip_comments(t) for n, t in files.items()}
    for name, src in code.items():
        for m in re.finditer(r"^\s*import\s+(\S+)", src, re.M):
            if m.group(1) not in IMPORTS:
                problems.append("%s imports %s" % (name, m.group(1)))
        for pattern, what in FORBIDDEN:
            if re.search(pattern, src):
                problems.append("%s: %s (%s)" % (name, what, pattern))
    js = code.get("Login.js", "")
    if re.search(r"^\s*\.import\b", js, re.M):
        problems.append("Login.js imports a module")
    shell = code.get("shell.qml", "")
    login = code.get("Login.qml", "")
    screen = code.get("GreeterScreen.qml", "")

    # One absolute path in the files: the session command (a "/" in a string that starts with it).
    paths = []
    for src in code.values():
        paths += re.findall(r"[\"'](/[^\"']*)[\"']", src)
    if paths != ["/usr/lib/grassfield/greetd/login-session"]:
        problems.append("absolute paths in the greeter are %s, expected only the session command" % paths)

    # The one Process: hyprctl switchxkblayout all <index>.
    for name, src in code.items():
        procs = len(re.findall(r"\bProcess\s*\{", src))
        if procs != (1 if name == "shell.qml" else 0):
            problems.append("%s has %d Process, expected %d" % (name, procs, 1 if name == "shell.qml" else 0))
    cmds = re.findall(r"\bcommand\s*[:=]\s*([^\n;]+)", shell)
    if cmds != ['["hyprctl", "switchxkblayout", "all", String(root.layoutIndex)]']:
        problems.append("shell.qml's Process commands are %s, expected the one fixed hyprctl switchxkblayout argv" % cmds)

    # Greetd: members, then each call once with its one argument.
    used = set()
    for name, src in code.items():
        used |= set(re.findall(r"\bGreetd\s*\.\s*(\w+)", src))
        if name != "Login.qml" and re.search(r"\bGreetd\b", src) and name != "Login.js":
            problems.append("%s names Greetd (only Login.qml talks to greetd)" % name)
    if used - GREETD_MEMBERS:
        problems.append("Greetd members used: %s (only %s)" % (sorted(used - GREETD_MEMBERS), sorted(GREETD_MEMBERS)))
    for member, arg in (("createSession", "root.user"), ("respond", "root.held"), ("launch", SESSION_CALL)):
        calls = re.findall(r"\bGreetd\s*\.\s*%s\s*\(([^)]*(?:\[[^\]]*\][^)]*)*)\)" % member, login)
        if len(calls) != 1 or calls[0].strip() != arg:
            problems.append("Greetd.%s is called as %s, expected once with (%s)" % (member, calls, arg))
    if not re.search(r"Greetd\s*\.\s*respond\s*\(\s*root\.held\s*\)\s*;\s*root\.held\s*=\s*\"\"\s*;", login):
        problems.append("the held copy is not emptied right after Greetd.respond")
    if len(re.findall(r"\bGreetd\s*\.\s*cancelSession\s*\(", login)) != 1:
        problems.append("Greetd.cancelSession is not called exactly once (in end())")

    # The held copy: assigned the local `secret` (begin) or "" only.
    for m in re.finditer(r"\bheld\s*=(?!=)\s*([^;]+);", login):
        if m.group(1).strip() not in ("secret", '""'):
            problems.append("the held copy is assigned %r (only the secret given to begin(), or \"\")" % m.group(1).strip())
    if not re.search(r"\bproperty\s+string\s+held\s*:\s*\"\"", login):
        problems.append("Login.held is not a string that starts empty")
    begin = function_body(login, "begin")
    if begin is None or len(re.findall(r"\bheld\s*=\s*secret\s*;", begin)) != 1:
        problems.append("begin() does not keep the password once as the held copy")
    end = function_body(login, "end")
    if end is None or not (re.search(r"\bheld\s*=\s*\"\"\s*;", end) and "Greetd.cancelSession()" in end
                           and re.search(r"clearCount\s*\+\+", end)):
        problems.append("end() does not empty the held copy, cancel the session and empty the field")
    if function_body(login, "cancel") is None or "root.end(" not in function_body(login, "cancel"):
        problems.append("cancel() does not end the attempt")
    for handler, needle in (("onAuthFailure", "root.end("), ("onError", "root.end("), ("onReadyToLaunch", 'root.held = ""')):
        body = function_body(login, handler)
        if body is None or needle not in body:
            problems.append("%s does not %s" % (handler, "end the attempt" if needle == "root.end(" else "empty the held copy"))
    if not re.search(r'root\.end\(action === "refuse-secret"', login):
        problems.append("a second secret prompt or a visible prompt does not end the attempt")
    if 'Logic.promptAction(responseRequired, echoResponse, root.held !== "")' not in login:
        problems.append("the prompt is not decided by Logic.promptAction with the held copy's presence")

    # The password field.
    if re.search(r"\b(?:TextField|TextEdit|TextArea)\s*\{", screen):
        problems.append("GreeterScreen.qml has a text input other than the password's TextInput")
    inputs = list(re.finditer(r"\bTextInput\s*\{", screen))
    if len(inputs) != 1:
        problems.append("GreeterScreen.qml has %d TextInput, expected one" % len(inputs))
        return problems
    body = block_at(screen, inputs[0].end() - 1)
    fid = re.search(r"^\s*id\s*:\s*(\w+)", body, re.M)
    if not re.search(r"\becho[Mm]ode\s*:\s*TextInput\s*\.\s*Password\b", body) or len(re.findall(r"\bechoMode\b", screen)) != 1:
        problems.append("the TextInput is not in Password echo mode (one binding)")
    if not re.search(r"\breadOnly\s*:\s*root\.login\.busy\b", body):
        problems.append("the TextInput is not read-only while the login is busy")
    if not fid:
        problems.append("the TextInput has no id")
        return problems
    fid = fid.group(1)
    for m in re.finditer(r"\b%s\b" % re.escape(fid), screen):
        if re.search(r"\bid\s*:\s*$", screen[:m.start()]):
            continue
        member = re.match(r"\s*\.\s*(\w+)", screen[m.end():])
        if not member or member.group(1) not in {"text", "forceActiveFocus", "activeFocus", "font"}:
            problems.append("the field is named as %r" % screen[m.start():m.end() + 12].split("\n")[0])
    reads = list(re.finditer(r"\b%s\s*\.\s*text\b(?!\s*\.\s*length\b)(?!\s*=[^=])" % re.escape(fid), screen))
    submit = function_body(screen, "submit")
    copy = re.search(r"\b(?:const|let|var)\s+(\w+)\s*=\s*%s\s*\.\s*text\s*;" % re.escape(fid), submit or "")
    start = screen.find(submit) if submit else -1
    if not copy or len(reads) != 1 or reads[0].start() != start + copy.start() + copy.group(0).index(fid):
        problems.append("the password (%s.text) is read %d time(s); expected once, copied to a local in submit()" % (fid, len(reads)))
        return problems
    secret = copy.group(1)
    after = submit[copy.end():]
    clear = re.search(r"\b%s\s*\.\s*text\s*=\s*\"\"\s*;" % re.escape(fid), after)
    begin_call = re.search(r"\broot\s*\.\s*login\s*\.\s*begin\s*\(\s*%s\s*\)\s*;" % re.escape(secret), after)
    if not clear or not begin_call or clear.start() > begin_call.start():
        problems.append("submit() does not empty the field before giving the copy to Login.begin")
    if len(re.findall(r"\b%s\b" % re.escape(secret), submit)) != 2 or len(re.findall(r"\.\s*begin\s*\(", screen)) != 1:
        problems.append("the local %s is used other than copied, and given once to Login.begin" % secret)
    if not re.search(r"function\s+onClearCountChanged\s*\([^)]*\)\s*(?::\s*\w+\s*)?\{[^}]*%s\s*\.\s*text\s*=\s*\"\"" % re.escape(fid), screen):
        problems.append("the field is not emptied when Login's clearCount changes")
    if not re.search(r"Keys\s*\.\s*onEscapePressed\s*:\s*root\.login\.cancel\(\)", screen):
        problems.append("Escape does not cancel")
    # Every `.text` read of the screen: the field's copy, length, a colour token, the layout button's and the clock's text.
    for m in re.finditer(r"\.\s*text\b", screen):
        before = screen[:m.start()]
        if re.search(r"\b(?:%s|clockText|layoutButton)\s*$" % re.escape(fid), before) or re.search(r"\bcolors\s*$", before):
            continue
        problems.append("a .text is read of something unexpected: %r" % screen[max(0, m.start() - 30):m.end()].split("\n")[-1])
    return problems


def load():
    return {p.name: p.read_text(encoding="utf-8") for p in sorted(UI.iterdir()) if p.is_file()} if UI.is_dir() else {}


def mutants(files):
    """(label, files) pairs, each one a bug the check must see."""
    def mut(name, old, new, label):
        text = files[name]
        assert old in text, "selftest: %r not in %s" % (old, name)
        copy = dict(files)
        copy[name] = text.replace(old, new, 1)
        return (label, copy)
    out = [
        mut("Login.qml", "/usr/lib/grassfield/greetd/login-session", "/usr/bin/foot", "another session command"),
        mut("Login.qml", "Greetd.launch([", "Greetd.launch(root.user, [", "a user-controlled command"),
        mut("Login.qml", 'Greetd.respond(root.held);\n                root.held = "";', "Greetd.respond(root.held);", "the held copy kept after answering"),
        mut("Login.qml", 'root.held = secret;', 'root.held = secret + "x";', "the held copy altered"),
        mut("Login.qml", 'root.held = "";\n            root.launchSession();', "root.launchSession();", "the held copy kept at launch"),
        mut("Login.qml", "root.end(Logic.failureText", "root.message = (Logic.failureText", "a failure that does not end the attempt"),
        mut("Login.qml", 'root.end(action === "refuse-secret"', 'root.message = (action === "refuse-secret"', "a refused prompt that does not end the attempt"),
        mut("Login.qml", "Greetd.createSession(root.user)", "Greetd.createSession(Quickshell.env(\"USER\"))", "another account"),
        mut("Login.qml", "root.clearCount++;", "", "an attempt that leaves the field filled"),
        mut("Login.qml", "root.held = secret;", "root.held = secret; console.log(secret);", "a logged password"),
        mut("GreeterScreen.qml", 'field.text = "";\n        root.login.begin(secret);', "root.login.begin(secret);\n        field.text = \"\";", "the field emptied after begin"),
        mut("GreeterScreen.qml", "root.login.begin(secret);", "root.login.begin(secret + field.text);", "a second read of the field"),
        mut("GreeterScreen.qml", "echoMode: TextInput.Password", "echoMode: TextInput.Normal", "the password shown"),
        mut("GreeterScreen.qml", "readOnly: root.login.busy || root.unavailable", "enabled: !root.login.busy", "a field that loses the keyboard when busy"),
        mut("GreeterScreen.qml", "Keys.onEscapePressed: root.login.cancel()", "Keys.onReturnPressed: root.login.cancel()", "a key handler that is not Escape"),
        mut("GreeterScreen.qml", "visible: field.text.length === 0", "visible: field.displayText.length === 0", "a read of the displayed text"),
        mut("shell.qml", '"switchxkblayout", "all"', '"switchxkblayout", "all", "x"', "another hyprctl argv"),
        mut("shell.qml", "id: switchLayout\n    }", "id: switchLayout\n    }\n    Process {\n        id: second\n    }", "a second process"),
        mut("shell.qml", "import Grassfield.Ui", "import Grassfield.Ui\nimport Qt.labs.platform", "an import beyond the list"),
    ]
    extra = dict(files)
    extra["Extra.qml"] = "import QtQuick\nItem {}\n"
    out.append(("a file beyond the four", extra))
    return out


def main():
    files = load()
    if "--selftest" in sys.argv[1:]:
        base = check(files)
        if base:
            print("greeter_ui selftest: the real files already fail: %s" % base)
            return 1
        missed = [label for label, mutated in mutants(files) if not check(mutated)]
        for label in missed:
            print("greeter_ui selftest: mutant not caught: %s" % label)
        if missed:
            return 1
        print("greeter_ui selftest: %d mutants caught, the real files pass" % len(mutants(files)))
        return 0
    problems = check(files)
    for p in problems:
        print("greeter_ui: %s" % p)
    if problems:
        return 1
    print("greeter_ui: the greeter authenticates one account through greetd and starts one fixed command")
    return 0


if __name__ == "__main__":
    sys.exit(main())
