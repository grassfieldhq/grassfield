#!/usr/bin/env python3
"""The boot theme stays a theme (ADR-0042, ADR-0040 step 10): nothing in it can do more than draw; and no SDDM login theme
is shipped any more (owner decision Q-30, ADR-0071 A-13: Grassfield's login screen is greetd's, packaging/greetd).

  python3 -I tests/ci/login_themes.py             check packaging/plymouth and its package
  python3 -I tests/ci/login_themes.py --selftest  the checks on planted mutants of the real files

The Plymouth theme (packaging/plymouth):
  - grassfield.plymouth names Plymouth's own two-step module (no script module, no ScriptFile), its images under
    /usr/share/plymouth/themes/grassfield, and the default artwork's ground (tokens.json session.ground) as both background
    colours;
  - build.sh renders every image two-step loads (lock.png, box.png, entry.png, bullet.png; watermark.png and the throbber), and the
    mark only from branding/icons/symbolic/grassfield-logo-full.svg with its black fill drawn in the lock face's text colour
    (the drawing unchanged);
  - every size and colour of build.sh comes from the tokens (UI audit 2026-12-09, 10.5): it sources its generated tokens.sh,
    which ui/tools/gen-tokens.py writes (its --check, run by just check, holds it current); no colour literal but the two black values its seds replace, no
    number in an SVG attribute but 0; the lock is the shared symbol set's lock.svg, its stroke in the text colour at the
    grid's weight; the throbber is the horizon arc (a track and one dashed arc, rotated per frame), not a ring of dots;
  - with rsvg-convert installed, build.sh is run into a temporary folder and every image is a PNG (else that part is skipped).
The package (packaging/arch/PKGBUILD, grassfield-login-themes): installs the rendered folder, and nothing that activates it
(no /etc file, no hook, no install scriptlet, no plymouth-set-default-theme, mkinitcpio or systemctl).
No SDDM: packaging/sddm does not exist and no line of the PKGBUILD's code names sddm.
"""
import configparser
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SDDM = ROOT / "packaging" / "sddm"
PLYMOUTH = ROOT / "packaging" / "plymouth"
PKGBUILD = ROOT / "packaging" / "arch" / "PKGBUILD"
TOKENS = ROOT / "ui" / "tokens" / "tokens.json"

TWO_STEP_IMAGES = ("lock.png", "box.png", "entry.png", "bullet.png", "watermark.png")
# The modes of the two-step module (its plugin.c): in each, without UseEndAnimation=false, the throbber's images are taken for the
# animation of the end, and nothing shows while the person waits (visual audit 2027-01, VQ-043).
MODES = ("boot-up", "shutdown", "reboot", "updates", "system-upgrade", "firmware-upgrade", "system-reset")
ACTIVATES = ("/etc", "install=", "hook", "plymouth-set-default-theme", "mkinitcpio", "systemctl", "pam.d")


