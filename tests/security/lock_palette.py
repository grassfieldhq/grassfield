#!/usr/bin/env python3
"""The lock draws the dark palette whatever the user's appearance (ADR-0041 S4; the delta opus reviews of b67472da, MINOR,
and of 0edece99, MINOR-1 and NITs 1-3).

Since S4 the security host binds Appearance.dark to Settings.dark, so the polkit sheet, the secret sheets and the safe-mode
alert follow light and dark. The lock must not: the lock screen is the same dark one in both appearances, and its
white text is what gate A2 measures over the wallpaper. This check is an allowlist over every file that can draw on the lock
or compute what it draws: the closure of the roots (shell/security/lock/*.qml, the shared password field
ui/Grassfield/Ui/PasswordField.qml and idle's dim, shell/security/idle/IdleDim.qml) under
  - their file imports, QML (`import "x.js" as X`, `import "dir"`) and JavaScript (`.import "x.js" as X`), transitively;
  - the types they instantiate that are files of this tree (same directory, a quoted directory, or a qs.* or Grassfield.Ui
    module's qmldir: GrassfieldArtwork, WallClock, LockController, ...), transitively;
  - the JavaScript modules of an imported module's qmldir they use as a qualifier (WallpaperConfig, ...), transitively;
  - the file Lock.qml makes at run time (LockStills.qml, by its one Qt.createComponent).
Singletons are data and are not followed (Appearance and Tokens are what the rules below read). On each file of the closure,
code read with comments removed and string contents blanked:
  1. Appearance only as Appearance.<name>, <name> in ALLOWED_APPEARANCE (the dark palette, motion, fonts, the pure withAlpha;
     since lot 6 the Mist's level and Increase Contrast, which no appearance changes: effectiveTransparency, increaseContrast,
     mistDensity, mistRaised), through any qualifier (`Ui.Appearance.colors` is refused too); never bare (an alias, a
     parameter), never subscripted.
     PasswordField alone may read Appearance.colors, and only as the whole default of one of the five colours the lock sets
     itself, one per statement (`property color textColor: Appearance.colors.text`), never two statements on one line.
  2. Tokens colours: only Tokens.colorDark; no light Mist value (Tokens.mist*Light, lot 6); Tokens never subscripted
     (`Tokens["colorLight"]`).
  3. No Qt palette (`palette.windowText`: the unit's platform theme follows the desktop's appearance).
  4. No code built at run time: no createQmlObject; no Qt.createComponent but Lock.qml's one of LockStills.qml; no Loader or
     LazyLoader `source:`, no setSource(), no Loader's `.source =` (a `sourceComponent:` is an inline component, held to rule 5).
  5. Each QML file instantiates only the types in ALLOWED_TYPES (the Grassfield.Ui parts whose default colours follow the
     appearance, Icon, Button, Material, FocusRing, TextField, ..., are not there, but for PasswordField's own Icon and
     FieldFrame, held below); a JavaScript file imports no module (`.import Grassfield.Ui as Ui` would reach Appearance).
  6. LockView reads its palette from Appearance.darkColors (`colors`), and its PasswordField gives every colour itself, from
     that palette, with no focus ring (the ring's colour follows the appearance); the field's own Icon takes its text colour.
     Since the UI audit of 2026-12-09 (section 10.5: one field style) the field's box is the shared field's, FieldFrame: the
     field gives it its fill (`color: root.fillColor`), and its edge and its ring only while the host keeps the ring
     (`edgeShown: root.focusRing`, `ringShown: root.focusRing && ...`); FieldFrame draws its edge and its one FocusRing only
     when told (`border.width: root.edgeShown && ...`, `visible: root.ringShown`). The lock turns the ring off, so the box
     shows the palette's fill and nothing that follows the appearance. Since lot 6 (ADR-0068, the lock screen in Highland Mist): its Mist is the
     dark Mist (the palette's materialTint, or its hour's dark tint over the Grassfield hills, Q-52: LockMist's `tint`, the one tint it draws
     with; the lock class's dark density: every Appearance.mistDensity names it, `true`), its
     grain the dark Mist's (MistGrain given Tokens.mistGrainDark and mistGrainStrengthDark), and its clock (ClockText, which
     has no colour of its own) the palette's text colour.
     Since the login screen shares the lock face (ADR-0071, its amendment), the Mist, the date and clock, the picture, the line
     under the field and the wrong-password cue are Grassfield.Ui's LockMist, LockClock, AccountPicture, LockMessage and
     ShakeCue: LockView draws exactly one LockMist (no Mist or grain of its own) and gives LockClock, AccountPicture and each
     LockMessage its palette's text colour; LockMist reads its palette from Appearance.darkColors and holds the Mist rules
     above; LockClock's ClockText takes the colour its host gives.

  python3 -I tests/security/lock_palette.py <repo>              "ok", or one line per finding and exit 1
  python3 -I tests/security/lock_palette.py --selftest <repo>   the tree is clean and each planted mutant is found
Standard library only."""
import glob
import os
import re
import sys

LOCK_DIR = "shell/security/lock"
FIELD = "ui/Grassfield/Ui/PasswordField.qml"
# The lock face the login screen shares (ADR-0071, its amendment): Grassfield.Ui's parts LockView draws.
MIST = "ui/Grassfield/Ui/LockMist.qml"
CLOCK = "ui/Grassfield/Ui/LockClock.qml"
AVATAR = "ui/Grassfield/Ui/AccountPicture.qml"
MESSAGE = "ui/Grassfield/Ui/LockMessage.qml"
CUE = "ui/Grassfield/Ui/ShakeCue.qml"
FADE = "ui/Grassfield/Ui/HoverFade.qml"
VIEW = "shell/security/lock/LockView.qml"
DIM = "shell/security/idle/IdleDim.qml"
TEXT_FACE = "ui/Grassfield/Ui/TextFace.qml"
CLOCK_TEXT = "ui/Grassfield/Ui/ClockText.qml"
LOCK = "shell/security/lock/Lock.qml"
# Lot 6 (ADR-0068): the Mist's level (effectiveTransparency, mistDensity with the dark density named, mistRaised) and Increase
# Contrast, which do not follow the appearance; `curve` is the standard motion curve (the fade of a hover).
ALLOWED_APPEARANCE = {"axes", "curve", "darkColors", "duration", "effectiveTransparency", "fontFamily", "increaseContrast", "mistDensity",
                      "mistRaised", "reduceMotion", "withAlpha"}
