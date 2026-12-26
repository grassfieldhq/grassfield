#!/usr/bin/env python3
"""No banned name in a user-visible string (docs/legal/visual-review.md section 3.1, master-prompt section 14).

  python3 -I tests/ci/ui_names.py            scan the tree, exit 1 on any hit
  python3 -I tests/ci/ui_names.py --selftest the scanner on fixed samples

A string is user-visible when it is the argument of qsTr/qsTranslate/QT_TR_NOOP/QT_TRANSLATE_NOOP/tr/translate in
shell/, ui/, apps/, packaging/greetd/ (qml, js, cpp, h; the greetd login screen, ADR-0071), a <source> or <translation> of translations/*.ts, or a Name/GenericName/Comment/
Keywords line of a .desktop file. Comments and internal identifiers are not scanned (D-13 renames those later).
Owner decisions of 2026-10-27: "Night Shift" and "Notification Center" never come back (the UI says "Night Light" and
"Notifications", "The Feed" since lot 6); "Focus" stays allowed (owner decision, same day), so it is not in the list.
Tiling step 6a (2026-10-29): the Apple name "Split View" is not shown either (the UI says Full Screen, Left of Screen, Right of
Screen, Full Screen Tile; the specs keep the name as a reference). The rest of the list is the pattern of
visual-review section 3.1.
Lot 6 of the direction change (cahier des charges R-4.8.1, R-4.8.5; docs/design-system.md section 13): LEXICON, the words
of Apple's interface, English and French, that the Grassfield lexicon replaces (Get Info -> Show Card / Afficher la fiche,
Force Quit -> Stop an App / Arrêter une app, Do Not Disturb and Focus -> Calm / Calme (Q-42), Software Update -> Updates / Mises à jour,
Control Center -> Quick Settings / Réglages rapides...).
They are matched as names only, case-sensitively (a label or a sentence writes them with capitals): a lower-case search
keyword such as "do not disturb" or "software update" keeps someone's habit finding the row the lexicon renamed, and is not
a visible name. Exception: `ui-names-ignore` on the line.
HOUSE (audit of 2026-12-26, A7-31): the second names of our own things, in the catalogue (every source and every translation is there): one
thing has one word in each language, docs/design-system.md section 13, "One thing, one word". A line of search words is not a visible name.
tests/visual/test_token_provenance.py reads these lists too (BANNED, LEXICON and the "Mac" rule): a token's source names none
of them (gate D1a, cahier R-5.1.2), so the names live here only. Run as a script, not imported, this file scans the tree.
"""
import html
import re
import subprocess
import sys
from pathlib import Path