def check_plymouth(conf_text, build_text, ground):
    """Problems of the Plymouth theme: its .plymouth file, its build script and the ground colour (#RRGGBB)."""
    problems = []
    conf = configparser.ConfigParser(interpolation=None)
    conf.optionxform = str
    try:
        conf.read_string(conf_text)
    except configparser.Error as e:
        return ["grassfield.plymouth is not a key file (%s)" % e]
    if set(conf.sections()) != {"Plymouth Theme", "two-step", *MODES}:
        problems.append("grassfield.plymouth sections are %s, expected [Plymouth Theme], [two-step] and its modes" % conf.sections())
    for mode in MODES:
        if conf.get(mode, "UseEndAnimation", fallback="") != "false":
            problems.append("[%s] does not say UseEndAnimation=false: the busy arc would not show" % mode)
    if conf.get("Plymouth Theme", "ModuleName", fallback="") != "two-step":
        problems.append("grassfield.plymouth does not name the two-step module")
    for section in conf.sections():
        if "ScriptFile" in conf[section]:
            problems.append("grassfield.plymouth names a script")
    step = conf["two-step"] if conf.has_section("two-step") else {}
    if step.get("ImageDir") != "/usr/share/plymouth/themes/grassfield":
        problems.append("ImageDir is %r, expected /usr/share/plymouth/themes/grassfield" % step.get("ImageDir"))
    want = "0x" + ground.lstrip("#").lower()
    for key in ("BackgroundStartColor", "BackgroundEndColor"):
        if str(step.get(key, "")).lower() != want:
            problems.append("%s is %r, expected the ground %s" % (key, step.get(key), want))

    build = strip_sh_comments(build_text)
    for image in TWO_STEP_IMAGES:
        if not re.search(r'"\$out/%s"' % re.escape(image), build):
            problems.append("build.sh does not render %s" % image)
    if not re.search(r"throbber-%04d\.png", build):
        problems.append("build.sh does not render the throbber frames")
    if not re.search(r'"\$here/grassfield\.plymouth"\s+"\$out/grassfield\.plymouth"', build):
        problems.append("build.sh does not copy grassfield.plymouth")
    if not re.search(r'^\. "\$here/tokens\.sh"$', build, re.M):
        problems.append("build.sh does not source its tokens (. \"$here/tokens.sh\")")
    if re.findall(r"#[0-9A-Fa-f]{3,8}\b", build.replace('fill=\\"#000\\"', "")):
        problems.append("build.sh writes a colour of its own: %s" % re.findall(r"#[0-9A-Fa-f]{3,8}\b", build))
    for attr, value in re.findall(r'\b([a-z-]+)="([^"$]*)"', "\n".join(l for l in build.splitlines() if l.lstrip().startswith("<svg"))):
        if attr != "xmlns" and re.search(r"\d", value) and value != "0":
            problems.append("build.sh writes a size of its own in an SVG: %s=%r" % (attr, value))
    if "plymouth_throbber_sweep" not in build or "stroke-dasharray" not in build or "range(8)" in build:
        problems.append("build.sh's throbber is not the horizon arc (a track and one dashed arc of boot.throbberSweep)")
    if "dw=$((plymouth_bullet_gap + d))" not in build or 'render "$dw" "$d" "$work/bullet.svg"' not in build:
        problems.append("build.sh's password dot has no room of its own (boot.bulletGap): two-step would draw the dots touching")
    if '"$root/branding/icons/symbolic/lock.svg"' not in build:
        problems.append("build.sh's lock is not the shared symbol set's lock.svg")
    marks = re.findall(r"grassfield-logo[\w.-]*\.svg", build)
    if marks != ["grassfield-logo-full.svg"]:
        problems.append("build.sh reads the mark from %s, expected grassfield-logo-full.svg once" % marks)
    seds = re.findall(r"\bsed\b[^\n]*", build)
    want = ['sed "s/fill=\\"#000\\"/fill=\\"$plymouth_text\\"/g" "$root/branding/icons/symbolic/grassfield-logo-full.svg" > "$work/mark.svg"',
            'sed "s/fill=\\"#000\\"/fill=\\"$plymouth_text\\"/g" "$root/branding/icons/symbolic/lock.svg" > "$work/lock.svg"']
    if seds != want:
        problems.append("build.sh changes the mark beyond its fill colour, or the lock beyond its own: %s" % seds)
    return problems


def strip_sh_comments(src):
    return "\n".join(line for line in src.splitlines() if not line.lstrip().startswith("#"))


def package_body(pkgbuild):
    m = re.search(r"^package_grassfield-login-themes\(\)\s*\{\n(.*?)^\}", pkgbuild, re.M | re.S)
    return m.group(1) if m else None


def check_package(pkgbuild):
    """Problems of the grassfield-login-themes package in the PKGBUILD text."""
    problems = []
    names = re.search(r"^pkgname=\(([^)]*)\)", pkgbuild, re.M)
    if not names or "grassfield-login-themes" not in names.group(1).split():
        problems.append("pkgname does not list grassfield-login-themes")
    if not re.search(r'"\$\(_root\)/packaging/plymouth/build\.sh" --out "\$srcdir/plymouth-grassfield"', pkgbuild):
        problems.append("build() does not render the Plymouth theme")
    body = package_body(pkgbuild)
    if body is None:
        return problems + ["no package_grassfield-login-themes()"]
    code = strip_sh_comments(body)
    for word in ACTIVATES:
        if word in code:
            problems.append("package_grassfield-login-themes() has %r (it installs, never activates)" % word)
    if not re.search(r"depends=\([^)]*grassfield-desktop", code):
        problems.append("grassfield-login-themes does not depend on grassfield-desktop")
    if '/usr/share/plymouth/themes/grassfield' not in code:
        problems.append("the package does not install into the theme folder")
    if not re.search(r'"\$srcdir"/plymouth-grassfield/\*\.png', code):
        problems.append("the package does not install the rendered Plymouth images")
    return problems