# PasswordField: the defaults of the five colours the lock gives itself (rule 6), and these only.
FIELD_DEFAULTS = ("textColor", "placeholderColor", "fillColor", "selectionColor", "selectedTextColor")
# PasswordField's own shared parts, whose colours rule 6 holds (the Icon takes the field's text colour; the field's box,
# FieldFrame, takes the field's fill and shows its edge and its FocusRing only when the host asks, and the lock does not): not
# followed into Grassfield.Ui, whose defaults follow the appearance. FieldFrame's own source is held by held_frame_findings.
FIELD_HELD_PARTS = {"Icon", "FieldFrame"}
FIELD_FRAME = "ui/Grassfield/Ui/FieldFrame.qml"
# Lock.qml's one run-time creation (rule 4), followed into the closure.
ALLOWED_CREATE = {LOCK: ('Qt.createComponent(Qt.resolvedUrl("LockStills.qml"))', "shell/security/lock/LockStills.qml")}
ALLOWED_TYPES = {
    LOCK: {"Connections", "Faillock", "FileView", "Instantiator", "IpcHandler", "Item", "LockAvatar", "LockController", "LockLayout", "LockPublisher", "LockTyping",
           "LockSwitchUser", "LockView",
           "LockViewLoader", "PamContext", "PersistentProperties", "Singleton", "Timer", "WlSessionLock", "WlSessionLockSurface"},
    VIEW: {"AccountPicture", "Behavior", "Column", "GrassfieldArtwork", "HoverFade", "Image", "Item", "LockClock", "LockMessage", "LockMist", "MouseArea", "MultiEffect",
           "NumberAnimation", "PasswordField", "Rectangle", "ShakeCue", "Text", "TextShadow", "Timer", "WallClock"},
    # The lock face the login screen shares (ADR-0071, its amendment): palette-free but for LockMist's own dark palette.
    MIST: {"Gradient", "GradientStop", "Item", "MistGrain", "Rectangle"},
    CLOCK: {"ClockText", "Column", "Text"},
    AVATAR: {"Image", "Item", "MultiEffect", "Rectangle", "Text"},
    MESSAGE: {"Text"},
    CUE: {"NumberAnimation", "QtObject", "SequentialAnimation"},
    # The time of a hover (Q-46): a fade, no colour.
    FADE: {"Behavior", "NumberAnimation"},
    "shell/security/lock/LockViewLoader.qml": {"Loader", "Timer"},
    "shell/security/lock/LockStills.qml": {"Image", "LockStill", "LockWallpaper", "Scope", "Variants"},
    "shell/security/lock/LockStill.qml": {"Component", "GrassfieldHills", "Image", "Item", "Process", "StdioCollector", "Timer"},
    "shell/security/lock/LockAvatar.qml": {"Process", "Scope"},
    # Draw nothing: pam_faillock's count (two files read), the keyboard layout in use and "Change User" (fixed commands; ADR-0096).
    "shell/security/Faillock.qml": {"FileView", "QtObject"},
    "shell/security/lock/LockLayout.qml": {"Connections", "FileView", "Process", "Scope", "StdioCollector"},
    # Which view the keyboard is in (VQ-060): draws nothing, holds no text.
    "shell/security/lock/LockTyping.qml": {"QtObject"},
    "shell/security/lock/LockSwitchUser.qml": {"FileView", "Process", "RealTimer", "Scope"},
    "shell/security/lock/LockPublisher.qml": {"FileView", "RealTimer", "Scope", "Timer"},
    # The beat's real-time timer (ADR-0065): draws nothing.
    "shell/security/lock/RealTimer.qml": {"ElapsedTimer", "Scope", "Timer"},
    "shell/security/lock/LockWallpaper.qml": {"FileView", "Process", "Scope", "StdioCollector"},
    FIELD: {"FieldFrame", "FocusScope", "HoverFade", "Icon", "Item", "MouseArea", "QtObject", "Rectangle", "Text", "TextInput"},
    DIM: {"Behavior", "NumberAnimation", "PanelWindow", "Rectangle", "Region", "Scope", "Variants"},
    "shell/security/LockController.qml": {"Connections", "Private", "QtObject", "Timer"},
    "ui/Grassfield/Ui/GrassfieldArtwork.qml": {"Gradient", "GradientStop", "GrassfieldHills", "Item", "PathAngleArc", "PathCubic", "PathLine", "PathSvg",
                                              "RadialGradient", "Rectangle", "Repeater", "Shape", "ShapePath", "Timer"},
    # ADR-0131: the hills' pictures, the package's own files, and the shader that moves them; no colour of their own. Part and
    # MovingHills are its own inline components (an Image, an Item).
    "ui/Grassfield/Ui/GrassfieldHills.qml": {"Behavior", "Image", "Item", "Loader", "MovingHills", "NumberAnimation", "Part", "ShaderEffect"},
    "shell/services/WallClock.qml": {"QtObject", "Timer"},
    # Lot 6 (ADR-0068): the clock in the heading face and the Mist's grain, both palette-free (their host gives the colour).
    "ui/Grassfield/Ui/ClockText.qml": {"FontMetrics", "Item", "Text"},
    "ui/Grassfield/Ui/MistGrain.qml": {"Image", "ShaderEffect"},
}
# A type made in place, or put on a property (`HoverFade on opacity {}`; VQ-096: the second form was not read).
TYPE_USE = re.compile(r"\b([A-Z]\w*)\s*(?:\bon\s+[\w.]+\s*)?\{")


def _string_end(src, i):
    """The end (exclusive) of the string literal opening at i, or None when the line ends first (not a string)."""
    q, j = src[i], i + 1
    while j < len(src) and src[j] != "\n":
        if src[j] == "\\":
            j += 2
            continue
        if src[j] == q:
            return j + 1
        j += 1
    return None


def _expression_end(src, i):
    """The index of the `}` closing a template literal's `${` whose code starts at i: braces in strings, nested template
    literals and comments are not counted (the opus review of 39670f1f, NIT: `${"}" && Appearance.colors.text}`)."""
    depth = 0
    while i < len(src):
        c = src[i]
        if c in "\"'":
            end = _string_end(src, i)
            i = end if end is not None else i + 1
            continue
        if c == "`":
            i = _template_end(src, i)
            continue
        if src.startswith("//", i):
            n = src.find("\n", i)
            i = len(src) if n < 0 else n
            continue
        if src.startswith("/*", i):
            n = src.find("*/", i + 2)
            i = len(src) if n < 0 else n + 2
            continue
        if c == "{":
            depth += 1
        elif c == "}":
            if depth == 0:
                return i
            depth -= 1
        i += 1
    return len(src)


def _template_end(src, i):
    """The end (exclusive) of the template literal opening at i, its ${...} expressions read as code."""
    j = i + 1
    while j < len(src):
        if src[j] == "\\":
            j += 2
            continue
        if src[j] == "`":
            return j + 1
        if src.startswith("${", j):
            j = _expression_end(src, j + 2) + 1
            continue
        j += 1
    return len(src)


def template_expressions(t):
    """The ${...} expressions of a template literal (its backticks included), each up to its own closing brace."""
    out, i = [], 1
    while i < len(t) - 1:
        if t[i] == "\\":
            i += 2
            continue
        if t.startswith("${", i):
            j = _expression_end(t, i + 2)
            out.append(t[i + 2:j])
            i = j + 1
            continue
        i += 1
    return out


def code_of(src, keep_strings=False):
    """The source with comments removed and string contents blanked (unless keep_strings); a template literal keeps the code
    of its ${...} expressions, read as code (the delta opus review of 00eff2bd, MINOR-C: `${Appearance.colors.text}` hid
    inside a blanked literal), each expression read up to its own closing brace, strings and nested literals included (the
    opus review of 39670f1f, NIT)."""
    out, i, n = [], 0, len(src)
    while i < n:
        c = src[i]
        if src.startswith("//", i):
            j = src.find("\n", i)
            i = n if j < 0 else j
            continue
        if src.startswith("/*", i):
            j = src.find("*/", i + 2)
            j = n if j < 0 else j + 2
            out.append(" " + "\n" * src.count("\n", i, j))
            i = j
            continue
        if c in "\"'":
            j = _string_end(src, i)
            if j is None:
                out.append(c)
                i += 1
                continue
            out.append(src[i:j] if keep_strings else c + c)
            i = j
            continue
        if c == "`":
            j = _template_end(src, i)
            t = src[i:j]
            out.append(t if keep_strings else "``" + "".join(" (" + code_of(e) + ")" for e in template_expressions(t)))
            i = j
            continue
        out.append(c)
        i += 1
    return "".join(out)