BANNED = [
    "Finder", "Spotlight", "Mission Control", "Launchpad", "Stage Manager", "Quick Look", "Siri", "iCloud", "macOS",
    "Mac OS", "Apple", "Liquid Glass", "Tahoe", "Golden Gate", "AirDrop", "AirPlay", "Exposé", "Time Machine",
    "Handoff", "Sidecar", "FaceTime", "Safari", "Keychain", "Retina", "Touch ID", "Aqua", "Cupertino", "Sequoia",
    "Sonoma", "SF Pro", "SF Symbols", "San Francisco", "Night Shift", "True Tone", "Notification Center",
    "Dashboard", "Continuity", "Ventura", "Monterey", "Big Sur", "Catalina", "Mojave", "Split View",
    "Apple Intelligence", "Raycast",
]
# The lexicon's replaced words (R-4.8.5), as names: case-sensitive, so "do not disturb" as a lower-case keyword passes.
# A catalog's text is read with its entities resolved (lupdate writes an apostrophe as &apos;).
LEXICON = [
    "Get Info", "Force Quit", "Force quit", "Do Not Disturb", "Do not disturb", "Activity Monitor", "Recent Items",
    "Software Update", "Notification Centre", "About This Computer", "Clean Up", "Make Alias",
    "Lire les informations", "Obtenir des informations", "Coup d’œil", "Coup d'œil", "Forcer à quitter", "Ne pas déranger",
    "Concentration", "Trousseau", "Moniteur d’activité", "Moniteur d'activité", "Éléments récents",
    "Placer dans la corbeille", "Mise à jour logicielle", "Mise à jour de logiciels", "Centre de notifications",
    "Recopie vidéo", "À propos de cet ordinateur", "Créer un alias", "Control Center", "Control Centre", "Centre de contrôle",
]
# (what is not said any more, the word for it), French then English; matched at the start of a word, whatever the case but for (?-i:).
HOUSE_FR = [
    (r"suspendre l’activité|suspension d’activité|suspend\w* son activité", "mettre en veille"), (r"sources? de saisie", "méthode de saisie"),
    (r"refaire(?= \(|$)", "Rétablir"), (r"fin de tâche", "Arrêter"), (r"la boutique\b", "le Store"), (r"connexion à faire", "s’identifier"),
    (r"en recopie|recopie de", "en miroir"), (r"rétroéclairage", "luminosité du clavier"), (r"contrôle\+", "Ctrl+"),
    (r"en tant que chemins? d’accès", "le chemin de"), (r"faire pivoter", "pivoter"), (r"barre de menus", "barre des menus"),
    (r"(?-i:[Ee])mojis?\b", "émoji"), (r"(?:re)?compil(?:er|ée?s?|ent|e)\b", "construire"), (r"de hyprland", "d’Hyprland"),
    (r"(?:dans|ouvrir|ouvrez) les (?-i:Réglages)\b(?! rapides)", "Réglages, sans article"), (r"privilèges?\b", "autorisation"),
    (r"permissions?\b", "autorisation"), (r"dossiers? intelligents?", "recherche enregistrée"), (r"applications?\b(?! des)(?<!dossier Applications)", "app"),
    (r"garder les deux", "conserver les deux"), (r"(?-i:Réglages (?:Son|Réseau|Wi-Fi))…", "Réglages du son…"),
    (r"organiser les fenêtres", "Disposer"), (r"le changement n’a pas pu", "la modification n’a pas pu"),
]
HOUSE_EN = [
    (r"applications?\b(?<!your Applications)", "app"), (r"end task", "Stop"), (r"colors?\b", "colour"), (r"center(?:ed|s)?\b", "centre"), (r"gray\b", "grey"),
    (r"favorites?\b", "favourite"), (r"catalogs?\b", "catalogue"), (r"canceled", "cancelled"), (r"behavior", "behaviour"), (r"recogniz", "recognise"),
    (r"titlebars?\b", "title bar"), (r"startup\b", "start-up"), (r"control\+", "Ctrl+"), (r"ctrl\+super", "Super first"), (r"(?-i:%1 KB)\b", "kB"),
    (r"smart folders?", "saved search"), (r"movies?\b", "video"),
]
HOUSE = [("fr", HOUSE_FR), ("en", HOUSE_EN)]
HOUSE = {lang: [(re.compile(r"(?<!\w)(?:" + rx + ")", re.I), word) for rx, word in words] for lang, words in HOUSE}
# Search words: no capital, no punctuation of a sentence. They keep the names people bring.
KEYWORDS = re.compile(r"[^A-ZÀ-Þ.,:;!?%…“”«»()]*")
# The sources of apps/files are being rewritten in two other branches: their contexts wait for them, and leave this list with the last one.
LATER = set("""AccessAlert ArchiveJob BrowserTab BrowserWindow ColumnView ConnectWindow CustomizeFolderWindow FileList FileLogic FilePanel
FilesApp FolderModel FolderState FolderStyleStore FolderViews GalleryView GlobalMenu GoToFolderPanel GrassfieldJobUiDelegate
GrassfieldUndoUi GrassfieldUntrustedProgramHandler IconView ImageRotate InfoWindow KioSheets KioSheetsLogic MenuLayer NavCapsule
PathBar PlacesModel PreviewPane PrintSheet ProgressWindow RenameField SavedSearches ScopeBar SearchCapsule Sidebar TabBar Tags
ViewSwitcher""".split())
# Whole words only. "Mac" is matched case-sensitively (the Mac, not a "MAC address").
PATTERN = re.compile(r"(?<!\w)(?:" + "|".join(re.escape(n) for n in BANNED) + r")(?!\w)", re.I)
WORDS = re.compile(r"(?<!\w)(?:" + "|".join(re.escape(n) for n in LEXICON) + r")(?!\w)")
MAC = re.compile(r"(?<!\w)Mac(?!\w)")
CALL = re.compile(
    r"\b(?:qsTr|qsTrId|QT_TR_NOOP|QT_TRANSLATE_NOOP|qsTranslate|tr|translate)\s*\(\s*((?:\"(?:[^\"\\]|\\.)*\"\s*,?\s*)+)")
STRING = re.compile(r"\"((?:[^\"\\]|\\.)*)\"")
TS_TEXT = re.compile(r"<(?:source|translation)[^>]*>([^<]*)</(?:source|translation)>")
DESKTOP = re.compile(r"^(?:Name|GenericName|Comment|Keywords)(?:\[[^\]]+\])?=(.*)$")
IGNORE = "ui-names-ignore"