def check_no_sddm(pkgbuild, sddm_exists):
    """Problems if an SDDM theme or file is still shipped (owner decision Q-30)."""
    problems = []
    if sddm_exists:
        problems.append("packaging/sddm exists: SDDM was dropped (Q-30, ADR-0071 A-13)")
    for line in strip_sh_comments(pkgbuild).splitlines():
        if re.search(r"sddm", line, re.I):
            problems.append("the PKGBUILD's code names sddm: %s" % line.strip())
    return problems


def render_check():
    """Runs build.sh into a temporary folder when rsvg-convert is installed; problems, or None when skipped."""
    if shutil.which("rsvg-convert") is None:
        return None
    problems = []
    with tempfile.TemporaryDirectory() as out:
        run = subprocess.run([str(PLYMOUTH / "build.sh"), "--out", out], capture_output=True, text=True, timeout=120)
        if run.returncode != 0:
            return ["build.sh failed (%d): %s" % (run.returncode, run.stderr.strip()[-400:])]
        files = {p.name for p in Path(out).iterdir()}
        for image in TWO_STEP_IMAGES + ("throbber-0001.png",):
            if image not in files:
                problems.append("build.sh did not write %s" % image)
        for name in sorted(files):
            if name.endswith(".png") and (Path(out) / name).read_bytes()[:8] != b"\x89PNG\r\n\x1a\n":
                problems.append("%s is not a PNG" % name)
        size = lambda name: int.from_bytes((Path(out) / name).read_bytes()[16:20], "big")
        sizes = dict(re.findall(r"^plymouth_(bullet_\w+)='(\d+)'$", (PLYMOUTH / "tokens.sh").read_text(), re.M))
        if "bullet.png" in files and size("bullet.png") != int(sizes["bullet_gap"]) + int(sizes["bullet_size"]):
            problems.append("bullet.png is %d px wide, expected the dot and the room before it" % size("bullet.png"))
        frames = sorted(int(n[9:13]) for n in files if re.fullmatch(r"throbber-\d{4}\.png", n))
        if frames != list(range(1, len(frames) + 1)):
            problems.append("the throbber frames are not numbered from 0001 without a gap: %s" % frames)
        if "grassfield.plymouth" not in files:
            problems.append("build.sh did not copy grassfield.plymouth")
    return problems


def real():
    ground = json.loads(TOKENS.read_text())["session"]["ground"]["value"]
    return (PLYMOUTH / "grassfield.plymouth").read_text(), (PLYMOUTH / "build.sh").read_text(), ground, PKGBUILD.read_text()


def main():
    conf, build, ground, pkgbuild = real()
    problems = check_plymouth(conf, build, ground) + check_package(pkgbuild) + check_no_sddm(pkgbuild, SDDM.exists())
    rendered = render_check()
    for p in problems + (rendered or []):
        print("FAIL: %s" % p)
    if rendered is None:
        print("skip: rsvg-convert is not installed (the render of build.sh is not run)")
    if problems or rendered:
        return 1
    print("login_themes: the Plymouth theme is two-step images on the ground; the package activates nothing; no SDDM theme")
    return 0


