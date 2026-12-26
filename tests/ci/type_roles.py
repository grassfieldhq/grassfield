#!/usr/bin/env python3
"""Fraunces stays in its display roles, and every text takes its family through Appearance (cahier des charges R-5.3.1, R-5.3.2;
docs/design-system.md section 5; CLAUDE.md section 3; finish plan J3).

  python3 -I tests/ci/type_roles.py             check shell/, apps/, ui/Grassfield/ and packaging/greetd/ui, exit 1 on any problem
  python3 -I tests/ci/type_roles.py --selftest  the scanner on fixed samples, with negative controls

1. Fraunces (the heading face) is read in three places only: HeadingFont (the font), Heading (the page, small and large titles)
   and ClockText (the clock). A file that reads it (HeadingFont, typography.headingFamily or the clock's tokens) or instantiates
   one of its components (Heading, ClockText, LockClock) is a display surface listed in DISPLAY with its reason: the clock and the
   lock and login faces, page titles (Settings, the Store, About, the Apps panel, the Feed), the first launch. A
   menu, a control or the menu bar is never one (FORBIDDEN): listing it there fails, and so does an entry that no longer reads
   Fraunces, so the list cannot rot.
2. A text's family comes from Appearance: `font.family:` is Appearance.fontFamily (Inter), Appearance.fontFamilyFor(size) (Inter
   Display from typography.displayFrom), HeadingFont.family (inside the components above) or the monospace token
   (Tokens.typographyMonoFamily: code, figures that line up). Anything else (a string, another token, a Qt.font() family) bypasses
   the fallback and the display cut, and fails unless FAMILY_ALLOWED gives the file and its reason. With fontFamilyFor, the tracking
   is Appearance.trackingFor (Inter Display carries its own spacing): Appearance.tracking() beside it fails.
3. A text set at typography.displayFrom (20) or more in Appearance.fontFamily misses the display cut (R-5.3.1): it takes
   Appearance.fontFamilyFor(size), unless DISPLAY_CUT_ALLOWED gives the file and its reason. The size is read from the token its
   font.pixelSize names (ui/Grassfield/Ui/Tokens.qml, references followed; a text scaled by Text Size is read at 1).
"""
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOTS = ("shell", "apps", "ui/Grassfield", "packaging/greetd/ui")
# The components that draw Fraunces, and the font itself: they are where the face is set.
FACE = {
    "ui/Grassfield/Ui/HeadingFont.qml": "the font: loads Fraunces and gives its axes",
    "ui/Grassfield/Ui/Heading.qml": "the heading component: page, small and large titles (R-5.3.5)",
    "ui/Grassfield/Ui/ClockText.qml": "the clock component (R-5.3.2: the clock and the lock screen)",
}
# Display surfaces that use Fraunces through the components, each with its role.
DISPLAY = {
    "ui/Grassfield/Ui/LockClock.qml": "the lock and login faces' clock",
    "shell/security/lock/LockView.qml": "the lock screen's clock (R-5.3.2)",
    "packaging/greetd/ui/GreeterScreen.qml": "the login screen's clock (R-5.3.2, the lock face)",
    "shell/saver/SaverView.qml": "the screen saver's clock",
    "shell/widgets/builtin/clock/Clock.qml": "the desktop's Clock widget (the clock role)",
    "apps/settings/qml/SettingsPage.qml": "a Settings pane's page title (R-5.3.2)",
    "apps/settings/qml/AboutWindow.qml": "About Grassfield's title (R-5.3.2)",
    "apps/store/qml/PageTitle.qml": "a Store page's title (R-5.3.2)",
    "apps/store/qml/SectionHeading.qml": "a Store page's section titles (Heading small, docs/design-system.md section 5)",
    "apps/store/qml/HeroCard.qml": "the Store's hero title (docs/design-system.md section 5)",
    "shell/apps/AppsWindow.qml": "the Apps panel's title, the page role of a whole surface",
    "shell/notifications/FeedHead.qml": "the Feed's title, the small heading of the panel (R-4.8.5)",
    "apps/settings/qml/SaverThumbnail.qml": "the screen saver's preview in Settings: its clock, drawn as the saver draws it",
}
# Generated: the token definitions themselves.
SKIP = {"ui/Grassfield/Ui/Tokens.qml"}
# Where Fraunces never goes (R-5.3.2): menus, controls, the menu bar, Search, tables.
FORBIDDEN = re.compile(r"(^shell/menubar/|^shell/search/|/Menu[A-Z]\w*\.qml$|/(Button|ToolButton|CheckBox|RadioButton|ComboBox|"
                       r"Switch|Toggle|Slider|SpinBox|TextField|SearchField|SegmentedControl|Tooltip|PopupMenu|CapsuleButton)\.qml$|"
                       r"/(FileList|ProcessList|ColumnView)\.qml$)")