def hits_in(text, kind):
    out = []
    for number, line in enumerate(text.splitlines(), 1):
        if IGNORE in line:
            continue
        if kind == "code":
            strings = [s for m in CALL.finditer(line) for s in STRING.findall(m.group(1))]
        elif kind == "ts":
            strings = [html.unescape(s) for s in TS_TEXT.findall(line)]
        else:
            m = DESKTOP.match(line)
            strings = [m.group(1)] if m else []
        for s in strings:
            found = PATTERN.search(s) or WORDS.search(s) or MAC.search(s)
            if found:
                out.append((number, found.group(0), s))
    return out


def house_hits(text, later=LATER):
    """[(context, word shown, word to say, string)] of a catalogue."""
    out = []
    for block in re.findall(r"<context>.*?</context>", text, re.S):
        context = html.unescape(re.search(r"<name>([^<]*)</name>", block).group(1))
        if context in later:
            continue
        for lang, tag in (("en", "source"), ("fr", "translation|numerusform")):
            for raw in re.findall(r"<(?:%s)[^>]*>([^<]*)</" % tag, block):
                s = html.unescape(raw).replace("\u00a0", " ").replace("\u202f", " ").strip()
                if KEYWORDS.fullmatch(s):
                    continue
                for pattern, word in HOUSE[lang]:
                    found = pattern.search(s)
                    if found:
                        out.append((context, found.group(0), word, s))
    return out


def repo_root():
    return Path(subprocess.check_output(["git", "rev-parse", "--show-toplevel"], text=True).strip())


def classify(files):
    """(path, kind) of the files this check scans; paths are relative to the repository root."""
    for f in files:
        if f.startswith(("shell/", "ui/", "apps/", "packaging/greetd/")) and f.endswith((".qml", ".js", ".cpp", ".h")):
            yield f, "code"
        elif f.startswith("translations/") and f.endswith(".ts"):
            yield f, "ts"
        elif f.endswith(".desktop"):
            yield f, "desktop"


def tracked(root):
    return classify(subprocess.check_output(["git", "-C", str(root), "ls-files"], text=True).splitlines())


def scan(root, entries):
    """Returns (hits, files scanned); an empty scan is the caller's failure, never a pass."""
    bad = 0
    count = 0
    for rel, kind in entries:
        count += 1
        for number, word, s in hits_in((root / rel).read_text(encoding="utf-8", errors="replace"), kind):
            print(f"{rel}:{number}: banned name \"{word}\" in a visible string: {s}")
            bad += 1
    return bad, count