def blocks(code, type_name):
    """The bodies of every `type_name {` block, brace matched (the delta opus review of 00eff2bd, MINOR-A: a regex without
    inner braces missed `Icon { anchors { ... } ... }`), each with its own top-level text (nested blocks removed)."""
    out = []
    for m in re.finditer(r"\b" + re.escape(type_name) + r"\s*\{", code):
        depth, end = 0, len(code)
        for j in range(m.end() - 1, len(code)):
            depth += {"{": 1, "}": -1}.get(code[j], 0)
            if depth == 0:
                end = j
                break
        body = code[m.end():end]
        own, prev = body, None
        while own != prev:
            prev, own = own, re.sub(r"\{[^{}]*\}", "", own)
        out.append((body, own))
    return out


def module_dir(name):
    """The directory of a module of this tree, or None (Qt, Quickshell: no file of ours)."""
    if name == "Grassfield.Ui":
        return "ui/Grassfield/Ui"
    if name.startswith("qs."):
        return "shell/" + name[3:].replace(".", "/")
    return None


def qmldir_entries(repo, d, files=None):
    """{name: (file, singleton)} of a module directory's qmldir (read through `files` when given: the selftest's mutants)."""
    out = {}
    rel = os.path.normpath(os.path.join(d, "qmldir"))
    text = read(repo, rel, files) if files is not None else (open(os.path.join(repo, rel), encoding="utf-8").read() if os.path.isfile(os.path.join(repo, rel)) else None)
    if text is None:
        return out
    for line in text.splitlines():
        m = re.match(r"^\s*(singleton\s+|internal\s+)?([A-Z]\w*)\s+(?:\d[\d.]*\s+)?(\S+\.(?:qml|js))\s*$", line)
        if m:
            out[m.group(2)] = (os.path.normpath(os.path.join(d, m.group(3))), (m.group(1) or "").strip() == "singleton")
    return out


def read(repo, rel, files):
    if rel not in files:
        p = os.path.join(repo, rel)
        files[rel] = open(p, encoding="utf-8").read() if os.path.isfile(p) else None
    return files[rel]


def closure(repo, files=None):
    """{relative path: source} of every file the lock can draw or compute with (see the module's text)."""
    files = {} if files is None else files
    roots = [os.path.relpath(p, repo) for p in sorted(glob.glob(os.path.join(repo, LOCK_DIR, "*.qml")))] + [FIELD, DIM]
    todo, seen, out = list(roots), set(), {}
    while todo:
        rel = os.path.normpath(todo.pop())
        if rel in seen:
            continue
        seen.add(rel)
        src = read(repo, rel, files)
        if src is None:
            out[rel] = None
            continue
        out[rel] = src
        here = os.path.dirname(rel)
        if rel.endswith(".js"):
            for path in re.findall(r'^\s*\.import\s+"([^"]+)"', src, re.M):
                todo.append(os.path.join(here, path))
            continue
        code = code_of(src)
        types = set(TYPE_USE.findall(code))
        if rel == FIELD:
            types -= FIELD_HELD_PARTS
        qualifiers = set(re.findall(r"\b([A-Z]\w*)\s*\.", code))
        # Quoted imports: a JavaScript file, or a directory whose files are types.
        scopes = [here]
        for path in re.findall(r'^\s*import\s+"([^"]+)"', src, re.M):
            target = os.path.normpath(os.path.join(here, path))
            if target.endswith(".js"):
                todo.append(target)
            else:
                scopes.append(target)
        for d in scopes:
            entries = qmldir_entries(repo, d, files)
            for t in types:
                if t in entries and not entries[t][1]:
                    f = entries[t][0]  # the engine follows the directory's qmldir, wherever it points
                else:
                    f = os.path.join(d, t + ".qml")
                if os.path.isfile(os.path.join(repo, f)) and os.path.normpath(f) != rel:
                    todo.append(f)
        # Module imports: their qmldir types (not singletons: data) and the JavaScript modules used as qualifiers.
        for mod in re.findall(r"^\s*import\s+([A-Za-z_][\w.]*)", src, re.M):
            d = module_dir(mod)
            if d is None:
                continue
            for name, (f, singleton) in qmldir_entries(repo, d, files).items():
                if f.endswith(".js") and name in qualifiers:
                    todo.append(f)
                elif f.endswith(".qml") and not singleton and name in types:
                    todo.append(f)
        made = ALLOWED_CREATE.get(rel)
        if made and made[0] in code_of(src, keep_strings=True):
            todo.append(made[1])
    return out


def statement_prefix(code, pos):
    """The text of the statement before `pos` (from the last newline, `;`, `{` or `}`)."""
    start = max(code.rfind(c, 0, pos) for c in "\n;{}") + 1
    return code[start:pos]


def statement_after(code, pos):
    """The rest of the statement from `pos`: up to a `;` or a line end outside brackets, a line that ends with an operator or a
    next line that starts with one carrying it on."""
    depth, i = 0, pos
    while i < len(code):
        c = code[i]
        if c in "([{":
            depth += 1
        elif c in ")]}":
            if depth == 0:
                break
            depth -= 1
        elif depth == 0 and c == ";":
            break
        elif depth == 0 and c == "\n":
            before = code[pos:i].rstrip()
            after = code[i:].lstrip()
            if before and not (before.endswith(tuple("=+-*/%&|^!?:,.<>")) or after.startswith(tuple("?:.&|+-*/%,^<>="))):
                break
        i += 1
    return code[pos:i]


def call_args(code, pos):
    """The arguments (stripped, split at the top level) of the call whose opening parenthesis ends at `pos`."""
    depth, args, start = 0, [], pos
    for i in range(pos, len(code)):
        c = code[i]
        if c in "([{":
            depth += 1
        elif c in ")]}":
            if depth == 0:
                args.append(code[start:i].strip())
                return args
            depth -= 1
        elif c == "," and depth == 0:
            args.append(code[start:i].strip())
            start = i + 1
    return args