READS = re.compile(r"\bHeadingFont\b|\bTokens\.typographyHeadingFamily\b|\bTokens\.typographyClock\w*|(?<![\w.])(?:Ui\.)?"
                   r"(?:Heading|ClockText|LockClock)\s*\{|[\"']Fraunces[\"']")
FAMILY = re.compile(r"(?:font\.family|(?<![\w.])family)\s*:\s*([^;\n}]+)")
FAMILY_OK = re.compile(r"^(?:Appearance\.fontFamily|Appearance\.fontFamilyFor\(.*\)|HeadingFont\.family|Tokens\.typographyMonoFamily)$")
# A file whose family is set otherwise, with its reason.
FAMILY_ALLOWED = {
    "apps/settings/qml/FontSheet.qml": "a sentence written with the font a person opened, before they install it: its family is what is shown",
    "apps/settings/qml/FontListSheet.qml": "the list of the computer's fonts: each name is written with its own font",
}
# A file with a text at 20 px or more in the text cut, with its reason.
DISPLAY_CUT_ALLOWED = {
    "shell/overlay/EmojiPanel.qml": "emoji: the colour emoji font draws the glyphs; the text family only names the fallback",
}
TOKEN_PROP = re.compile(r"readonly property (?:int|real) (\w+): ([^\n]+)")


def token_sizes():
    """{Tokens property: number} from the generated Tokens.qml, references and Text Size rounding followed (at scale 1)."""
    raw = dict(TOKEN_PROP.findall((REPO / "ui" / "Grassfield" / "Ui" / "Tokens.qml").read_text(encoding="utf-8")))

    def value(name, depth=0):
        v = raw.get(name, "").split("//")[0].strip()
        if not v or depth > 8:
            return None
        if re.fullmatch(r"-?[0-9.]+", v):
            return float(v)
        m = re.fullmatch(r"Math\.round\(([\w.]+) \* Appearance\.textScale\)", v)
        if m:
            v = m.group(1)
            if re.fullmatch(r"-?[0-9.]+", v):
                return float(v)
        return value(v, depth + 1) if re.fullmatch(r"\w+", v) else None

    return {k: value(k) for k in raw}


SIZES = None
OBJECT_SPLIT = re.compile(r"(?<![\w.])[A-Z][\w.]*\s*\{")


def strip(src):
    """The source without comments and with string contents blanked (offsets kept), except "Fraunces" stays visible."""
    out, i, n = [], 0, len(src)
    while i < n:
        if src.startswith("//", i):
            j = src.find("\n", i)
            j = n if j < 0 else j
            out.append(" " * (j - i))
            i = j
        elif src.startswith("/*", i):
            j = src.find("*/", i + 2)
            j = n if j < 0 else j + 2
            out.append(re.sub(r"[^\n]", " ", src[i:j]))
            i = j
        elif src[i] in "\"'":
            q, j = src[i], i + 1
            while j < n and src[j] != q and src[j] != "\n":
                j += 2 if src[j] == "\\" else 1
            body = src[i + 1:j]
            out.append(q + (body if body == "Fraunces" else re.sub(r"[^\n]", " ", body)) + (q if j < n else ""))
            i = j + 1
        else:
            out.append(src[i])
            i += 1
    return "".join(out)


def listed(rel, table):
    return next((k for k in table if rel == k or (k.endswith("/") and rel.startswith(k))), None)