def selftest():
    cases = [
        ('text: qsTr("Night Shift")', "code", 1),
        ('text: qsTr("Notification Center")', "code", 1),
        ('x: QT_TRANSLATE_NOOP("B", "Show in Finder")', "code", 1),
        ('text: qsTr("Night Light")', "code", 0),
        ('text: qsTr("Focus")', "code", 0),
        ('text: qsTr("Notifications")', "code", 0),
        ('"Notification Center": QT_TRANSLATE_NOOP("B", "Notifications")', "code", 0),
        ('// the Notification Center (comment)', "code", 0),
        ('text: qsTr("Night Shift") // ui-names-ignore', "code", 0),
        ('text: qsTr("Machine")', "code", 0),
        ('text: qsTr("MAC address")', "code", 0),
        ('text: qsTr("Your Mac")', "code", 1),
        ('<source>Night Shift</source>', "ts", 1),
        # R-4.8.5 (lot 6): Le Fil / The Feed replaces it in French too.
        ('<translation>Centre de notifications</translation>', "ts", 1),
        ('<translation>Notification Center</translation>', "ts", 1),
        ('Name[fr]=Aperçu', "desktop", 0),
        ('Comment=Like Spotlight', "desktop", 1),
        ('text: qsTr("Exit Split View")', "code", 1),
        ('text: qsTr("Left of Screen")', "code", 0),
        ('// a Split View Desktop (comment)', "code", 0),
        ('text: qsTr("Ask Apple Intelligence")', "code", 1),
        ('text: qsTr("Raycast script")', "code", 1),
        ('text: qsTr("Ask Local Model")', "code", 0),
        # The lexicon (R-4.8.5): Apple's words as names fail, in English and in French; a lower-case keyword passes.
        ('text: qsTr("Get Info")', "code", 1),
        ('text: qsTr("Show Card")', "code", 0),
        ('{id: "forcequit", text: qsTr("Force Quit…")}', "code", 1),
        ('Popups.confirm(qsTr("Force quit “%1”?"))', "code", 1),
        ('accessibleName: qsTr("Do Not Disturb is on")', "code", 1),
        ('dndWords: [qsTr("do not disturb"), qsTr("focus")]', "code", 0),
        ('keywords: qsTr("software update upgrade new version")', "code", 0),
        ('title: qsTr("Software Update")', "code", 1),
        ('text: qsTr("Opens Software Update in Settings.")', "code", 1),
        ('title: qsTr("Activity Monitor")', "code", 1),
        ('{id: "recentMenu", text: qsTr("Recent Items")}', "code", 1),
        ('text: qsTr("Clean Up By")', "code", 1),
        ('text: qsTr("Align By")', "code", 0),
        ('<translation>Obtenir des informations</translation>', "ts", 1),
        ('<translation>Forcer à quitter…</translation>', "ts", 1),
        ('<translation>Ne pas déranger est activé</translation>', "ts", 1),
        ('<translation>ne pas déranger aperçus bannières</translation>', "ts", 0),
        ('<translation>Mise à jour de logiciels</translation>', "ts", 1),
        ('<translation>Placer dans la corbeille</translation>', "ts", 1),
        ('<translation>Mettre à la corbeille</translation>', "ts", 0),
        ('<translation>Concentration</translation>', "ts", 1),
        ('<translation>concentration silence</translation>', "ts", 0),
        ('<translation>Moniteur d’activité</translation>', "ts", 1),
        ('<translation>Moniteur d&apos;activité</translation>', "ts", 1),
        ('Name=Activity Monitor', "desktop", 1),
        ('Keywords=processes;monitor;activity monitor;', "desktop", 0),
        ('Name[fr]=Moniteur d’activité', "desktop", 1),
        # The panel of the menu bar's status items is Quick Settings / Réglages rapides (docs/specs/controlcenter.md).
        ('title: qsTr("Control Center")', "code", 1),
        ('<translation>Centre de contrôle</translation>', "ts", 1),
        ('title: qsTr("Quick Settings")', "code", 0),
        ('keywords: qsTr("quick settings control center")', "code", 0),
    ]
    bad = [c for c in cases if len(hits_in(c[0], c[1])) != c[2]]
    for text, kind, want in bad:
        print(f"selftest FAIL ({kind}, want {want} hits): {text}")
    def catalogue(source, translation):
        return "<context><name>C</name><message><source>%s</source><translation>%s</translation></message></context>" % (source, translation)
    house = [
        (catalogue("Sleep", "Mettre en veille"), 0), (catalogue("Sleep", "Suspendre l’activité…"), 1), (catalogue("Redo", "Refaire"), 1),
        (catalogue("Open the app", "Ouvrir l’application"), 1), (catalogue("Copied to your Applications folder.", "Copié dans votre dossier Applications."), 0),
        (catalogue("The Applications", "Apps"), 1), (catalogue("Applying…", "Application des couleurs…"), 0), (catalogue("%1 KB", "%1 ko"), 1),
        (catalogue("Colour", "Couleur"), 0), (catalogue("Color", "Couleur"), 1), (catalogue("color startup application", "application emoji suspendre"), 0),
        (catalogue("Quick Settings", "Ouvrir les Réglages rapides"), 0), (catalogue("Settings.", "Ouvrez les Réglages."), 1),
        (catalogue("Search the settings.", "Rechercher dans les réglages."), 0),
    ]
    for text, want in house:
        if len(house_hits(text)) != want:
            print(f"selftest FAIL (house, want {want}): {text}")
            bad.append((text, "house", want))
    # Nothing to scan (a run from a subdirectory used to list no files) must fail, not pass.
    if run(Path("."), []) != 1:
        print("selftest FAIL: a scan of 0 files must exit 1")
        bad.append(("zero files", "", 1))
    if not bad:
        print(f"ui_names selftest: {len(cases)} cases ok")
    return 1 if bad else 0


def run(root, entries):
    bad, count = scan(root, entries)
    if count == 0:
        print("ui_names: 0 files scanned: the check found nothing to look at (wrong directory?)")
        return 1
    if bad:
        print(f"ui_names: {bad} banned name(s); see ADR-0003 and CONTRIBUTING.md, section Design rules")
        return 1
    print(f"ui_names: {count} files scanned, no banned name in a visible string")
    return 0


def main():
    if "--selftest" in sys.argv:
        return selftest()
    root = repo_root()
    rc = run(root, tracked(root))
    for path in sorted((root / "translations").glob("*.ts")):
        for context, shown, word, s in house_hits(path.read_text(encoding="utf-8")):
            print(f"{path.name}, {context}: \"{shown}\", say \"{word}\" (docs/design-system.md section 13): {s}")
            rc = 1
    return rc


if __name__ == "__main__":
    sys.exit(main())
