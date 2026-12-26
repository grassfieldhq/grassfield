#!/usr/bin/env python3
"""packaging/greetd/quiet-console on a terminal of its own (ADR-0082).

    python3 -I tests/shell/quiet_console.py SCRIPT

Text typed before the script runs is thrown away, text typed after it is not written back while something keeps the terminal open, and
the screen is erased. Without a terminal the script does nothing and succeeds. Run by tests/shell/switch_user.sh.
"""
import os
import pty
import select
import subprocess
import sys
import termios
import time


def read(fd, wait=0.5):
    out = b""
    while select.select([fd], [], [], wait)[0]:
        out += os.read(fd, 4096)
    return out


def main(script):
    problems = []
    lead, term = pty.openpty()
    os.write(lead, b"early")
    if b"early" not in read(lead):
        problems.append("control: this terminal does not echo before the script")
    done = subprocess.run(["sh", script], stdin=term, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=20)
    if done.returncode != 0 or done.stdout:
        problems.append("it ended with %d and said %r" % (done.returncode, done.stdout))
    screen = read(lead)
    if b"\x1b[2J" not in screen or b"early" in screen:
        problems.append("the screen is not erased: %r" % screen)
    state = termios.tcgetattr(term)
    if state[3] & (termios.ECHO | termios.ICANON):
        problems.append("the terminal still echoes or waits for whole lines")
    if state[6][termios.VMIN] not in (1, b"\x01"):
        problems.append("a later read of the terminal does not wait for a key (min %r)" % state[6][termios.VMIN])
    os.write(lead, b"later\r")
    if read(lead):
        problems.append("what is typed after it is written back")
    # Run again (as the login screen does), it throws away what was typed meanwhile.
    subprocess.run(["sh", script], stdin=term, stdout=subprocess.DEVNULL, timeout=20, check=True)
    time.sleep(0.1)
    if select.select([term], [], [], 0)[0]:
        problems.append("what was typed is still there to read: %r" % os.read(term, 100))
    none = subprocess.run(["sh", script], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=20)
    if none.returncode != 0 or none.stdout:
        problems.append("without a terminal it ended with %d and said %r" % (none.returncode, none.stdout))
    for p in problems:
        print("quiet_console: " + p)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