def findings(files, writers=None):
    out = []
    writers = writers or {}
    for path, src in sorted(files.items()):
        if src is None:
            out.append(f"{path}: imported or instantiated by the lock but not found")
            continue
        code = code_of(src)
        lines = code.split("\n")

        def where(pos):
            n = code[:pos].count("\n")
            return f"{path}:{n + 1}: {lines[n].strip()[:80]}"
        # Rule 1: Appearance only as an allowed member, never bare or subscripted.
        for m in re.finditer(r"\bAppearance\b(\s*\.\s*(\w+)|\s*\[)?", code):
            member = m.group(2)
            if m.group(1) is None:
                out.append(f"{where(m.start())}: Appearance used bare (only Appearance.<allowed member>)")
            elif member is None:
                out.append(f"{where(m.start())}: Appearance subscripted (only Appearance.<allowed member>)")
            elif member in ALLOWED_APPEARANCE:
                continue
            elif path == FIELD and member == "colors" and re.fullmatch(r"\s*property color (" + "|".join(FIELD_DEFAULTS) + r"):\s*(Appearance\.withAlpha\(\s*)?", statement_prefix(code, m.start())):
                continue
            else:
                out.append(f"{where(m.start())}: reads Appearance.{member}, which follows the user's appearance (the lock draws the dark palette only)")
        # Rule 2: no Tokens colour but the dark one, no subscript.
        for m in re.finditer(r"\bTokens\s*(\.\s*(color\w*)|\[)", code):
            if m.group(2) is None:
                out.append(f"{where(m.start())}: Tokens subscripted (only Tokens.<name>)")
            elif m.group(2) != "colorDark":
                out.append(f"{where(m.start())}: reads Tokens.{m.group(2)} (only Tokens.colorDark on the lock)")
        # Lot 6 (ADR-0068): nor a light Mist value (its tint, grain, rim, edge or a class's light density).
        for m in re.finditer(r"\bTokens\s*\.\s*(mist\w*Light)\b", code):
            out.append(f"{where(m.start())}: reads Tokens.{m.group(1)}, the light Mist's (the lock draws the dark Mist only)")
        # Rule 3: no Qt palette (also bare: `pal: palette`), and nothing that says which appearance is chosen.
        # (QML only: a .pragma library script has no Item scope, so a `palette` there is its own name: Artwork.js's function.)
        for m in re.finditer(r"(?<![\w.])palette\b", code if path.endswith(".qml") else ""):
            out.append(f"{where(m.start())}: reads Qt's palette, which follows the platform theme's appearance")
        for m in re.finditer(r"\bSettings\s*\.\s*(dark|appearance)\b", code):
            out.append(f"{where(m.start())}: reads Settings.{m.group(1)}, the user's appearance")
        # Rule 4: no code built at run time.
        for m in re.finditer(r"\bcreateQmlObject\b", code):
            out.append(f"{where(m.start())}: builds QML from a string (createQmlObject)")
        for m in re.finditer(r"\bQt\s*\[", code):
            out.append(f"{where(m.start())}: Qt subscripted (Qt[\"createQmlObject\"] builds QML from a string)")
        allowed = ALLOWED_CREATE.get(path)
        with_strings = code_of(src, keep_strings=True)
        made = len(re.findall(r"\bcreateComponent\b", code))
        if made and not (allowed and made == 1 and with_strings.count(allowed[0]) == 1):
            out.append(f"{path}: Qt.createComponent (only Lock.qml's one of LockStills.qml)")
        for m in re.finditer(r"\bsetSource\s*\(", code):
            out.append(f"{where(m.start())}: setSource() (a Loader from a URL)")
        loader_ids = set()
        for m in re.finditer(r"\b(?:Lazy)?Loader\s*\{", code):
            depth, end = 0, len(code)
            for j in range(m.end() - 1, len(code)):
                depth += {"{": 1, "}": -1}.get(code[j], 0)
                if depth == 0:
                    end = j
                    break
            block = code[m.end():end]
            own = re.sub(r"\{[^{}]*\}", "", block)
            while own != (own := re.sub(r"\{[^{}]*\}", "", own)):
                pass
            if re.search(r"(^|[\s;])source\s*:", own):
                out.append(f"{where(m.start())}: a Loader with a source URL")
            idm = re.search(r"(^|[\s;])id\s*:\s*(\w+)", own)
            if idm:
                loader_ids.add(idm.group(2))
        if path.endswith(".qml") and re.match(r"\s*(?:pragma[^\n]*\n\s*|import[^\n]*\n\s*)*(?:Lazy)?Loader\s*\{", code):
            loader_ids.add("root")
        for lid in loader_ids:
            for m in re.finditer(r"\b" + lid + r"\s*\.\s*source\s*=(?!=)", code):
                out.append(f"{where(m.start())}: a Loader's source set to a URL")
        # Rule 5: types, and the JavaScript's imports.
        if path.endswith(".js"):
            for mod in re.findall(r"^\s*\.import\s+([A-Za-z_][\w.]*)", src, re.M):
                out.append(f"{path}: imports the module {mod} (a lock script imports files only)")
            continue
        types = set(TYPE_USE.findall(code))
        allowed_types = ALLOWED_TYPES.get(path)
        if allowed_types is None:
            out.append(f"{path}: a file the lock reaches that this check does not know (add its types to ALLOWED_TYPES after a review)")
        elif types - allowed_types:
            out.append(f"{path}: instantiates {', '.join(sorted(types - allowed_types))} (allowed: {', '.join(sorted(allowed_types))}); a shared part "
                       "whose default colours follow the appearance draws light on the dark lock")
    # Rule 6: the view's palette and its field's colours.
    view = code_of(files.get(VIEW) or "")
    if not re.search(r"^\s*readonly property var colors: Appearance\.darkColors\s*$", view, re.M):
        out.append(f"{VIEW}: its palette is not Appearance.darkColors")
    field = re.search(r"\bPasswordField\s*\{", view)
    if not field or len(re.findall(r"\bPasswordField\s*\{", view)) != 1:
        out.append(f"{VIEW}: not exactly one PasswordField")
    else:
        depth, i = 0, field.end() - 1
        for j in range(field.end() - 1, len(view)):
            depth += {"{": 1, "}": -1}.get(view[j], 0)
            if depth == 0:
                i = j
                break
        body = view[field.end():i]
        wanted = {"textColor": r"root\.colors\.text", "placeholderColor": r"root\.colors\.textSecondary",
                  "fillColor": r"Appearance\.withAlpha\(root\.colors\.shadow, Tokens\.lockFieldFillOpacity\)",
                  "selectionColor": r"root\.colors\.accent", "selectedTextColor": r"root\.colors\.accentText", "focusRing": r"false"}
        for prop, value in wanted.items():
            if not re.search(r"^\s*" + prop + r":\s*" + value + r"\s*$", body, re.M):
                out.append(f"{VIEW}: its PasswordField does not set {prop} to {value.replace(chr(92), '')} (the field's default follows the appearance)")
    # Lot 6 (ADR-0068): the dark Mist. Its tint is the palette's own (no other tint is read anywhere in the view or in LockMist),
    # every density is the lock class's dark one, the grain is given the dark Mist's colour and strength, and the clock the
    # palette's text. Since ADR-0071's amendment the Mist is LockMist (one, in the view, with no Mist of the view's own), the
    # clock LockClock's ClockText (the colour LockView gives it).
    mist = code_of(files.get(MIST) or "")
    if not re.search(r"^\s*readonly property var colors: Appearance\.darkColors\s*$", mist, re.M):
        out.append(f"{MIST}: its palette is not Appearance.darkColors")
    if len(blocks(view, "LockMist")) != 1:
        out.append(f"{VIEW}: not exactly one LockMist")
    for path, code in ((VIEW, view), (MIST, mist)):
        for m in re.finditer(r"\bmaterialTint\b", code):
            if not re.search(r"root\.colors\.materialTint$", code[:m.end()]):
                out.append(f"{path}: a Mist tint that is not its palette's (root.colors.materialTint)")
    if not re.search(r"^\s*readonly property color tint: MistPhase\.open\(MistPhase\.valid\(root\.phase\), Appearance\.effectiveTransparency, "
                     r"Appearance\.increaseContrast\)\s*\? MistPhase\.colours\(root\.phase, Tokens\)\.dark : root\.colors\.materialTint\s*$", mist, re.M) \
            or len(re.findall(r"\bMistPhase\s*\.\s*colours\b", mist + view)) != 1:
        out.append(f"{MIST}: its tint is not the dark Mist's, the palette's or its hour's (MistPhase.colours(...).dark)")
    drawn = [call_args(mist, m.end())[0] for m in re.finditer(r"\bAppearance\s*\.\s*withAlpha\s*\(", mist)]
    if len(drawn) != 3 or set(drawn) != {"root.tint"} or re.search(r"\bTokens\s*\.\s*mistTint", mist + view):
        out.append(f"{MIST}: a plane of the Mist drawn in another colour than its tint (root.tint)")
    densities = []
    for path in (VIEW, MIST):
        strings = code_of(files.get(path) or "", keep_strings=True)
        densities += [call_args(strings, m.end()) for m in re.finditer(r"\bAppearance\s*\.\s*mistDensity\s*\(", strings)]
    if not densities or any(len(d) != 3 or d[0] != '"lock"' or d[2] != "true" for d in densities):
        out.append(f"{MIST}: its Mist's density is not the lock class's dark one (Appearance.mistDensity(\"lock\", t, true))")
    grains = blocks(mist, "MistGrain")
    if blocks(view, "MistGrain") or len(grains) != 1 or not re.search(r"^\s*grainColor:\s*Tokens\.mistGrainDark\s*$", grains[0][1], re.M) \
            or not re.search(r"^\s*strength:\s*Tokens\.mistGrainStrengthDark\s*$", grains[0][1], re.M):
        out.append(f"{MIST}: not exactly one MistGrain (and none in the view), in the dark Mist's colour and strength")
    clock = code_of(files.get(CLOCK) or "")
    clocks = blocks(clock, "ClockText")
    if blocks(view, "ClockText") or len(clocks) != 1 or not re.search(r"^\s*color:\s*root\.textColor\s*$", clocks[0][1], re.M):
        out.append(f"{CLOCK}: not exactly one ClockText (and none in the view), in the colour its host gives")
    for part in ("LockClock", "AccountPicture", "LockMessage"):
        found = blocks(view, part)
        if not found or any(not re.search(r"^\s*textColor:\s*root\.colors\.text\s*$", b[1], re.M) for b in found):
            out.append(f"{VIEW}: a {part} without the palette's text colour (textColor: root.colors.text)")
    fcode = code_of(files.get(FIELD) or "")
    icons = blocks(fcode, "Icon")
    if len(icons) != 1 or not re.search(r"^\s*color:\s*root\.textColor\s*$", icons[0][1], re.M):
        out.append(f"{FIELD}: not exactly one Icon, taking the field's text colour (an Icon's default follows the appearance)")
    frames = blocks(fcode, "FieldFrame")
    if blocks(fcode, "FocusRing") or len(frames) != 1 or not re.search(r"^\s*color:\s*root\.fillColor\s*$", frames[0][1], re.M) \
            or not re.search(r"^\s*edgeShown:\s*root\.focusRing\s*$", frames[0][1], re.M) \
            or not re.search(r"^\s*ringShown:\s*root\.focusRing\s*&&", frames[0][1], re.M) or re.search(r"^\s*fieldBorder:", frames[0][1], re.M):
        out.append(f"{FIELD}: not exactly one FieldFrame, with the field's fill, its edge and ring only when the host asks, and no "
                   "FocusRing of the field's own (the box's edge and ring follow the appearance)")
    # Rule 7: nothing outside the lock writes an appearance into it (a Binding on Lock, or Lock.<property> = ...), from any
    # file of the security tree (Idle.qml and SecurityHost.qml write into Lock). A Binding's whole body is read, its braced
    # blocks included (the opus review of 39670f1f, NIT: `value: { return Appearance.dark; }`), and an assignment's whole
    # statement, over several lines and through brackets (`Lock.x = Qt.binding(() => {...})`), also subscripted (`Lock["x"] =`).
    for wpath, wsrc in sorted(writers.items()):
        wcode = code_of(wsrc)
        values = [b[0] for b in blocks(wcode, "Binding") if re.search(r"(^|[\s;])target\s*:\s*Lock\b", b[1])]
        values += [statement_after(wcode, m.end()) for m in re.finditer(r"\bLock\s*(?:\.\s*\w+|\[[^\]]*\])\s*=(?!=)", wcode)]
        for v in values:
            if re.search(r"\bAppearance\b|(?<![\w.])palette\b|\bSettings\s*\.\s*(dark|appearance)\b", v):
                out.append(f"{wpath}: writes an appearance into Lock ({v.strip()[:80]})")
    return out


