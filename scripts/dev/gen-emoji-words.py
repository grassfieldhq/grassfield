#!/usr/bin/env python3
"""Writes shell/services/emoji-words-<language>.json, what each emoji is called in a language, and shell/services/emoji-tones.json, the ones
that exist in skin tones, from the annotations of Unicode's CLDR (Emoji & Characters, docs/specs/clipboard.md ES-5 and ES-11: Omarchy's own
list only has English words and one glyph per entry).

    npm pack cldr-annotations-full@49.1.0 cldr-annotations-derived-full@49.1.0      (or the same two archives from registry.npmjs.org)
    python3 -I scripts/dev/gen-emoji-words.py --annotations cldr-annotations-full-49.1.0.tgz \\
        --derived cldr-annotations-derived-full-49.1.0.tgz [--language fr] [--check]

The two archives are checked against the hashes below before anything is read. The data is under the Unicode License v3 (THIRD_PARTY.md
section 5a). --check compares with the committed file and writes nothing.

Words: {"v": 1, "source": "CLDR 49.1.0", "words": {"<glyph without U+FE0F>": "<name>|<the name's words, folded>|<its other words, folded>"}};
folded as EmojiLogic.js folds what is typed (lower case, no accent, a ligature as two letters), so that the shell has nothing to compute.
Tones: {"v": 1, "source": "CLDR 49.1.0", "glyphs": "<glyph> <glyph>..."}: a single person or hand each, the tone after its first character.
"""
import argparse
import base64
import hashlib
import json
import re
import sys
import tarfile
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
VERSION = "49.1.0"
SHA512 = {
    "annotations": "2y5gDFjPB7zcOTe2s7Fj2vQI5kR6KuItO77k8xUE56KXYBqZblcb1LcMWypP86gWYknjQZZKY5lldpK2/iWe/A==",
    "derived": "Axx0vO3XCganAG6WRBQPah0WedIIYTCoGHwuH2Uj+F85N8+k8VOPcC1w/V+s3GhvvZkMmZQgUHmV2hkbvS9arw==",
}
# Where CLDR's name would lead a search astray: "cœur" is the organ's whole name there, and the red heart is what people look for.
NAMES = {"fr": {"\u2764": "cœur", "\U0001FAC0": "organe du cœur"}}
TONES = [chr(c) for c in range(0x1F3FB, 0x1F400)]
VS16 = "\ufe0f"


def read(archive, kind, member):
    data = Path(archive).read_bytes()
    if base64.b64encode(hashlib.sha512(data).digest()).decode() != SHA512[kind]:
        sys.exit(f"{archive}: not the {kind} archive of CLDR {VERSION} (its SHA-512 differs)")
    with tarfile.open(archive, "r:gz") as tar:
        content = json.load(tar.extractfile(member))
    return next(iter(content.values()))["annotations"]


def bare(glyph):
    return glyph.replace(VS16, "")


def tidy(text):
    return " ".join(text.replace("\u202f", " ").replace("\u00a0", " ").split())


def folded_words(text):
    """EmojiLogic.js: words(fold(text))."""
    text = unicodedata.normalize("NFD", text.lower())
    text = "".join(c for c in text if not 0x300 <= ord(c) <= 0x36F).replace("œ", "oe").replace("æ", "ae").replace("’", "'")
    return [w for w in re.split(r"[\s_\-:;,.()'\"!?&/|]+", unicodedata.normalize("NFC", text)) if w]


def build(annotations, derived, names):
    words, tones = {}, []
    for glyph, entry in list(annotations.items()) + list(derived.items()):
        key = bare(glyph)
        if any(t in key for t in TONES):
            # One person, one tone: the tone follows the first character.
            if key.count(TONES[2]) == 1 and len(key) > 1 and key[1] == TONES[2] and not any(t in key for t in TONES if t != TONES[2]):
                tones.append(key[0] + key[2:])
            continue
        name = names.get(key, tidy(entry.get("tts", [""])[0]))
        first = folded_words(name)
        more = [w for entry_words in entry.get("default", []) for w in folded_words(entry_words) if w not in first]
        if first or more:
            words[key] = "|".join((name.replace("|", " "), " ".join(first), " ".join(dict.fromkeys(more))))
    return words, sorted(set(tones))


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--annotations", required=True)
    parser.add_argument("--derived", required=True)
    parser.add_argument("--language", default="fr")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    if not args.language.isalpha():
        sys.exit("--language is letters only")
    words, tones = build(read(args.annotations, "annotations", f"package/annotations/{args.language}/annotations.json"),
                         read(args.derived, "derived", f"package/annotationsDerived/{args.language}/annotations.json"),
                         NAMES.get(args.language, {}))
    files = {f"emoji-words-{args.language}.json": {"v": 1, "source": f"CLDR {VERSION}", "words": words},
             "emoji-tones.json": {"v": 1, "source": f"CLDR {VERSION}", "glyphs": " ".join(tones)}}
    status = 0
    for name, content in files.items():
        out = ROOT / "shell/services" / name
        text = json.dumps(content, ensure_ascii=False, indent=0) + "\n"
        if args.check:
            same = out.is_file() and out.read_text(encoding="utf-8") == text
            print(f"shell/services/{name}: {'up to date' if same else 'differs from the archives'}")
            status |= not same
        else:
            out.write_text(text, encoding="utf-8")
            print(f"shell/services/{name}: {len(text.encode())} bytes")
    return int(status)


if __name__ == "__main__":
    sys.exit(main())