def selftest():
    conf, build, ground, pkgbuild = real()
    failures = []

    def expect(label, problems, bad):
        if bool(problems) != bad:
            failures.append("%s: %s" % (label, problems or "no problem found"))

    expect("real Plymouth theme", check_plymouth(conf, build, ground), False)
    expect("real package", check_package(pkgbuild), False)
    expect("real tree: no SDDM", check_no_sddm(pkgbuild, SDDM.exists()), False)
    expect("SDDM mutant: packaging/sddm back", check_no_sddm(pkgbuild, True), True)
    expect("SDDM mutant: an SDDM file installed", check_no_sddm(pkgbuild + '\n  install -Dm644 x "$pkgdir/etc/sddm.conf.d/grassfield.conf"\n', False), True)

    plymouth_mutants = {
        "the script module": (conf.replace("ModuleName=two-step", "ModuleName=script"), build),
        "a script file": (conf.replace("[two-step]\n", "[two-step]\nScriptFile=/tmp/x.script\n"), build),
        "another image folder": (conf.replace("ImageDir=/usr/share/plymouth/themes/grassfield", "ImageDir=/tmp"), build),
        "another ground": (conf.replace("BackgroundStartColor=0x2f6d5f", "BackgroundStartColor=0x000000"), build),
        "the busy arc taken for the end's animation": (conf.replace("[boot-up]\nUseEndAnimation=false", "[boot-up]"), build),
        "a mode left out": (conf.replace("[shutdown]\nUseEndAnimation=false\n", ""), build),
        "dots that touch": (conf, build.replace("dw=$((plymouth_bullet_gap + d))", "dw=$d")),
        "no lock image": (conf, build.replace('"$out/lock.png"', '"$out/padlock.png"')),
        "no box image": (conf, build.replace('"$out/box.png"', '"$out/backdrop.png"')),
        "no throbber": (conf, build.replace("throbber-%04d.png", "spinner-%04d.png")),
        "the mark recoloured otherwise": (conf, build.replace('s/fill=\\"#000\\"/fill=\\"$plymouth_text\\"/', 's/fill=\\"#000\\"/fill=\\"$plymouth_text\\" stroke=\\"$plymouth_shadow\\"/')),
        "a colour of its own": (conf, build.replace('fill="$plymouth_text"/></svg>', 'fill="#FFFFFF"/></svg>')),
        "a size of its own": (conf, build.replace('width="$w" height="$h" viewBox', 'width="260" height="36" viewBox')),
        "the tokens not sourced": (conf, build.replace('. "$here/tokens.sh"\n', '')),
        "a ring of dots": (conf, build.replace("stroke-dasharray", "stroke-dashoffset")),
        "a private lock": (conf, build.replace('"$root/branding/icons/symbolic/lock.svg"', '"$here/padlock.svg"')),
        "the mark transformed": (conf, build.replace("> \"$work/mark.svg\"", "| sed 's/<path/<path transform=\"rotate(10)\"/' > \"$work/mark.svg\"")),
        "another mark file": (conf, build.replace("grassfield-logo-full.svg\" > \"$work", "grassfield-logo.svg\" > \"$work")),
    }
    for label, (c, b) in plymouth_mutants.items():
        if (c, b) == (conf, build):
            failures.append("mutant %r did not apply" % label)
            continue
        expect("Plymouth mutant: " + label, check_plymouth(c, b, ground), True)

    body = package_body(pkgbuild)
    package_mutants = {
        "an /etc file": pkgbuild.replace(body, body + '  install -Dm644 /dev/null "$pkgdir/etc/sddm.conf.d/zz-grassfield-theme.conf"\n'),
        "an install scriptlet": pkgbuild.replace(body, "  install=grassfield-login-themes.install\n" + body),
        "a hook": pkgbuild.replace(body, body + '  install -Dm644 x "$pkgdir/usr/share/libalpm/hooks/grassfield-plymouth.hook"\n'),
        "the images left out": pkgbuild.replace('"$srcdir"/plymouth-grassfield/*.png', '"$srcdir"/plymouth-grassfield/watermark.png'),
        "not in pkgname": re.sub(r"^(pkgname=\([^)]*?)\s+grassfield-login-themes\b", r"\1", pkgbuild, count=1, flags=re.M),
        "no desktop dependency": pkgbuild.replace(body, body.replace('depends=("grassfield-desktop=$pkgver-$pkgrel")', "depends=()")),
    }
    for label, text in package_mutants.items():
        if text == pkgbuild:
            failures.append("mutant %r did not apply" % label)
            continue
        expect("package mutant: " + label, check_package(text), True)

    for f in failures:
        print("FAIL: %s" % f)
    if failures:
        return 1
    print("login_themes selftest: %d mutants caught, the real files pass"
          % (2 + len(plymouth_mutants) + len(package_mutants)))
    return 0


if __name__ == "__main__":
    sys.exit(selftest() if sys.argv[1:] == ["--selftest"] else main())