def writers_of(repo, files, overrides=None):
    """The security tree's files outside the closure (they may write into Lock: rule 7)."""
    out = {}
    for p in sorted(glob.glob(os.path.join(repo, "shell/security/**/*.qml"), recursive=True)) + sorted(glob.glob(os.path.join(repo, "shell/security/**/*.js"), recursive=True)):
        rel = os.path.relpath(p, repo)
        if rel not in files:
            out[rel] = (overrides or {}).get(rel) or open(p, encoding="utf-8").read()
    return out


def clock_text_findings(src):
    """ClockText draws the time in the colour its host gives, and names no other."""
    if re.findall(r"^\s*color:\s*(.*?)\s*$", code_of(src or ""), re.M) != ["root.color"]:
        return [f"{CLOCK_TEXT}: its colour is not its host's alone (color: root.color)"]
    return []


def text_face_findings(src):
    """TextFace, the singleton that ClockText reads and that closure() does not follow: a family and axes, no colour and nothing of the
    appearance (the security review of 2026-12-31)."""
    code = code_of(src or "")
    return [f"{TEXT_FACE}: {word}: the clock of the lock reads this singleton, which gives a family and axes only"
            for word in ("Appearance", "color", "Tokens.color") if re.search(r"\b" + re.escape(word), code)] or ([] if "function axes" in code else [f"{TEXT_FACE}: not found"])


def held_frame_findings(src):
    """FieldFrame, the field's held box (rule 6): it draws its edge only when told (edgeShown) and its one FocusRing only when
    told (ringShown), so a field that turns its ring off shows neither."""
    code = code_of(src or "")
    out = []
    rings = blocks(code, "FocusRing")
    if len(rings) != 1 or not re.search(r"^\s*visible:\s*root\.ringShown\s*$", rings[0][1], re.M):
        out.append(f"{FIELD_FRAME}: not exactly one FocusRing, shown only when told (ringShown)")
    if not re.search(r"^\s*border\.width:\s*root\.edgeShown\s*&&", code, re.M) or len(re.findall(r"\bborder\.width\s*:", code)) != 1:
        out.append(f"{FIELD_FRAME}: its edge is not drawn only when told (border.width: root.edgeShown && ...)")
    if set(re.findall(r"\b([A-Z]\w*)\s*\{", code)) - {"Rectangle", "FocusRing"}:
        out.append(f"{FIELD_FRAME}: draws more than its box and its ring")
    return out