def problems_in(src, rel, sizes=None):
    global SIZES
    if sizes is None:
        if SIZES is None:
            SIZES = token_sizes()
        sizes = SIZES
    code = strip(src)
    out = []
    if READS.search(code):
        if FORBIDDEN.search(rel):
            out.append(f"{rel}: Fraunces in a menu, a control, Search, a table or the menu bar (R-5.3.2)")
        elif not listed(rel, FACE) and not listed(rel, DISPLAY):
            out.append(f"{rel}: reads Fraunces but is not a display surface listed in DISPLAY (R-5.3.2: the clock, page titles, "
                       f"the first launch)")
    for m in FAMILY.finditer(code):
        value = m.group(1).strip()
        line = code.count("\n", 0, m.start()) + 1
        if not FAMILY_OK.match(value) and not listed(rel, FAMILY_ALLOWED) and not listed(rel, FACE):
            out.append(f"{rel}:{line}: family {value!r} bypasses Appearance (fontFamily, fontFamilyFor(size), the monospace token)")
    display_from = sizes.get("typographyDisplayFrom") or 20
    # fontFamilyFor and trackingFor go together, object by object (an object's text up to the next object or its end).
    for part in OBJECT_SPLIT.split(code):
        if re.search(r"font\.family\s*:\s*Appearance\.fontFamily\s*$", part, re.M) and not listed(rel, DISPLAY_CUT_ALLOWED):
            m = re.search(r"font\.pixelSize\s*:\s*Tokens\.(\w+)\s*$", part, re.M)
            size = sizes.get(m.group(1)) if m else None
            if size is not None and size >= display_from:
                out.append(f"{rel}: Tokens.{m.group(1)} ({size:g} px) in Appearance.fontFamily: from typography.displayFrom the "
                           f"family is Appearance.fontFamilyFor(size), the display cut (R-5.3.1)")
        if "Appearance.fontFamilyFor(" in part and re.search(r"letterSpacing\s*:\s*Appearance\.tracking\(", part):
            out.append(f"{rel}: Appearance.fontFamilyFor with Appearance.tracking(): use Appearance.trackingFor (Inter Display "
                       f"carries its own spacing)")
    return out


def table_problems(files_reading):
    """Entries of DISPLAY and FACE that are forbidden or no longer read Fraunces."""
    out = []
    for table, name in ((FACE, "FACE"), (DISPLAY, "DISPLAY")):
        for key in table:
            if FORBIDDEN.search(key):
                out.append(f"{name}: {key} is a menu, a control, Search, a table or the menu bar; Fraunces never goes there")
            elif not any(rel == key or (key.endswith("/") and rel.startswith(key)) for rel in files_reading):
                if not (key.endswith("/") and not (REPO / key).exists()):
                    out.append(f"{name}: {key} no longer reads Fraunces; drop it")
    return out


def scan():
    found, reading, count = [], set(), 0
    for root in ROOTS:
        for path in sorted((REPO / root).rglob("*.qml")):
            rel = str(path.relative_to(REPO))
            if rel in SKIP:
                continue
            src = path.read_text(encoding="utf-8")
            count += 1
            if READS.search(strip(src)):
                reading.add(rel)
            found += problems_in(src, rel)
    found += table_problems(reading)
    return found, reading, count


