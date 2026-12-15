#!/usr/bin/env python3
"""Token provenance (gate D1a, ADR-0068 D-7, cahier des charges R-5.1.2): a token's `source` cites a Grassfield decision, never a
macOS measurement.

  python3 -I tests/visual/test_token_provenance.py

Two rules on ui/tokens/tokens.json:
1. A ratchet. The tokens whose source still cites macOS (a macOS release or measurement, the F1 analysis of macOS captures,
   the reference captures) come from the parity direction; they may only become fewer, down to zero on the surfaces the 1.0
   ships (ADR-0068 D-7). REFERENCE_CITING_MAX is the count today: the test fails when it grows, and says so when it shrinks, so
   the next change lowers it.
2. A token of the direction change (its source cites the cahier des charges, docs/design-system.md or ADR-0068) never cites
   macOS. Gate D1a's record of a moved colour ("was #X, 5.7 from #Y, the nearest colour of the D1a reference list; moved to
   10.5") names the reference colour it moved away from by its value only: since the UI audit of 2026-12-12 (D3) no source
   names the platform, even there, nor its file manager or toolkit.
Since the release-quality audit (GF-RQ-304) a source names no Apple product or interface word either: the names are those of
tests/ci/ui_names.py (BANNED, LEXICON and the whole word "Mac"), one list for visible strings and token sources.
"""
import importlib.util
import json
import pathlib
import re
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
TOKENS = ROOT / "ui" / "tokens" / "tokens.json"