def main(argv):
    if argv[:1] == ["--selftest"]:
        repo = argv[1]
        base_files = {}
        files = closure(repo, base_files)
        base = findings(files, writers_of(repo, files)) + held_frame_findings(read(repo, FIELD_FRAME, base_files)) + text_face_findings(read(repo, TEXT_FACE, base_files)) + clock_text_findings(read(repo, CLOCK_TEXT, base_files))
        ok = not base
        print(("PASS" if ok else "FAIL") + ": lock palette selftest: the tree is clean (" + str(len(files)) + " files: " + ", ".join(sorted(files)) + ")"
              + ("" if ok else " [" + "; ".join(base) + "]"))
        anchor = "    component TextShadow: MultiEffect {"
        machine = "shell/security/LockMachine.js"
        mutants = [
            ("an Icon in LockView (its glyph follows the appearance)", {VIEW: lambda s: s.replace(anchor, "    Icon {\n        name: \"lock\"\n    }\n" + anchor, 1)}),
            ("a Button in LockView", {VIEW: lambda s: s.replace(anchor, "    Button {\n        text: \"x\"\n    }\n" + anchor, 1)}),
            ("Appearance.highlight in LockView", {VIEW: lambda s: s.replace(anchor, "    readonly property color probe: Appearance.highlight\n" + anchor, 1)}),
            ("Appearance.colors in LockView", {VIEW: lambda s: s.replace(anchor, "    readonly property color probe: Appearance.colors.text\n" + anchor, 1)}),
            ("Appearance.buttonFill in LockView", {VIEW: lambda s: s.replace(anchor, "    readonly property color probe: Appearance.buttonFill\n" + anchor, 1)}),
            ("Appearance.iconTint in the stills", {"shell/security/lock/LockStills.qml": lambda s: s.rstrip("\n").rstrip("}") + "    readonly property color probe: Appearance.iconTint\n}\n"}),
            ("a Material in LockView", {VIEW: lambda s: s.replace(anchor, "    Material {\n    }\n" + anchor, 1)}),
            ("Appearance aliased in LockView", {VIEW: lambda s: s.replace(anchor, "    readonly property var look: Appearance\n" + anchor, 1)}),
            ("Appearance spelled with spaces in LockView", {VIEW: lambda s: s.replace(anchor, "    readonly property color probe: Appearance . windowSecondary\n" + anchor, 1)}),
            ("a light Tokens colour on the lock surface", {LOCK: lambda s: s.replace("color: root.groundOf(\"\")", "color: Tokens.colorLight.shadow", 1)}),
            ("the view's palette following the appearance", {VIEW: lambda s: s.replace("readonly property var colors: Appearance.darkColors", "readonly property var colors: Appearance.colors", 1)}),
            ("the field's focus ring left on", {VIEW: lambda s: s.replace("                focusRing: false\n", "", 1)}),
            ("the field's text colour left to its default", {VIEW: lambda s: s.replace("                textColor: root.colors.text\n", "", 1)}),
            ("the field's selection left to its default", {VIEW: lambda s: s.replace("                selectionColor: root.colors.accent\n", "", 1)}),
            ("the field's default read from another member", {FIELD: lambda s: s.replace("property color textColor: Appearance.colors.text", "property color textColor: Appearance.inactiveFill", 1)}),
            ("Appearance.colors outside the field's defaults", {FIELD: lambda s: s.rstrip("\n").rstrip("}") + "    readonly property color probe: Appearance.colors.text\n}\n"}),
            ("the field's Icon left to its default colour", {FIELD: lambda s: s.replace("            color: root.textColor\n", "", 1)}),
            ("the field's FocusRing shown whatever the host asks", {FIELD: lambda s: s.replace("ringShown: root.focusRing && input.activeFocus", "ringShown: input.activeFocus", 1)}),
            ("the field's box edged whatever the host asks", {FIELD: lambda s: s.replace("edgeShown: root.focusRing\n", "edgeShown: true\n", 1)}),
            ("the field's box left to its own fill", {FIELD: lambda s: s.replace("        color: root.fillColor\n", "", 1)}),
            ("a FocusRing of the field's own beside its box", {FIELD: lambda s: s.rstrip("\n").rstrip("}") + "    FocusRing {\n        visible: root.focusRing && input.activeFocus\n    }\n}\n"}),
            ("the box's ring shown whatever it is told", {FIELD_FRAME: lambda s: s.replace("visible: root.ringShown", "visible: true", 1)}),
            ("the box's edge drawn whatever it is told", {FIELD_FRAME: lambda s: s.replace("border.width: root.edgeShown && (", "border.width: (", 1)}),
            ("the idle dim in the current palette", {DIM: lambda s: s.replace("color: Tokens.colorDark.shadow", "color: Appearance.colors.shadow", 1)}),
            ("a FocusRing in LockView", {VIEW: lambda s: s.replace(anchor, "    FocusRing {\n    }\n" + anchor, 1)}),
            # The delta opus review of 0edece99, MINOR-1: the JavaScript the lock imports, and an allowed type that draws.
            ("MINOR-1: LockMachine.js importing Grassfield.Ui and returning its palette, used by LockView",
             {machine: lambda s: s.replace(".pragma library\n", ".pragma library\n.import Grassfield.Ui as Ui\n", 1) + "\nfunction textColor() {\n    return Ui.Appearance.colors.text;\n}\n",
              VIEW: lambda s: s.replace("                textColor: root.colors.text\n", "                textColor: Machine.textColor()\n", 1)}),
            ("MINOR-1: LockMachine.js reading Appearance from a qualifier alone",
             {machine: lambda s: s + "\nfunction tint(ui) {\n    return ui.Appearance.colors.text;\n}\n"}),
            ("MINOR-1: a JavaScript file of the lock importing another that reads the palette",
             {machine: lambda s: s.replace(".pragma library\n", ".pragma library\n.import \"../lib/RunMode.js\" as RunModeAgain\n", 1),
              "shell/lib/RunMode.js": lambda s: s + "\nfunction probe(a) {\n    return a.Appearance.highlight;\n}\n"}),
            ("MINOR-1: GrassfieldArtwork (an allowed type that draws) reading the palette",
             {"ui/Grassfield/Ui/GrassfieldArtwork.qml": lambda s: s.replace("import QtQuick.Shapes\n", "import QtQuick.Shapes\nimport Grassfield.Ui\n", 1).rstrip("\n").rstrip("}") + "    readonly property color probe: Appearance.colors.text\n}\n"}),
            ("ADR-0131: GrassfieldHills (the pictures) drawing in the accent colour", {"ui/Grassfield/Ui/GrassfieldHills.qml": lambda s: s.rstrip("\n").rstrip("}") + "    readonly property color planted: Appearance.accent\n}\n"}),
            ("ADR-0131: GrassfieldHills instantiating an Icon", {"ui/Grassfield/Ui/GrassfieldHills.qml": lambda s: s.rstrip("\n").rstrip("}") + "    Icon {\n    }\n}\n"}),
            ("MINOR-1: GrassfieldArtwork instantiating an Icon", {"ui/Grassfield/Ui/GrassfieldArtwork.qml": lambda s: s.rstrip("\n").rstrip("}") + "    Icon {\n    }\n}\n"}),
            ("NIT-1: Qt's palette in LockView", {VIEW: lambda s: s.replace(anchor, "    readonly property color probe: palette.windowText\n" + anchor, 1)}),
            ("NIT-2: createQmlObject of an Icon in LockView", {VIEW: lambda s: s.replace(anchor, "    property var made: Qt.createQmlObject(\"import Grassfield.Ui; Icon {}\", root)\n" + anchor, 1)}),
            ("NIT-2: Qt.createComponent in LockView", {VIEW: lambda s: s.replace(anchor, "    property var made: Qt.createComponent(\"Other.qml\")\n" + anchor, 1)}),
            ("NIT-2: a Loader source URL in LockView", {VIEW: lambda s: s.replace(anchor, "    Loader {\n        source: \"Other.qml\"\n    }\n" + anchor, 1)}),
            ("NIT-2: the lock's view loader given a source URL", {"shell/security/lock/LockViewLoader.qml": lambda s: s.replace("        root.sourceComponent = view;\n", "        root.sourceComponent = view;\n        root.source = \"Other.qml\";\n", 1)}),
            ("NIT-2: setSource on the view loader", {"shell/security/lock/LockViewLoader.qml": lambda s: s.replace("        root.sourceComponent = view;\n", "        root.sourceComponent = view;\n        root.setSource(\"Other.qml\", {});\n", 1)}),
            ("NIT-3: Tokens subscripted", {LOCK: lambda s: s.replace("color: root.groundOf(\"\")", "color: Tokens[\"colorLight\"].shadow", 1)}),
            ("NIT-3: Appearance subscripted", {VIEW: lambda s: s.replace(anchor, "    readonly property color probe: Appearance[\"colors\"].text\n" + anchor, 1)}),
            # The delta opus review of 00eff2bd: MINOR-A, MINOR-C and the NITs that passed.
            ("MINOR-A: a second Icon with a nested block in PasswordField", {FIELD: lambda s: s.rstrip("\n").rstrip("}") + "    Icon {\n        anchors {\n            left: parent.left\n        }\n        name: \"lock\"\n    }\n}\n"}),
            ("MINOR-A: the field's Icon colour hidden behind a nested block", {FIELD: lambda s: s.replace("            color: root.textColor\n", "            anchors {\n                centerIn: parent\n            }\n", 1)}),
            ("MINOR-C: a template literal reading the palette", {VIEW: lambda s: s.replace(anchor, "    readonly property color probe: `${Appearance.colors.text}`\n" + anchor, 1)}),
            ("MINOR-C: a template literal building QML", {VIEW: lambda s: s.replace(anchor, "    readonly property string probe: `${Qt.createQmlObject(\"import QtQuick; Item {}\", root)}`\n" + anchor, 1)}),
            ("NIT: Settings.dark in LockView", {VIEW: lambda s: s.replace(anchor, "    readonly property color probe: Settings.dark ? \"white\" : \"black\"\n" + anchor, 1)}),
            ("NIT: Qt's palette aliased", {VIEW: lambda s: s.replace(anchor, "    readonly property var pal: palette\n" + anchor, 1)}),
            ("NIT: Qt.createComponent named without a call", {VIEW: lambda s: s.replace(anchor, "    readonly property var make: Qt.createComponent\n" + anchor, 1)}),
            ("NIT: Qt subscripted", {VIEW: lambda s: s.replace(anchor, "    property var made: Qt[\"createQmlObject\"](\"import QtQuick; Item {}\", root)\n" + anchor, 1)}),
            ("NIT: the lock's qmldir mapping a type elsewhere", {"shell/security/lock/qmldir": lambda s: s.replace("LockStill 1.0 LockStill.qml", "LockStill 1.0 ../polkit/AuthDialog.qml", 1)}),
            ("NIT: SecurityHost writing an appearance into Lock", {"shell/security/host/SecurityHost.qml": lambda s: s.replace("    Binding {\n        target: Lock\n        property: \"authorizing\"", "    Binding {\n        target: Lock\n        property: \"fromDim\"\n        value: Appearance.dark\n    }\n    Binding {\n        target: Lock\n        property: \"authorizing\"", 1)}),
            ("NIT: Idle assigning an appearance into Lock", {"shell/security/idle/Idle.qml": lambda s: s.rstrip("\n").rstrip("}") + "    function probe(): void {\n        Lock.fromDim = Settings.dark;\n    }\n}\n"}),
            # The opus review of 39670f1f, NITs: a string holding a brace inside ${...}; a Binding's value in a braced block; an
            # assignment carried over lines or subscripted.
            ("NIT: a string with a closing brace inside a template literal's ${...}", {VIEW: lambda s: s.replace(anchor, "    readonly property color probe: `${\"}\" && Appearance.colors.text}`\n" + anchor, 1)}),
            ("NIT: a nested template literal inside ${...}", {VIEW: lambda s: s.replace(anchor, "    readonly property color probe: `${`}` && Appearance.colors.text}`\n" + anchor, 1)}),
            ("NIT: a comment with a brace inside ${...}", {VIEW: lambda s: s.replace(anchor, "    readonly property color probe: `${/* } */ Appearance.colors.text}`\n" + anchor, 1)}),
            ("NIT: SecurityHost binding Lock to an appearance from a braced block", {"shell/security/host/SecurityHost.qml": lambda s: s.replace("    Binding {\n        target: Lock\n        property: \"authorizing\"", "    Binding {\n        target: Lock\n        property: \"fromDim\"\n        value: {\n            return Appearance.dark;\n        }\n    }\n    Binding {\n        target: Lock\n        property: \"authorizing\"", 1)}),
            ("NIT: Idle assigning an appearance into Lock over two lines", {"shell/security/idle/Idle.qml": lambda s: s.replace("    onDisplayOffChanged: Lock.displaysOff = root.displayOff\n", "    onDisplayOffChanged: Lock.displaysOff = root.displayOff\n        && !Settings.dark\n", 1)}),
            ("NIT: Idle assigning an appearance into Lock through Qt.binding", {"shell/security/idle/Idle.qml": lambda s: s.rstrip("\n").rstrip("}") + "    function probe(): void {\n        Lock.fromDim = Qt.binding(() => {\n            return Appearance.dark;\n        });\n    }\n}\n"}),
            ("NIT: Idle assigning an appearance into Lock subscripted", {"shell/security/idle/Idle.qml": lambda s: s.rstrip("\n").rstrip("}") + "    function probe(): void {\n        Lock[\"fromDim\"] = Settings.dark;\n    }\n}\n"}),
            ("NIT-3: a second statement on the field's default line", {FIELD: lambda s: s.replace("property color textColor: Appearance.colors.text", "property color textColor: Appearance.colors.text; property color probe: Appearance.colors.danger", 1)}),
            # Lot 6 (ADR-0068): the lock in Highland Mist, its clock in the heading face.
            ("lot 6: the Mist's alpha read for the appearance (Appearance.mistAlpha follows it)", {VIEW: lambda s: s.replace(anchor, "    readonly property real probe: Appearance.mistAlpha(\"lock\", 0.25, \"\", Qt.rect(0, 0, 0, 0))\n" + anchor, 1)}),
            ("lot 6: the Mist's density of the appearance (Appearance.dark)", {MIST: lambda s: s.replace("Appearance.mistDensity(\"lock\", scrim.transparency, true)", "Appearance.mistDensity(\"lock\", scrim.transparency, Appearance.dark)", 1)}),
            ("lot 6: the Mist's density of the light appearance", {MIST: lambda s: s.replace("Appearance.mistDensity(\"lock\", scrim.transparency, true)", "Appearance.mistDensity(\"lock\", scrim.transparency, false)", 1)}),
            ("lot 6: another class's density on the lock", {MIST: lambda s: s.replace("Appearance.mistDensity(\"lock\", scrim.transparency, true)", "Appearance.mistDensity(\"panel\", scrim.transparency, true)", 1)}),
            ("lot 6: the Mist's tint of the appearance", {MIST: lambda s: s.replace("Appearance.withAlpha(root.tint, scrim.nearAlpha)", "Appearance.withAlpha(Appearance.colors.materialTint, scrim.nearAlpha)", 1)}),
            ("Q-52: the light Mist's tint of the hour", {MIST: lambda s: s.replace("MistPhase.colours(root.phase, Tokens).dark", "MistPhase.colours(root.phase, Tokens).light", 1)}),
            ("Q-52: the hour's tint without the gates of the Mist", {MIST: lambda s: s.replace("MistPhase.open(MistPhase.valid(root.phase), Appearance.effectiveTransparency, Appearance.increaseContrast)", "MistPhase.valid(root.phase)", 1)}),
            ("lot 6: the Mist's tint from the light tokens", {MIST: lambda s: s.replace("Appearance.withAlpha(root.tint, scrim.farAlpha)", "Appearance.withAlpha(Tokens.mistTintLight, scrim.farAlpha)", 1)}),
            ("lot 6: the grain in the light Mist's colour", {MIST: lambda s: s.replace("grainColor: Tokens.mistGrainDark", "grainColor: Tokens.mistGrainLight", 1)}),
            ("lot 6: the grain at the light Mist's strength", {MIST: lambda s: s.replace("strength: Tokens.mistGrainStrengthDark", "strength: Tokens.mistGrainStrengthLight", 1)}),
            ("lot 6: the clock in the appearance's text colour", {VIEW: lambda s: s.replace("        date: FixedTime.date(clock.date)\n        textColor: root.colors.text\n", "        date: FixedTime.date(clock.date)\n        textColor: Appearance.colors.text\n", 1)}),
            ("ADR-0071: the clock left to LockClock's default colour", {VIEW: lambda s: s.replace("        date: FixedTime.date(clock.date)\n        textColor: root.colors.text\n", "        date: FixedTime.date(clock.date)\n", 1)}),
            ("ADR-0071: LockClock's ClockText in the appearance's text colour", {CLOCK: lambda s: s.replace("        color: root.textColor\n        Accessible.role: Accessible.StaticText\n        Accessible.name: qsTr(\"Time", "        color: Appearance.colors.text\n        Accessible.role: Accessible.StaticText\n        Accessible.name: qsTr(\"Time", 1)}),
            ("ADR-0071: a ClockText of the view's own", {VIEW: lambda s: s.replace(anchor, "    ClockText {\n        color: root.colors.text\n    }\n" + anchor, 1)}),
            ("ADR-0071: no Mist on the lock", {VIEW: lambda s: s.replace("    LockMist {\n        id: scrim\n", "    Item {\n        id: scrim\n", 1)}),
            ("ADR-0071: LockMist's palette following the appearance", {MIST: lambda s: s.replace("readonly property var colors: Appearance.darkColors", "readonly property var colors: Appearance.colors", 1)}),
            ("ADR-0071: the error line in its default colour, not the palette's", {VIEW: lambda s: s.replace("            capsLock: field.capsLock\n            hint: root.readerReady ? qsTr(\"Or touch the fingerprint reader\") : \"\"\n            textColor: root.colors.text\n", "            capsLock: field.capsLock\n            hint: root.readerReady ? qsTr(\"Or touch the fingerprint reader\") : \"\"\n", 1)}),
            ("ADR-0071: the initials disc reading the palette", {AVATAR: lambda s: s.replace("    property color fillColor: Tokens.colorDark.fill\n", "    property color fillColor: Appearance.colors.fill\n", 1)}),
            ("ADR-0071: LockMessage reading a light Tokens colour", {MESSAGE: lambda s: s.replace("Tokens.colorDark.text", "Tokens.colorLight.text", 1)}),
            ("VQ-096: an Icon in the hover's fade", {FADE: lambda s: s.rstrip("\n").rstrip("}") + "    readonly property Item probe: Icon {\n    }\n}\n"}),
            ("VQ-096: a type of the appearance put on a property", {VIEW: lambda s: s.replace("HoverFade on opacity {}", "Glide on opacity {}", 1)}),
            ("ADR-0071: the cue instantiating an Icon", {CUE: lambda s: s.rstrip("\n").rstrip("}") + "    readonly property Item probe: Icon {\n    }\n}\n"}),
            ("lot 6: ClockText reading the palette", {"ui/Grassfield/Ui/ClockText.qml": lambda s: s.rstrip("\n").rstrip("}") + "    readonly property color probe: Appearance.colors.text\n}\n"}),
            ("lot 6: ClockText's time left to a default colour of the appearance", {"ui/Grassfield/Ui/ClockText.qml": lambda s: s.replace("        color: root.color\n", "        color: Appearance.colors.text\n", 1)}),
            ("ClockText's time in a colour of its own", {CLOCK_TEXT: lambda s: s.replace("        color: root.color\n", "        color: \"black\"\n", 1)}),
            ("ClockText's time in a colour that TextFace takes from the appearance", {
                TEXT_FACE: lambda s: s.replace("QtObject {\n", "QtObject {\n    readonly property var tint: Appearance.colors.text\n", 1),
                "ui/Grassfield/Ui/ClockText.qml": lambda s: s.replace("        color: root.color\n", "        color: TextFace.tint\n", 1)}),
            ("lot 6: ClockText instantiating an Icon", {"ui/Grassfield/Ui/ClockText.qml": lambda s: s.rstrip("\n").rstrip("}") + "    Icon {\n    }\n}\n"}),
            ("lot 6: MistGrain reading the appearance", {"ui/Grassfield/Ui/MistGrain.qml": lambda s: s.replace("    property real radius: 0\n", "    property real radius: 0\n    readonly property bool probe: Appearance.dark\n", 1)}),
            ("lot 6: a second MistGrain in the light Mist's colour", {VIEW: lambda s: s.replace(anchor, "    MistGrain {\n        grainColor: Tokens.mistGrainLight\n        strength: Tokens.mistGrainStrengthLight\n    }\n" + anchor, 1)}),
            ("ADR-0071: a second MistGrain in LockMist", {MIST: lambda s: s.replace("        MistGrain {\n", "        MistGrain {\n            grainColor: Tokens.mistGrainDark\n            strength: Tokens.mistGrainStrengthDark\n        }\n        MistGrain {\n", 1)}),
        ]
        for what, changes in mutants:
            mutated = dict(base_files)
            stale = False
            for path, change in changes.items():
                before = read(repo, path, mutated)
                after = change(before or "")
                if after == before:
                    stale = True
                mutated[path] = after
            if stale:
                print(f"FAIL: lock palette selftest: the mutant '{what}' does not apply (stale)")
                ok = False
                continue
            mfiles = closure(repo, mutated)
            found = findings(mfiles, writers_of(repo, mfiles, mutated)) + held_frame_findings(read(repo, FIELD_FRAME, mutated)) + text_face_findings(read(repo, TEXT_FACE, mutated)) + clock_text_findings(read(repo, CLOCK_TEXT, mutated))
            print(("PASS" if found else "FAIL") + f": lock palette selftest: {what} is found" + (f" ({found[0]})" if found else ""))
            ok = ok and bool(found)
        return 0 if ok else 1
    files = closure(argv[0])
    found = findings(files, writers_of(argv[0], files)) + held_frame_findings(read(argv[0], FIELD_FRAME, {})) + text_face_findings(read(argv[0], TEXT_FACE, {})) + clock_text_findings(read(argv[0], CLOCK_TEXT, {}))
    for f in found:
        print("lock palette: " + f)
    if not found:
        print("lock palette: ok")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
