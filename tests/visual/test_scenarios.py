#!/usr/bin/env python3
"""What the visual scenarios owe their captures (GF-RQ-302, GF-RQ-303; docs/testing/visual.md, "A capture shows its state"): no point
read on a capture, a state looked at before each capture, positions that hold at every scale, one phase of the day. The helpers of
lib.sh and a11y-lib.sh run here with a session made of stand-ins; no compositor, no bus.
Run: python3 -I tests/visual/test_scenarios.py
"""
import glob
import json
import os
import re
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCENARIOS = sorted(glob.glob(os.path.join(HERE, "scenarios", "*.sh")))

# GF-REF is second, at 1.25, right of the window's output: a position there is neither a pixel nor the layout's.
MONITORS = [{"name": "WAYLAND-1", "x": 0, "y": 0, "width": 1280, "height": 720, "scale": 1},
            {"name": "GF-REF", "x": 1280, "y": 0, "width": 1920, "height": 1080, "scale": 1.25}]
CLIENTS = [{"mapped": True, "class": "org.grassfield.Files", "pid": 77, "at": [1580, 200], "size": [900, 500]}]


def code(path):
    """The script's lines without its comments."""
    with open(path, encoding="utf-8") as script:
        return [line for line in script.read().splitlines() if not line.lstrip().startswith("#")]


class Scenarios(unittest.TestCase):
    def test_every_scenario_can_be_run(self):
        for path in SCENARIOS:
            with self.subTest(scenario=os.path.basename(path)):
                self.assertTrue(os.access(path, os.X_OK), "run.sh starts it as a program: chmod +x")

    def test_no_point_read_on_a_capture(self):
        for path in SCENARIOS:
            for line in code(path):
                with self.subTest(scenario=os.path.basename(path), line=line):
                    self.assertNotRegex(line, r"\b(abs|drag)\s+\d", "a literal place holds at one scale and one layout: vs_point")
                    self.assertNotRegex(line, r"\bdock hover\b", "the hook shows no hover: put the pointer on the tile")
                    self.assertNotRegex(line, r"VS_MASK=[\"']?\d", "a literal mask holds at one scale: vs_control")
                    self.assertNotIn("GF-REF", line, "$VS_OUTPUT")

    def test_every_capture_after_a_state(self):
        for path in SCENARIOS:
            looked = False
            for line in code(path):
                looked = looked or re.match(r" *(VS_MUST=\S+ )?(vs_must|vs_point) ", line) is not None
                if re.search(r"\bvs_capture ", line):
                    with self.subTest(scenario=os.path.basename(path), line=line):
                        self.assertTrue(looked, "nothing says that the state is there: vs_must")
                    looked = False

    def test_every_popup_has_its_capture(self):
        """Each kind the Overlay draws is opened by a scenario, or panels.sh says why it is not."""
        with open(os.path.join(HERE, "..", "..", "shell", "services", "PopupKinds.js"), encoding="utf-8") as script:
            kinds = set(re.findall(r'"(\w+)"', re.search(r"const kinds = \[(.*?)\]", script.read(), re.S)[1]))
        with open(os.path.join(HERE, "scenarios", "panels.sh"), encoding="utf-8") as script:
            text = script.read()
        opened = set(re.findall(r"vs_popup_is (\w+)", text)) | set(re.findall(r"^(\w+) .+", text.split("<<LIST")[1].split("\nLIST")[0], re.M))
        said = set(re.findall(r"\w+", text.split("# Not here")[1].split("\nsource ")[0]))
        self.assertEqual(kinds - opened - said, set())
        self.assertEqual(opened - kinds, set())