def _ui_names():
    spec = importlib.util.spec_from_file_location("ui_names", ROOT / "tests" / "ci" / "ui_names.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


UI_NAMES = _ui_names()
# What counts as citing macOS: the platform or its releases (also run into a number, "macOS27"), its toolkit, the F1 analysis
# (docs/testing/f1-reference-gaps.md is measured on macOS captures) and the reference captures; and every name of
# tests/ci/ui_names.py: Apple's products and releases (BANNED, whole words, any case), the interface words the lexicon replaces
# (LEXICON: "About This Computer", "Control Center"..., as names) and "Mac" as a whole word (not a "MAC address"). GF-RQ-304:
# "About This Mac's two columns" and "Control Center slider" passed the narrower pattern.
CITES_REFERENCE = re.compile(r"macOS|Mac OS|AppKit|f1-reference-gaps|design/reference", re.I)
APPLE_NAMES = (UI_NAMES.PATTERN, UI_NAMES.WORDS, UI_NAMES.MAC)
# Gate D1a's record of a moved colour (docs/design-system.md § 2.3): it names the reference colour the token moved away from, by
# its value (UI audit of 2026-12-12, D3: it named the platform).
D1A_MOVED = re.compile(r"gate D1a: was #[0-9A-Fa-f]{6}, [0-9.]+ from #[0-9A-Fa-f]{6}, the nearest colour of the D1a reference list; moved to")
# A source of the direction change.
DIRECTION = re.compile(r"ADR-0068|docs/cahier-des-charges\.md|docs/design-system\.md")

# Zero on 2026-12-10, the goal of R-5.1.2: no token's source cites macOS, and none may again. The last were the widget,
# activity and lock groups and menubar.insetRight (63 before them; tests/ci/token_sources.py now mutates a design-system
# pointer instead of an F1 one). 72 after the sources of the Dock, the menu bar, Search, Quick Settings, the notifications,
# the Apps panel, the panels, the menus, the controls, the neutral and accent colours, the type, the Mist's opacities, the
# window chrome, the plugin titlebar, tiling, capture, the wallpaper, the icon modes, folder colours, the desktop icons, the
# Overview, Viewer and Glance, the Store, Settings and Files were rewritten by role (lot B of the UI audit remediation; 237,
# 403, 523, 605 and 749 after the first groups, 931 before; the 71 left are the widget, activity and lock groups, changed in
# their own work, and menubar.insetRight, the F1 pointer tests/ci/token_sources.py mutated); 931 after Settings' About lost
# its device picture (its measured header tokens retired) and its sidebar its tiles (its tile tokens retired, the tile
# family's sources by role; UI audit 2026-12-09, 5.10; 993 after the sidebar alone, 1013 before both; 1023 on 2026-12-03
# after the glass was retired (glass.menu, glass.contrastFrost, material.highlightOpacity, material.highlightOpacityLight,
# material.edgeOpacityDark: no surface drew the glass since lot 6; 1135 after lot 6, which retired the measured Quick
# Settings and notification title and stack tokens; 1164 after lot 5, which retired the Stages strip's and the Apps panel's
# measured tokens; 1173 after lot 4, which retired the glass classes (glass.*, but glass.menu and glass.contrastFrost that
# shell/security read until lot 6) and the floating sidebar panel's corner, rim and shadow; 1180 after lot 3, which retired
# the Dock's bounce, puff, dot, fan and pile tokens; 1205 after lot 2, which retired the traffic lights' tokens; 1219 after
# lot 1, which merged the direction's tokens and moved the spacing scale, the push button height and the D1a swatches to
# Grassfield sources; 1261 on main ffab149 before it). Lower it when it drops.
REFERENCE_CITING_MAX = 0


def leaves(node, path=()):
    for key, value in node.items():
        if isinstance(value, dict) and "value" in value:
            yield ".".join(path + (key,)), value
        elif isinstance(value, dict):
            yield from leaves(value, path + (key,))


def cites_the_reference(source):
    rest = D1A_MOVED.sub("", source)
    return bool(CITES_REFERENCE.search(rest)) or any(names.search(rest) for names in APPLE_NAMES)


def reference_citing(tokens):
    return sorted(name for name, leaf in leaves(tokens) if cites_the_reference(leaf.get("source", "")))


def direction_citing_the_reference(tokens):
    return sorted(name for name, leaf in leaves(tokens)
                  if DIRECTION.search(leaf.get("source", "")) and cites_the_reference(leaf["source"]))


class TokenProvenance(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tokens = json.loads(TOKENS.read_text(encoding="utf-8"))

    def test_the_rules_on_samples(self):
        self.assertTrue(cites_the_reference("estimate [ref: docs/testing/f1-reference-gaps.md § Dock; docs/specs/dock.md]"))
        self.assertTrue(cites_the_reference("measured on macOS 27 release captures at 2 px/pt"))
        self.assertTrue(cites_the_reference("as Tahoe draws it"))
        self.assertFalse(cites_the_reference("R-4.2.1: no magnification [ref: docs/cahier-des-charges.md; docs/design-system.md; ADR-0068]"))
        moved = ("gate D1a: was #D7372F, 5.7 from #DB3339, the nearest colour of the D1a reference list; moved to 10.5 with the "
                 "same luminance and hue [ref: docs/cahier-des-charges.md; docs/design-system.md; ADR-0068]")
        self.assertFalse(cites_the_reference(moved), "D1a's record of a moved colour is not a citation")
        old_record = ("gate D1a: was #D7372F, 5.7 from the macOS colour #DB3339; moved to 10.5 with the same luminance and hue "
                      "[ref: docs/cahier-des-charges.md; docs/design-system.md; ADR-0068]")
        self.assertTrue(cites_the_reference(old_record), "the record no longer names the platform (D3)")
        self.assertTrue(cites_the_reference("estimate (no capture of the Finder's grouped list)"), "nor its file manager")
        self.assertTrue(cites_the_reference(moved + "; as macOS does"), "anything more than the record is")
        # GF-RQ-304: Apple's products and interface words, from tests/ci/ui_names.py.
        self.assertTrue(cites_the_reference("a spacing.sm after it (the mockup; About This Mac's two columns)"), "the Mac")
        self.assertTrue(cites_the_reference("the glyphs of a Control Center appearance choice"), "Apple's panel")
        self.assertTrue(cites_the_reference("material transparency (Control Centre slider, 0..1)"), "in either spelling")
        self.assertTrue(cites_the_reference("estimate: About This Computer maps once hostname1 has named it"), "a lexicon word")
        self.assertTrue(cites_the_reference("an app's icon in a Force Quit row"), "a lexicon word")
        self.assertTrue(cites_the_reference("the dark veil a Spotlight puts over the rest"), "a product name")
        self.assertTrue(cites_the_reference("as measured on macOS27 captures"), "a release run into its number")
        self.assertFalse(cites_the_reference("the glyphs of a Quick Settings appearance choice [ref: docs/design-system.md]"))
        self.assertFalse(cites_the_reference("About Grassfield's two columns of facts (ADR-0040 ID-19)"))
        self.assertFalse(cites_the_reference("the MAC address field of a network row"), "a MAC address is not the Mac")
        self.assertFalse(cites_the_reference("a Machine name, a macro, a Mach port"), "only the whole word")
        sample = {"a": {"value": 1, "source": moved}, "b": {"value": 2, "source": "R-5.2: as macOS 27 [ref: ADR-0068]"},
                  "c": {"value": 3, "source": "measured on macOS 27"}}
        self.assertEqual(reference_citing(sample), ["b", "c"])
        self.assertEqual(direction_citing_the_reference(sample), ["b"])

    def test_no_token_of_the_direction_cites_the_reference(self):
        bad = direction_citing_the_reference(self.tokens)
        self.assertEqual(bad, [], "tokens of the direction change whose source cites macOS (cahier R-5.1.2)")

    def test_the_tokens_citing_the_reference_only_become_fewer(self):
        found = reference_citing(self.tokens)
        self.assertLessEqual(len(found), REFERENCE_CITING_MAX,
                             "%d tokens cite macOS, more than %d: a new or changed token cites a Grassfield decision "
                             "(cahier R-5.1.2)" % (len(found), REFERENCE_CITING_MAX))
        if len(found) < REFERENCE_CITING_MAX:
            print("token provenance: %d tokens cite macOS, under %d: lower REFERENCE_CITING_MAX in %s"
                  % (len(found), REFERENCE_CITING_MAX, pathlib.Path(__file__).relative_to(ROOT)), file=sys.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=1)
