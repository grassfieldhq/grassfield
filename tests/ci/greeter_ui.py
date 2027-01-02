#!/usr/bin/env python3
"""The login greeter's UI stays a login screen (ADR-0071): it authenticates one account through greetd and starts one fixed command.

  python3 -I tests/ci/greeter_ui.py             check packaging/greetd/ui (and the Grassfield.Ui lock face it draws)
  python3 -I tests/ci/greeter_ui.py --selftest  the checks on planted mutants of the real files

packaging/greetd/ui is run by Quickshell as the `greeter` user (no home) under greetd, Grassfield's only login screen (the SDDM
theme it took its discipline from was dropped: owner decision Q-30):
  - exactly shell.qml, Login.qml, Login.js, GreeterScreen.qml and AccountPicker.qml; imports from a short list (QtQuick, QtQuick.Effects, Quickshell,
    Quickshell.Io, Quickshell.Wayland, Quickshell.Services.Greetd, Grassfield.I18n, Grassfield.Ui, Login.js);
  - no log call (console.*, print), network, URL, dynamic code, Loader, local storage or key handler but Escape;
  - five Processes, in shell.qml, each one fixed argv: `hyprctl switchxkblayout all <index>` (the index a number the file
    computes), `systemctl reboot`, `systemctl poweroff`, and the two that say whether these are offered (ADR-0096): logind's
    CanPowerOff, asked by busctl, and its sessions opening and ending, heard by gdbus; no execDetached;
  - one FileView, in shell.qml, reading the one fixed path /usr/share/X11/xkb/rules/evdev.lst (the layouts' names), never
    writing (no setText, setData, adapter or write option);
  - the absolute paths of the files are that list, logind's object and the session command;
  - Restart and Shut Down are there only while logind allows them (`visible: root.power === "yes"`, both), a line says why when not;
  - a GRASSFIELD_* variable beyond the launcher's (GRASSFIELD_GREETER_USER, _NAME, _XKBLAYOUT, _XKBVARIANT, _ACCOUNTS,
    _LANGUAGES, _XKBNAMES) is a test hook: read
    only behind `root.devRun ? ... : ""`, devRun being ADR-0019's predicate (GRASSFIELD_DEV "1" and GRASSFIELD_SESSION not "1");
  - Greetd: createSession once with the validated account (begin() refuses an empty one before), respond once with the held copy
    (emptied in the next statement), launch once with exactly ["/usr/lib/grassfield/greetd/login-session"], [], true; no other
    member but available, state and cancelSession; the one absolute path of Login.qml is that command;
  - the typed password: GreeterScreen has no text input of its own; its one PasswordField (Grassfield.Ui, the lock's field) is
    in Password echo (no reveal), never hands over an empty text (no allowEmpty), submits on Return, and its submitted password goes
    once to Login.begin(); the screen never reads the field's text (only clear, forceActiveFocus, capsLock, activeFocus);
    Grassfield.Ui's PasswordField reads its TextInput's text in two places, and each copies it to a local, empties the field and then
    hands the copy over: submit(), to its host, and moveTo(), to another PasswordField that takes keys (the lock's, on another
    display), whose receive() only puts it at the caret; this screen never calls those two; the held copy is assigned only that copy or "", emptied by every end of an attempt (Login.end: cancel,
    field emptied) and by the failure, error and launch handlers; Escape cancels; the field is read-only while busy;
  - the Grassfield.Ui lock face the greeter draws (LockMist, LockClock, AccountPicture, LockMessage, ShakeCue, PasswordField,
    LockFace.js) logs nothing, reads no file, starts no process and builds no code.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
UI = ROOT / "packaging" / "greetd" / "ui"
FACE = ROOT / "ui" / "Grassfield" / "Ui"
FILES = {"shell.qml", "Login.qml", "Login.js", "GreeterScreen.qml", "AccountPicker.qml"}
FACE_FILES = ("LockMist.qml", "LockClock.qml", "AccountPicture.qml", "LockMessage.qml", "ShakeCue.qml", "PasswordField.qml", "LockFace.js")
IMPORTS = {"QtQuick", "QtQuick.Effects", "Quickshell", "Quickshell.Io", "Quickshell.Wayland", "Quickshell.Services.Greetd",
           "Grassfield.I18n", "Grassfield.Ui", '"Login.js"'}
GREETD_MEMBERS = {"available", "state", "createSession", "respond", "cancelSession", "launch"}
SESSION_CALL = '["/usr/lib/grassfield/greetd/login-session"], [], true'
XKB_RULES = "/usr/share/X11/xkb/rules/evdev.lst"
LOGIND = "/org/freedesktop/login1"
COMMANDS = ['["hyprctl", "switchxkblayout", "all", String(root.layoutIndex)]', '["systemctl", "reboot"]', '["systemctl", "poweroff"]',
            '["busctl", "--system", "--timeout=5", "call", "org.freedesktop.login1", "%s", "org.freedesktop.login1.Manager", "CanPowerOff"]' % LOGIND,
            '["setpriv", "--pdeathsig", "TERM", "--", "gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1", "--object-path", "%s"]' % LOGIND]
LAUNCHER_ENV = {"GRASSFIELD_GREETER_USER", "GRASSFIELD_GREETER_NAME", "GRASSFIELD_GREETER_XKBLAYOUT", "GRASSFIELD_GREETER_XKBVARIANT",
                "GRASSFIELD_GREETER_ACCOUNTS", "GRASSFIELD_GREETER_LANGUAGES", "GRASSFIELD_GREETER_XKBNAMES"}
DEV_RUN = 'readonly property bool devRun: Quickshell.env("GRASSFIELD_DEV") === "1" && Quickshell.env("GRASSFIELD_SESSION") !== "1"'
FIELD_MEMBERS = {"clear", "forceActiveFocus", "capsLock", "activeFocus"}
# What no file of the greeter, and no part of the lock face it draws, does.
EVERYWHERE = [
    (r"\bconsole\s*\.", "a log call"),
    (r"(?<![\w.])print\s*\(", "a log call"),
    (r"\bXMLHttpRequest\b", "a network or file request"),
    (r"\bQt\s*\.\s*openUrlExternally\b", "an external URL"),
    (r"\bLoader\b", "a Loader"),
    (r"\bQt\s*\.\s*(?:createComponent|createQmlObject|include)\b", "dynamic code"),
    (r"\bLocalStorage\b", "local storage"),
    (r"\bQt\s*\.\s*labs\b", "a Qt.labs module"),
    (r"\bexecDetached\b|\bQuickshell\s*\.\s*exec\b", "a command started outside the fixed Processes"),
    (r"[\"'`](?:https?|ftp)://", "a network URL"),
    (r"file://", "a file URL"),
]
FACE_FORBIDDEN = EVERYWHERE + [(r"\bProcess\b", "a process"), (r"\bFileView\b", "a file"), (r"\bQuickshell\b", "Quickshell")]
FORBIDDEN = EVERYWHERE + [
    (r"\bgetText\s*\(", "a read of the typed text"),
    (r"\b(?:displayText|preeditText)\b", "a read of the typed text"),
    (r"\bselectedText\b(?!Color)", "a read of the typed text"),
    (r"\.\s*(?:copy|cut)\s*\(\s*\)", "a copy of the typed text"),
    (r"\bKeys\s*\.(?!onEscapePressed\b)", "a key handler other than Escape"),
    (r"\bevent\s*\.\s*text\b", "a read of a typed key"),
    (r"\b(?:source|echoMode)\s*=(?!=)", "an assigned source or echo mode"),
    (r"\b(?:children|data|resources|contentChildren|contentData|activeFocusItem|focusItem|childAt)\b", "a walk of the object tree"),
    (r"\b(?:setText|setData|writeAdapter|JsonAdapter|atomicWrites|blockWrites|watchChanges)\b", "a file written or watched"),
]
# The two ends of a text that changes field (docs/specs/security.md, "Several displays"), comments out and spaces squeezed.
MOVE_TO = ("if (root.empty || field === null || field === root || !field.enabled || field.busy) return false; const secret = input.text; "
           "input.clear(); field.receive(secret); return true;")
RECEIVE = "if (root.enabled && !root.busy) input.insert(input.cursorPosition, text);"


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


def blocks(code, type_name):
    return [block_at(code, m.end() - 1) for m in re.finditer(r"\b%s\s*\{" % re.escape(type_name), code)]


def check(files, face):
    """Problems of the greeter given as {name: text}, and of the lock face it draws ({file name: text})."""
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
    face_code = {n: strip_comments(face.get(n, "")) for n in FACE_FILES}
    for name, src in face_code.items():
        if not src:
            problems.append("the lock face's %s is missing (ui/Grassfield/Ui)" % name)
        for pattern, what in FACE_FORBIDDEN:
            if re.search(pattern, src):
                problems.append("the lock face's %s: %s (%s)" % (name, what, pattern))
    js = code.get("Login.js", "")
    if re.search(r"^\s*\.import\b", js, re.M):
        problems.append("Login.js imports a module")
    shell = code.get("shell.qml", "")
    login = code.get("Login.qml", "")
    screen = code.get("GreeterScreen.qml", "")

    # The absolute paths in the files: logind's object and the layouts' names (shell.qml), the session command (Login.qml).
    paths = {}
    for name, src in code.items():
        for p in re.findall(r"[\"'](/[A-Za-z][^\"']*)[\"']", src):
            paths.setdefault(name, []).append(p)
    if paths != {"shell.qml": [LOGIND, LOGIND, XKB_RULES], "Login.qml": ["/usr/lib/grassfield/greetd/login-session"]}:
        problems.append("absolute paths in the greeter are %s, expected only logind's object, the XKB rules list and the session command" % paths)

    # The five Processes, each one fixed argv; the one FileView, reading the one fixed path.
    for name, src in code.items():
        procs = len(re.findall(r"\bProcess\s*\{", src))
        if procs != (len(COMMANDS) if name == "shell.qml" else 0):
            problems.append("%s has %d Process, expected %d" % (name, procs, len(COMMANDS) if name == "shell.qml" else 0))
        views = len(re.findall(r"\bFileView\b", src))
        if views != (1 if name == "shell.qml" else 0):
            problems.append("%s names FileView %d time(s), expected %d" % (name, views, 1 if name == "shell.qml" else 0))
    cmds = [c.strip() for c in re.findall(r"\bcommand\s*[:=]\s*([^\n;]+)", shell)]
    if cmds != COMMANDS:
        problems.append("shell.qml's Process commands are %s, expected the fixed argvs %s" % (cmds, COMMANDS))
    views = blocks(shell, "FileView")
    if len(views) == 1:
        props = sorted(re.findall(r"^\s*([\w.]+)\s*:", views[0], re.M))
        if props != ["id", "onLoaded", "path", "printErrors"] or not re.search(r'^\s*path\s*:\s*"%s"\s*$' % re.escape(XKB_RULES), views[0], re.M):
            problems.append("the FileView is not the one read of %s (its bindings: %s)" % (XKB_RULES, props))
        if re.search(r"\bpath\s*=(?!=)", shell):
            problems.append("the FileView's path is assigned")

    # Test hooks: a GRASSFIELD_* variable beyond the launcher's is read only in a dev run (ADR-0019).
    if DEV_RUN not in shell:
        problems.append("shell.qml has no devRun of ADR-0019's predicate (%s)" % DEV_RUN)
    for name, src in code.items():
        for m in re.finditer(r'Quickshell\s*\.\s*env\(\s*"(GRASSFIELD_\w+)"\s*\)', src):
            var = m.group(1)
            if var in LAUNCHER_ENV or (name == "shell.qml" and var in ("GRASSFIELD_DEV", "GRASSFIELD_SESSION") and DEV_RUN in src):
                continue
            line_start = src.rfind("\n", 0, m.start()) + 1
            if not re.search(r"root\.devRun\s*\?\s*\(?\s*$", src[line_start:m.start()]):
                problems.append("%s reads the test hook %s outside a dev run (root.devRun ? ... : \"\")" % (name, var))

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
    else:
        refuse = re.search(r'if\s*\(\s*root\.user\s*===\s*""\s*\)\s*\{\s*root\.end\([^;]*\)\s*;\s*return\s*;\s*\}', begin)
        if not refuse or refuse.start() > begin.find("held = secret") or refuse.start() > begin.find("Greetd.createSession"):
            problems.append("begin() does not refuse an empty account (end the attempt and return) before keeping the password")
    end = function_body(login, "end")
    if end is None or not (re.search(r"\bheld\s*=\s*\"\"\s*;", end) and "Greetd.cancelSession()" in end
                           and re.search(r"clearCount\s*\+\+", end)):
        problems.append("end() does not empty the held copy, cancel the session and empty the field")
    # The session starts once the screens have faded, from the one timer, and only while the accepted attempt still stands: an end stops it.
    if len(re.findall(r"\broot\s*\.\s*launchSession\b", login)) != 1 or not re.search(r"onTriggered:\s*if\s*\(\s*root\.launching\s*\)\s*root\.launchSession\(\)", login) \
            or len(re.findall(r"\blaunching\s*=\s*true\b", login)) != 1 or "root.launching = true;" not in (function_body(login, "onReadyToLaunch") or ""):
        problems.append("the session is not started once, by the fade's timer, for the attempt that greetd accepted (launching)")
    if end is None or not re.search(r"\blaunching\s*=\s*false\s*;\s*root\.leave\.stop\(\)", end):
        problems.append("end() does not stop the start of the session")
    if function_body(login, "cancel") is None or "root.end(" not in function_body(login, "cancel"):
        problems.append("cancel() does not end the attempt")

    # Errors (UI audit 2026-12-09, 10.5): the message is a sentence of the screen's own; greetd's and PAM's words only go to
    # Login.details (Show Details), set after the attempt ended.
    on_error = function_body(login, "onError") or ""
    on_failure = function_body(login, "onAuthFailure") or ""
    for handler, body, raw in (("onError", on_error, "error"), ("onAuthFailure", on_failure, "reason")):
        ends = re.findall(r"\broot\.end\(([^;]*)\);", body)
        if len(ends) != 1 or re.search(r"\b%s\b(?!\s*===)" % raw, ends[0].replace('reason === ""', "")) or "message" in ends[0]:
            problems.append("%s puts greetd's or PAM's own words in the message (%s): only a fixed sentence" % (handler, ends))
        if not re.search(r"\broot\.details\s*=", body) or body.find("root.details") < body.find("root.end("):
            problems.append("%s does not put the service's words behind Show Details after ending the attempt" % handler)

    # The account (owner decision Q-31, ADR-0071 A-14): set only by choose(), from the launcher's validated list by index while
    # greetd is idle, and emptied by unchoose() after the attempt is cancelled; the picker only hands an index to its host.
    choose = function_body(login, "choose") or ""
    unchoose = function_body(login, "unchoose") or ""
    for m in re.finditer(r"\broot\.user\s*=(?!=)\s*([^;]+);", login):
        value = m.group(1).strip()
        inside_choose = choose and m.start() >= login.find(choose) and m.end() <= login.find(choose) + len(choose)
        inside_unchoose = unchoose and m.start() >= login.find(unchoose) and m.end() <= login.find(unchoose) + len(unchoose)
        if not ((inside_choose and value == "root.accounts[index].user") or (inside_unchoose and value == '""')):
            problems.append("Login.user is assigned %r outside choose() (an account of the list by index) and unchoose() (\"\")" % value)
    if not re.search(r"if\s*\(\s*root\.busy\s*\|\|\s*!root\.canChoose\s*\|\|\s*index\s*<\s*0\s*\|\|\s*index\s*>=\s*root\.accounts\.length\s*\)\s*return\s*;", choose):
        problems.append("choose() does not refuse while greetd works, without a picker, or an index outside the list")
    if "root.cancel();" not in unchoose or unchoose.find("root.cancel();") > unchoose.find('root.user = ""'):
        problems.append("unchoose() does not cancel the attempt before it forgets the account")
    if not re.search(r'readonly property var accountList: Logic\.accounts\(Quickshell\.env\("GRASSFIELD_GREETER_ACCOUNTS"\) \?\? ""\)', shell) \
            or not re.search(r"^\s*accounts\s*:\s*root\.accountList\s*$", shell, re.M):
        problems.append("the accounts do not come from the launcher's list through Logic.accounts()")
    picker = re.sub(r"^\s*import[^\n]*", "", code.get("AccountPicker.qml", ""), flags=re.M)
    if re.search(r"\b(?:login|Login|Greetd|Process|FileView|Quickshell)\b", picker):
        problems.append("AccountPicker.qml names the login, greetd, a process, a file or Quickshell (it only hands an index over)")
    if len(re.findall(r"\broot\.chosen\s*\(", picker)) != 1 or not re.search(r"onClicked\s*:\s*root\.chosen\(tile\.index\)", picker):
        problems.append("AccountPicker.qml hands over something else than the clicked tile's index")
    change = blocks(screen, "FootButton")
    change = [b for b in change if re.search(r"^\s*id\s*:\s*changeUserButton\s*$", b, re.M)]
    if len(change) != 1 or not re.search(r"^\s*enabled\s*:\s*!root\.login\.busy\s*$", change[0], re.M):
        problems.append("Change User is not disabled while greetd works (Escape's rule: no cancel mid-attempt from a button)")
    if not re.search(r"onChosen\s*:\s*index\s*=>\s*\{[^}]*root\.login\.choose\(index\)\s*;", screen):
        problems.append("the picker's choice does not go to Login.choose(index)")
    for handler, needle in (("onAuthFailure", "root.end("), ("onError", "root.end("), ("onReadyToLaunch", 'root.held = ""')):
        body = function_body(login, handler)
        if body is None or needle not in body:
            problems.append("%s does not %s" % (handler, "end the attempt" if needle == "root.end(" else "empty the held copy"))
    if not re.search(r'root\.end\(action === "refuse-secret"', login):
        problems.append("a second secret prompt or a visible prompt does not end the attempt")
    if 'Logic.promptAction(responseRequired, echoResponse, root.held !== "")' not in login:
        problems.append("the prompt is not decided by Logic.promptAction with the held copy's presence")

    # The password field: Grassfield.Ui's PasswordField, the lock's, and nothing of its text read here.
    if re.search(r"\b(?:TextInput|TextField|TextEdit|TextArea)\s*\{", screen):
        problems.append("GreeterScreen.qml has a text input of its own (only Grassfield.Ui's PasswordField)")
    fields = blocks(screen, "PasswordField")
    if len(fields) != 1:
        problems.append("GreeterScreen.qml has %d PasswordField, expected one" % len(fields))
        return problems
    body = fields[0]
    fid = re.search(r"^\s*id\s*:\s*(\w+)", body, re.M)
    for prop in ("reveal", "copyable", "allowEmpty", "submitOnReturn", "echoMode"):
        if re.search(r"^\s*%s\s*:" % prop, body, re.M):
            problems.append("the PasswordField sets %s (the greeter keeps its defaults: hidden, nothing empty handed over)" % prop)
    if not re.search(r"^\s*busy\s*:\s*root\.login\.busy\s*$", body, re.M):
        problems.append("the PasswordField is not busy (read-only) while the login is busy")
    sub = re.findall(r"^\s*onSubmitted\s*:\s*(\w+)\s*=>\s*root\.login\.begin\(\s*(\w+)\s*\)\s*$", body, re.M)
    if len(sub) != 1 or sub[0][0] != sub[0][1] or len(re.findall(r"\bonSubmitted\b", screen)) != 1:
        problems.append("the field's submitted password does not go once, as it is, to Login.begin")
    if len(re.findall(r"\.\s*begin\s*\(", screen)) != 1:
        problems.append("Login.begin is called other than once, from the field's submitted password")
    if not fid:
        problems.append("the PasswordField has no id")
        return problems
    fid = fid.group(1)
    for m in re.finditer(r"\b%s\b" % re.escape(fid), screen):
        if re.search(r"\bid\s*:\s*$", screen[:m.start()]):
            continue
        member = re.match(r"\s*\.\s*(\w+)", screen[m.end():])
        prev = screen[max(0, m.start() - 80):m.start()]
        if re.search(r"\b(?:target|backtab|tab|formItem)\s*:\s*(?:[\w.]+\s*\?\s*[\w.]+\s*:\s*)?$", prev) and not member:
            continue  # the field named as a target (the cue), a Tab neighbour or the column's Tab target: it is not read
        if not member or member.group(1) not in FIELD_MEMBERS:
            problems.append("the field is named as %r" % screen[m.start():m.end() + 12].split("\n")[0])
    if not re.search(r"function\s+onClearCountChanged\s*\([^)]*\)\s*(?::\s*\w+\s*)?\{[^}]*%s\s*\.\s*clear\(\)" % re.escape(fid), screen):
        problems.append("the field is not emptied when Login's clearCount changes")
    escape = function_body(screen, "backOut") or ""
    if not re.search(r"Keys\s*\.\s*onEscapePressed\s*:\s*root\.backOut\(\)", screen) or "root.login.cancel()" not in escape \
            or "root.disarmPower()" not in escape:
        problems.append("Escape does not disarm Restart and Shut Down, else cancel")

    # Restart and Shut Down ask twice: the command (shell.qml) is asked for only by the confirmed press, the second within the
    # window; a first press only arms.
    for signal_name in ("restart", "shutDown"):
        uses = re.findall(r"^\s*([\w.]+)\s*:\s*root\.%s\(\)\s*$" % signal_name, screen, re.M)
        if uses != ["onConfirmed"] or len(re.findall(r"\broot\.%s\s*\(" % signal_name, screen)) != 1:
            problems.append("root.%s() is asked for other than once, from a PowerButton's onConfirmed (%s)" % (signal_name, uses))
    power = re.search(r"\bcomponent\s+PowerButton\s*:\s*FootButton\s*\{", screen)
    body = block_at(screen, power.end() - 1) if power else ""
    clicked = re.search(r"^\s*onClicked\s*:\s*\{", body, re.M)
    clicked_body = block_at(body, clicked.end() - 1) if clicked else ""
    confirm = re.search(r"if\s*\(\s*power\.armed\s*\)\s*\{\s*power\.armed\s*=\s*false\s*;\s*power\.confirmed\(\)\s*;\s*\}\s*else\s*\{", clicked_body)
    if not power or not confirm or len(re.findall(r"\.\s*confirmed\s*\(", screen)) != 1 or not re.search(r"^\s*signal\s+confirmed\s*$", body, re.M):
        problems.append("the PowerButton does not confirm only on a press while armed (the first press arms)")
    if not re.search(r"interval\s*:\s*Tokens\.lockPowerConfirmMs\s*\n\s*onTriggered\s*:\s*power\.armed\s*=\s*false\s*\n", body):
        problems.append("the PowerButton's window does not disarm it after lock.powerConfirmMs")
    if not re.search(r"onActiveFocusChanged\s*:\s*\{\s*if\s*\(\s*!power\.activeFocus\s*\)\s*power\.armed\s*=\s*false\s*;", body):
        problems.append("the PowerButton does not disarm when the keyboard leaves it")
    # Restart and Shut Down are there only while logind allows them to this screen (no session is open); the foot says why when not.
    buttons = [b for b in blocks(screen, "PowerButton") if re.search(r"^\s*id\s*:\s*(?:restartButton|shutDownButton)\s*$", b, re.M)]
    if len(buttons) != 2 or not all(re.search(r'^\s*visible\s*:\s*root\.power\s*===\s*"yes"\s*$', b, re.M) for b in buttons):
        problems.append("Restart and Shut Down are not both kept away while logind refuses them")
    if not re.search(r'visible\s*:\s*root\.power\s*===\s*"no"\s*\n', screen):
        problems.append("nothing says why Restart and Shut Down are not there")
    if not re.search(r"onStreamFinished\s*:\s*root\.power\s*=\s*Logic\.powerAnswer\(text\)", shell) or len(re.findall(r"\broot\.power\s*=(?!=)", shell)) != 1 \
            or not re.search(r"^\s*power\s*:\s*root\.power\s*$", shell, re.M):
        problems.append("the screen's power is not logind's own answer")
    # Every `.text` read of the screen: the layout button's.
    for m in re.finditer(r"\.\s*text\b", screen):
        before = screen[:m.start()]
        if re.search(r"\blayoutButton\s*$", before) or re.search(r"\bcolors\s*$", before):
            continue
        problems.append("a .text is read of something unexpected: %r" % screen[max(0, m.start() - 30):m.end()].split("\n")[-1])

    # Grassfield.Ui's PasswordField: its TextInput's text read in submit() and in moveTo() alone, each time copied, the field emptied,
    # then handed over: to the host, or to another PasswordField.
    pf = face_code.get("PasswordField.qml", "")
    reads = list(re.finditer(r"\binput\s*\.\s*text\b", pf))
    submit = function_body(pf, "submit") or ""
    copy = re.search(r"\bconst\s+(\w+)\s*=\s*input\s*\.\s*text\s*;\s*input\s*\.\s*clear\(\)\s*;", submit)
    if len(reads) != 2 or not copy or not re.search(r"\broot\.submitted\(\s*%s\s*\)" % re.escape(copy.group(1)), submit[copy.end():]):
        problems.append("Grassfield.Ui's PasswordField does not read its text once in submit(), empty the field and then hand the copy over")
    if len(re.findall(r"\binput\s*\.\s*text\b", submit)) != 1:
        problems.append("Grassfield.Ui's PasswordField reads its text other than once in submit()")
    squeeze = lambda t: re.sub(r"\s+", " ", t or "").strip()
    if squeeze(function_body(pf, "moveTo")) != MOVE_TO or not re.search(r"\bfunction\s+moveTo\(\s*field\s*:\s*PasswordField\s*\)", pf):
        problems.append("Grassfield.Ui's PasswordField.moveTo does anything else than empty the field and give what it held to another PasswordField that takes keys")
    if squeeze(function_body(pf, "receive")) != RECEIVE:
        problems.append("Grassfield.Ui's PasswordField.receive does anything else than put what it is given at the caret, in a field that takes keys")
    if not re.search(r"echoMode\s*:\s*root\.reveal\s*\?\s*TextInput\.Normal\s*:\s*TextInput\.Password\b", pf):
        problems.append("Grassfield.Ui's PasswordField is not in Password echo unless revealed")
    if not re.search(r"readOnly\s*:\s*root\.busy\b", pf):
        problems.append("Grassfield.Ui's PasswordField is not read-only while busy")
    return problems


def load():
    files = {p.name: p.read_text(encoding="utf-8") for p in sorted(UI.iterdir()) if p.is_file()} if UI.is_dir() else {}
    face = {n: (FACE / n).read_text(encoding="utf-8") for n in FACE_FILES if (FACE / n).is_file()}
    return files, face


def mutants(files, face):
    """(label, files, face) triples, each one a bug the check must see."""
    def mut(name, old, new, label):
        text = files[name]
        assert old in text, "selftest: %r not in %s" % (old, name)
        copy = dict(files)
        copy[name] = text.replace(old, new, 1)
        return (label, copy, face)

    def fmut(name, old, new, label):
        text = face[name]
        assert old in text, "selftest: %r not in the lock face's %s" % (old, name)
        copy = dict(face)
        copy[name] = text.replace(old, new, 1)
        return (label, files, copy)
    out = [
        mut("Login.qml", "/usr/lib/grassfield/greetd/login-session", "/usr/bin/foot", "another session command"),
        mut("Login.qml", "Greetd.launch([", "Greetd.launch(root.user, [", "a user-controlled command"),
        mut("Login.qml", 'Greetd.respond(root.held);\n                root.held = "";', "Greetd.respond(root.held);", "the held copy kept after answering"),
        mut("Login.qml", 'root.held = secret;', 'root.held = secret + "x";', "the held copy altered"),
        mut("Login.qml", 'root.held = "";\n            root.launching = true;', "root.launching = true;", "the held copy kept at launch"),
        mut("Login.qml", "onTriggered: if (root.launching)\n            root.launchSession()", "onTriggered: root.launchSession()", "a session started after its attempt was cancelled"),
        mut("Login.qml", "        root.leave.stop();\n", "", "a cancel that leaves the session's timer running"),
        mut("Login.qml", "        root.busy = true;\n", "        root.busy = true;\n        root.launching = true;\n", "launching before greetd accepted"),
        mut("Login.qml", "root.end(reason === \"\" ? root.wrongPassword : root.refused, true);", "root.message = (reason === \"\" ? root.wrongPassword : root.refused);", "a failure that does not end the attempt"),
        mut("Login.qml", "            root.end(sentence);", "            root.end(sentence + Logic.clean(error));", "greetd's raw error as the message"),
        mut("Login.qml", "root.end(reason === \"\" ? root.wrongPassword : root.refused, true);", "root.end(reason === \"\" ? root.wrongPassword : reason);", "PAM's raw words as the message"),
        mut("Login.qml", 'root.end(action === "refuse-secret"', 'root.message = (action === "refuse-secret"', "a refused prompt that does not end the attempt"),
        mut("Login.qml", "Greetd.createSession(root.user)", "Greetd.createSession(Quickshell.env(\"USER\"))", "another account"),
        mut("Login.qml", "root.user = root.accounts[index].user;", "root.user = root.accounts[0].user + root.message;", "an account not from the list by index"),
        mut("Login.qml", "if (root.busy || !root.canChoose || index < 0 || index >= root.accounts.length)", "if (!root.canChoose)", "a choice while greetd works"),
        mut("Login.qml", "        root.cancel();\n        root.user = \"\";", "        root.user = \"\";", "the account forgotten without cancelling"),
        mut("Login.qml", "    function cancel(): void {", "    function grab(): void {\n        root.user = \"root\";\n    }\n\n    function cancel(): void {", "an account set elsewhere"),
        mut("shell.qml", "accounts: root.accountList", "accounts: [{user: \"root\", name: \"\"}]", "accounts not from the launcher"),
        mut("AccountPicker.qml", "onClicked: root.chosen(tile.index)", "onClicked: root.chosen(tile.index + 1)", "another tile's index handed over"),
        mut("GreeterScreen.qml", '                id: shutDownButton\n                visible: root.power === "yes"\n', "                id: shutDownButton\n", "Shut Down offered while a session is open"),
        mut("GreeterScreen.qml", 'visible: root.power === "no"', "visible: false", "no word on why the buttons are not there"),
        mut("shell.qml", "root.power = Logic.powerAnswer(text)", 'root.power = "yes"', "logind's answer not read"),
        mut("shell.qml", '"org.freedesktop.login1.Manager", "CanPowerOff"', '"org.freedesktop.login1.Manager", "PowerOff", "b", "false"', "another call to logind"),
        mut("GreeterScreen.qml", "root.login.choose(index);", "root.login.choose(0);", "the picker's choice ignored"),
        mut("GreeterScreen.qml", "                enabled: !root.login.busy\n", "", "Change User pressed while greetd works"),
        mut("Login.qml", "root.clearCount++;", "", "an attempt that leaves the field filled"),
        mut("Login.qml", "root.held = secret;", "root.held = secret; console.log(secret);", "a logged password"),
        mut("Login.qml", 'if (root.user === "") {\n            root.end(root.noAccount);\n            return;\n        }\n', "", "an empty account asked of greetd"),
        mut("GreeterScreen.qml", "onSubmitted: password => root.login.begin(password)", "onSubmitted: password => root.login.begin(password + \"\")", "the password altered on its way"),
        mut("GreeterScreen.qml", "                    showSubmit: true\n", "                    showSubmit: true\n                    reveal: true\n", "the password shown"),
        mut("GreeterScreen.qml", "                    showSubmit: true\n", "                    showSubmit: true\n                    allowEmpty: true\n", "an empty password handed over"),
        mut("GreeterScreen.qml", "busy: root.login.busy\n", "busy: false\n", "a field that takes text while busy"),
        mut("GreeterScreen.qml", "capsLock: field.capsLock", "capsLock: field.text.length > 0", "a read of the field's text"),
        mut("GreeterScreen.qml", "            field.clear();\n", "            ;\n", "the field kept filled when an attempt ends"),
        mut("GreeterScreen.qml", "Keys.onEscapePressed: root.backOut()", "Keys.onReturnPressed: root.backOut()", "a key handler that is not Escape"),
        mut("GreeterScreen.qml", "        if (restartButton.armed || shutDownButton.armed)\n            root.disarmPower();\n        else if (root.login.canChoose && !root.choosing && !root.login.busy)\n            root.login.unchoose();\n        else\n            root.login.cancel();",
            "        root.login.cancel();", "Escape that does not disarm"),
        mut("GreeterScreen.qml", "onConfirmed: root.restart()", "onClicked: root.restart()", "Restart on a single press"),
        mut("GreeterScreen.qml", "onConfirmed: root.shutDown()", "onConfirmed: root.shutDown()\n                onPressAndHold: root.shutDown()", "Shut Down from a second path"),
        mut("GreeterScreen.qml", "            if (power.armed) {\n", "            if (true) {\n", "a press that confirms without being armed"),
        mut("GreeterScreen.qml", "            onTriggered: power.armed = false", "            onTriggered: power.confirmed()", "the window that confirms by itself"),
        mut("GreeterScreen.qml", "            if (!power.activeFocus)\n                power.armed = false;", "            ;", "an armed button kept when the keyboard leaves"),
        mut("GreeterScreen.qml", "AccountPicture {", "TextInput {\n                id: other\n            }\n            AccountPicture {", "a text input of the screen's own"),
        mut("shell.qml", '"switchxkblayout", "all"', '"switchxkblayout", "all", "x"', "another hyprctl argv"),
        mut("shell.qml", '["systemctl", "reboot"]', '["systemctl", "reboot", "--firmware-setup"]', "another reboot argv"),
        mut("shell.qml", '["systemctl", "poweroff"]', '["systemctl", "poweroff", "-i"]', "another poweroff argv"),
        mut("shell.qml", "id: switchLayout\n    }", "id: switchLayout\n    }\n    Process {\n        id: second\n    }", "a fourth process"),
        mut("shell.qml", 'path: "/usr/share/X11/xkb/rules/evdev.lst"', 'path: "/etc/shadow"', "another file read"),
        mut("shell.qml", "        printErrors: false\n", "        printErrors: false\n        blockWrites: false\n", "a writable FileView"),
        mut("shell.qml", 'root.devRun ? (Quickshell.env("GRASSFIELD_GREETER_OUTPUT") ?? "") : ""', '(Quickshell.env("GRASSFIELD_GREETER_OUTPUT") ?? "")', "a test hook read in production"),
        mut("shell.qml", 'Quickshell.env("GRASSFIELD_SESSION") !== "1"', 'true', "a dev run that ignores the session marker"),
        mut("shell.qml", "import Grassfield.Ui", "import Grassfield.Ui\nimport Qt.labs.platform", "an import beyond the list"),
        fmut("PasswordField.qml", "        const secret = input.text;\n        input.clear();\n        if (", "        const secret = input.text;\n        if (", "the field keeps the text it handed over"),
        fmut("PasswordField.qml", "        input.clear();\n        field.receive(secret);", "        field.receive(secret);", "the field keeps the text it gave to another field"),
        fmut("PasswordField.qml", "        field.receive(secret);", "        field.receive(secret);\n        root.submitted(secret);", "a text that is handed over as it moves"),
        fmut("PasswordField.qml", "moveTo(field: PasswordField)", "moveTo(field: var)", "a text given to anything"),
        fmut("PasswordField.qml", "field === root || !field.enabled || field.busy", "field === root", "a text given to a field that takes no key"),
        fmut("PasswordField.qml", "            input.insert(input.cursorPosition, text);", "            root.submitted(text);", "a text handed over as it arrives"),
        mut("GreeterScreen.qml", "            field.clear();\n", "            field.clear();\n            field.receive(root.login.user);\n", "the screen writes in the field"),
        fmut("PasswordField.qml", "            root.submitted(secret);", "            root.submitted(secret + input.text);", "a second read of the field"),
        fmut("PasswordField.qml", "echoMode: root.reveal ? TextInput.Normal : TextInput.Password", "echoMode: TextInput.Normal", "the shared field shows the password"),
        fmut("LockMessage.qml", "    Accessible.name: text\n", "    Accessible.name: text\n    Component.onCompleted: console.log(text)\n", "a lock face part that logs"),
        fmut("AccountPicture.qml", "        source: root.source\n", "        source: \"file:///home/\" + root.name + \"/.face\"\n", "a lock face part that reads a file"),
    ]
    extra = dict(files)
    extra["Extra.qml"] = "import QtQuick\nItem {}\n"
    out.append(("a file beyond the four", extra, face))
    return out


def main():
    files, face = load()
    if "--selftest" in sys.argv[1:]:
        base = check(files, face)
        if base:
            print("greeter_ui selftest: the real files already fail: %s" % base)
            return 1
        cases = mutants(files, face)
        missed = [label for label, mutated, mface in cases if not check(mutated, mface)]
        for label in missed:
            print("greeter_ui selftest: mutant not caught: %s" % label)
        if missed:
            return 1
        print("greeter_ui selftest: %d mutants caught, the real files pass" % len(cases))
        return 0
    problems = check(files, face)
    for p in problems:
        print("greeter_ui: %s" % p)
    if problems:
        return 1
    print("greeter_ui: the greeter authenticates one account through greetd and starts one fixed command")
    return 0


if __name__ == "__main__":
    sys.exit(main())