class Helpers(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        nestctl = os.path.join(self.dir.name, "scripts", "nestctl")
        os.makedirs(os.path.dirname(nestctl))
        with open(nestctl, "w", encoding="utf-8") as script:
            script.write("#!/bin/sh\ncase $1 in\nmonitors) echo '%s' ;;\nclients) echo '%s' ;;\nesac\n" % (json.dumps(MONITORS), json.dumps(CLIENTS)))
        os.chmod(nestctl, 0o755)

    def run_lib(self, commands):
        """`commands` after the two libraries, whose session is the stand-in's; vs_ipc and vs_pointer log their calls."""
        script = f"""
            source '{HERE}/lib.sh'; source '{HERE}/a11y-lib.sh'; set +e
            translations=$VS_ROOT/translations; VS_ROOT='{self.dir.name}' VS_DEV='{self.dir.name}' VS_STATE='{self.dir.name}'
            ln -sfn "$translations" "$VS_ROOT/translations"; log=$VS_ROOT/ipc.log
            vs_sleep() {{ :; }}; vs_park() {{ :; }}; vs_pointer() {{ echo "pointer $*" >>"$log"; }}
            vs_ipc() {{ echo "$*" >>"$log"; case "$*" in "wallpaper phase "*) echo "$3" ;; "wallpaper progress "*) echo -1 ;; "wallpaper set "*) echo ok ;; esac; }}
            {commands}
        """
        env = {"PATH": os.environ["PATH"], "HOME": self.dir.name, "VISUAL_SHOTS": self.dir.name, "VS_MUST": "1"}
        return subprocess.run(["bash", "-c", script], capture_output=True, text=True, env=env, timeout=30)

    def test_the_output_in_logical_pixels(self):
        self.assertEqual(self.run_lib("vs_output").stdout, "1536 864 1.25\n")

    def test_a_mask_covers_its_rectangle_at_every_scale(self):
        out = self.run_lib("vs_mask_pixels 10,20,30,41 1; vs_mask_pixels 10,21,30,41 1.25; vs_mask_pixels 10,20,30,41 2").stdout
        self.assertEqual(out.splitlines(), ["10,20 30,41", "12,26 38,52", "20,40 60,82"])

    def test_a_state_that_does_not_come_ends_the_scenario(self):
        done = self.run_lib("set -e; vs_must 'the pane' false; echo captured")
        self.assertEqual((done.returncode, done.stdout), (1, ""))
        self.assertIn("not shown: the pane", done.stderr)
        self.assertEqual(self.run_lib("set -e; vs_must 'the pane' true; echo captured").stdout, "captured\n")

    def test_a_control_is_named_in_the_language_of_the_run(self):
        self.assertEqual(self.run_lib("VS_LANG=en vs_name 'Lock Screen'").stdout, "^(Lock\\ Screen)$\n")
        french = self.run_lib("VS_LANG=fr vs_name General").stdout.strip()
        self.assertRegex("Général", french)
        self.assertNotRegex("General", french)

    def test_a_control_is_reached_through_its_window(self):
        found = json.dumps({"surfaceX": 40, "surfaceY": 60, "x": 4, "y": 6, "width": 100, "height": 20})
        find = f"a11y_find() {{ echo '{found}'; }}; "
        self.assertEqual(self.run_lib(find + "vs_control 77 button Back").stdout, "340 260 100 20\n")
        # A panel of the shell has no window: its surface covers the output.
        self.assertEqual(self.run_lib(find + "vs_control 5 button Back").stdout, "40 60 100 20\n")
        self.run_lib(find + "vs_point 77 button Back click")
        with open(os.path.join(self.dir.name, "ipc.log"), encoding="utf-8") as log:
            self.assertEqual(log.read(), "pointer abs 390 270 sleep 300 click\n")
        # It has the time of vs_must to be there, and the scenario says what it did not find.
        gone = self.run_lib("a11y_find() { echo \"$*\" >&2; return 1; }; VS_MUST=40; vs_point 77 button Back click")
        self.assertEqual((gone.returncode, gone.stderr), (1, "77 button Back --wait 40\nvisual: not found: button Back\n"))

    def test_the_lock_is_readable_when_it_is_read(self):
        # The security process outlives a restart of the shell: a scenario that finds the lock's field needs one that was started readable.
        said = re.search(r"^a11y_session\(\) \{\n  export (\w+)=1$", "\n".join(code(os.path.join(HERE, "a11y-lib.sh"))), re.M)
        signature = re.search(r"^security_sig=.*$", "\n".join(code(os.path.join(HERE, "../../scripts/dev/shell-run.sh"))), re.M)
        self.assertIn("${%s:-}" % said[1], signature[0])

    def test_the_day_whatever_the_hour(self):
        self.run_lib("vs_reset")
        with open(os.path.join(self.dir.name, "ipc.log"), encoding="utf-8") as log:
            calls = log.read().splitlines()
        self.assertIn("wallpaper phase day", calls)
        # Before Reduce Motion a phase comes in over twenty seconds.
        self.assertLess(calls.index("controlcenter reduceMotion true"), calls.index("wallpaper phase day"))


if __name__ == "__main__":
    unittest.main()