def selftest():
    cases = [
        # (path, source, problems)
        ("shell/menubar/MenuBar.qml", "Text {\n font.family: Appearance.fontFamily\n}\n", 0),
        ("shell/menubar/MenuBar.qml", "Heading {\n text: x\n}\n", 1),
        ("ui/Grassfield/Ui/MenuItem.qml", "Text {\n font.family: HeadingFont.family\n}\n", 1),
        ("ui/Grassfield/Ui/Button.qml", "Text {\n font.family: Tokens.typographyHeadingFamily\n}\n", 2),
        ("ui/Grassfield/Ui/HeadingFont.qml", "QtObject {\n readonly property string family: Tokens.typographyHeadingFamily\n}\n", 0),
        ("shell/search/SearchPanel.qml", "Ui.Heading {\n}\n", 1),
        ("apps/files/qml/Sidebar.qml", "Heading {\n role: \"small\"\n}\n", 1),
        ("apps/settings/qml/SettingsPage.qml", "Heading {\n role: \"page\"\n}\n", 0),
        ("apps/store/qml/PageTitle.qml", "Heading {\n role: \"large\"\n}\n", 0),
        ("apps/files/qml/X.qml", "Text {\n font.family: \"Fraunces\"\n}\n", 2),
        ("apps/files/qml/X.qml", "Text {\n text: \"Fraunces is our heading face\"\n}\n", 0),
        ("apps/files/qml/X.qml", "Text {\n text: qsTr(\"Fraunces\")\n}\n", 1),
        ("apps/files/qml/X.qml", "// Heading { in a comment\nText {\n font.family: Appearance.fontFamily\n}\n", 0),
        ("apps/files/qml/X.qml", "Text {\n font.family: \"Inter\"\n}\n", 1),
        ("apps/files/qml/X.qml", "Text {\n font.family: Tokens.typographyFamily\n}\n", 1),
        ("apps/files/qml/X.qml", "Text {\n font: Qt.font({family: \"Noto Sans\", pixelSize: 13})\n}\n", 1),
        ("apps/files/qml/X.qml", "Text {\n font.family: Tokens.typographyMonoFamily\n}\n", 0),
        ("apps/files/qml/X.qml", "Text {\n font.family: Appearance.fontFamilyFor(Tokens.x)\n font.letterSpacing: Appearance.trackingFor(Tokens.x)\n}\n", 0),
        ("apps/files/qml/X.qml", "Text {\n font.family: Appearance.fontFamilyFor(Tokens.x)\n font.letterSpacing: Appearance.tracking(Tokens.x)\n}\n", 1),
        ("apps/files/qml/X.qml", "Text {\n font.family: Appearance.fontFamilyFor(Tokens.x)\n}\nText {\n font.letterSpacing: Appearance.tracking(Tokens.y)\n}\n", 0),
    ]
    sizes = {"typographyDisplayFrom": 20.0, "small": 13.0, "big": 26.0}
    cases += [
        ("apps/files/qml/X.qml", "Text {\n font.family: Appearance.fontFamily\n font.pixelSize: Tokens.small\n}\n", 0),
        ("apps/files/qml/X.qml", "Text {\n font.family: Appearance.fontFamily\n font.pixelSize: Tokens.big\n}\n", 1),
        ("apps/files/qml/X.qml", "Text {\n font.family: Appearance.fontFamilyFor(Tokens.big)\n font.pixelSize: Tokens.big\n}\n", 0),
        ("shell/overlay/EmojiPanel.qml", "Text {\n font.family: Appearance.fontFamily\n font.pixelSize: Tokens.big\n}\n", 0),
    ]
    failed = [f"{p}: {s!r}" for p, s, want in cases if len(problems_in(s, p, sizes)) != want]
    real = token_sizes()
    if real.get("typographyDisplayFrom") != 20 or real.get("typographyBodySize") != 13 or real.get("storeCardTitleSize") != 26:
        failed.append("token sizes: %r %r %r" % (real.get("typographyDisplayFrom"), real.get("typographyBodySize"),
                                                  real.get("storeCardTitleSize")))
    if not table_problems({"ui/Grassfield/Ui/HeadingFont.qml", "ui/Grassfield/Ui/Heading.qml"}):
        failed.append("stale DISPLAY entries pass")
    if not FORBIDDEN.search("ui/Grassfield/Ui/MenuItem.qml") or FORBIDDEN.search("apps/settings/qml/SettingsPage.qml"):
        failed.append("FORBIDDEN")
    for n in failed:
        print("FAIL: type_roles selftest:", n)
    if failed:
        return 1
    print(f"PASS: type_roles selftest ({len(cases)} samples, stale entries, forbidden paths)")
    return 0


def main():
    if "--selftest" in sys.argv[1:]:
        return selftest()
    found, reading, count = scan()
    for p in found:
        print("FAIL:", p)
    if found:
        return 1
    print(f"type_roles: ok ({count} files; Fraunces in {len(reading)}: its {len(FACE)} components and display surfaces only; every "
          f"family through Appearance)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
