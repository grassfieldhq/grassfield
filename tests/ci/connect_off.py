#!/usr/bin/env python3
"""Grassfield Connect off costs nothing (cahier R-6.16.3, ADR-0103 D5 and D6): what is installed starts nothing by itself.

  python3 -I tests/ci/connect_off.py

Read in the tree, as it is packaged:
  - one unit starts Connect, grassfield-connect.service, and nothing enables it but grassfield-connect-set: no other unit, preset, link or
    line of the session names it, and its three helpers are bound to it and cannot be enabled;
  - the engine's own autostart entry is kept out of the Grassfield session;
  - nothing of Connect is started by a call on a bus: no D-Bus service file names it;
  - the engine is an optional dependency: installing Grassfield does not install it;
  - no list of applications of the computer has an entry of Connect: they are NoDisplay (the shell lists Messages while Connect is on);
  - what listens to the network is the engine: Connect's own service has local sockets only.
What the shell does with Connect off is tests/shell/connect_link.sh; the units themselves, tests/shell/connect_set.sh.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
UNITS = ROOT / "packaging/systemd"
MAIN = "grassfield-connect.service"
HELPERS = ["grassfield-connect-class.service", "grassfield-connect-engine.service", "grassfield-connect-messages.service"]
errors = []


def need(cond, message):
    if not cond:
        errors.append(message)


def code(path):
    """The file's lines that are not comments."""
    return [line for line in path.read_text(encoding="utf-8").splitlines() if line.strip() and not line.lstrip().startswith(("#", "--", "//", ";"))]


def section(lines, name):
    out, inside = [], False
    for line in lines:
        if line.startswith("["):
            inside = line == f"[{name}]"
        elif inside:
            out.append(line)
    return out


def files(*folders):
    for folder in folders:
        yield from (p for p in sorted((ROOT / folder).rglob("*")) if p.is_file() and not p.is_symlink())


# Units.
found = sorted(p.name for p in UNITS.glob("grassfield-connect*"))
need(found == sorted([MAIN, *HELPERS]), f"the units of Connect are not the ones this test knows: {found}")
main = code(UNITS / MAIN)
need(section(main, "Install") == ["WantedBy=graphical-session.target"], f"{MAIN}: enabled, it starts with the graphical session and with nothing else")
need("ConditionEnvironment=GRASSFIELD_SESSION=1" in section(main, "Unit"), f"{MAIN}: only in the Grassfield session")
need("RestrictAddressFamilies=AF_UNIX" in section(main, "Service"), f"{MAIN}: no network of its own")
for name in HELPERS:
    unit = code(UNITS / name)
    need(not section(unit, "Install"), f"{name}: it can be enabled, so it could run while Connect is off")
    need(f"BindsTo={MAIN}" in section(unit, "Unit"), f"{name}: it does not go with {MAIN}")
drop_in = UNITS / "app-org.kde.kdeconnect.daemon@autostart.service.d/10-grassfield.conf"
need(section(code(drop_in), "Unit") == ["ConditionEnvironment=!GRASSFIELD_SESSION=1"], "the engine's autostart entry runs in the Grassfield session")

# Who names the unit: itself, its helpers and its switch; the package only installs it.
allowed = {UNITS / name for name in [MAIN, *HELPERS]} | {ROOT / "packaging/bin/grassfield-connect-set"}
for path in files("packaging", "config", "shell"):
    if path in allowed or path.suffix in (".svg", ".png", ".wav", ".md"):
        continue
    try:
        lines = code(path)
    except UnicodeDecodeError:
        continue
    for line in lines:
        if re.search(r"grassfield-connect(-\w+)?\.service", line) and not (path.name == "PKGBUILD" and "$root/packaging/systemd/" in line):
            errors.append(f"{path.relative_to(ROOT)}: names a unit of Connect: {line.strip()}")
        # Not a word among others in a pattern (what José understands: "turn off|enable|disable|connect").
        if re.search(r"\.wants|\bpreset\b|(?<!\|)\benable\b(?!\|)", line) and "connect" in line.lower().replace("disconnect", ""):
            errors.append(f"{path.relative_to(ROOT)}: may enable Connect: {line.strip()}")

# D-Bus activation.
for path in files("packaging", "apps", "bridges"):
    if path.suffix == ".service" and any(line.startswith("[D-BUS Service]") for line in code(path)):
        need(not re.search(r"connect|messages|shown", "\n".join(code(path)), re.I), f"{path.relative_to(ROOT)}: a call on the bus starts a part of Connect")

# The package.
pkgbuild = (ROOT / "packaging/arch/PKGBUILD").read_text(encoding="utf-8")
hard = [name for block in re.findall(r"^\s*(?:make|check)?depends=\((.*?)\)", pkgbuild, re.M | re.S) for name in block.split()]
need(len(hard) > 50, "the dependencies were not read")
need(not [name for name in hard if "kdeconnect" in name], "the engine is a hard dependency: it would be installed for everyone")
need("'kdeconnect: " in pkgbuild, "the engine is not an optional dependency any more")

# Entries.
for entry in ("packaging/connect/org.grassfield.Connect.desktop", "apps/messages/org.grassfield.Messages.desktop", "apps/phone/org.grassfield.Phone.desktop"):
    need("NoDisplay=true" in section(code(ROOT / entry), "Desktop Entry"), f"{entry}: every list of applications shows it, with Connect off too")

# Network sockets.
for path in files("bridges/connect", "apps/messages", "apps/phone"):
    if path.suffix in (".cpp", ".h"):
        for line in code(path):
            need(not re.search(r"\bAF_INET6?\b|\bQTcpServer\b|\bQTcpSocket\b|\bQUdpSocket\b|\bQSslSocket\b|\bQNetworkAccessManager\b", line),
                 f"{path.relative_to(ROOT)}: a network socket: {line.strip()}")

for error in errors:
    print(f"connect_off: {error}", file=sys.stderr)
if not errors:
    print("connect_off: off, Connect starts nothing, listens to nothing and is shown nowhere but in Settings")
sys.exit(1 if errors else 0)
