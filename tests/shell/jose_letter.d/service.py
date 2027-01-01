#!/usr/bin/env python3
"""A stand-in for grassfield-connect (connect/1, docs/specs/connect.md) that writes every line it is sent, for tests/shell/jose_letter.sh.

service.py SOCKET LOG. Two phones give their messages. A text with "silent" in it is not taken, and the phone goes away for one with "gone"."""
import json
import os
import socket
import sys

path, log_path = sys.argv[1:3]
PIXEL, IPHONE = "0123456789abcdef0123456789abcdef", "AA:BB:CC:DD:EE:10"
PEOPLE = [("Amina Njoya", "699 12 34 56", PIXEL, "Pixel"), ("Aminata Sow", "+33611299900", PIXEL, "Pixel"), ("Kofi", "699000001", PIXEL, "Pixel"), ("Kofi", "kofi@example.org", IPHONE, "iPhone")]
server = socket.socket(socket.AF_UNIX)
server.bind(path)
server.listen(4)
with open(os.path.join(os.path.dirname(path), "connect-ready"), "w", encoding="utf-8") as ready:
    ready.write("connect/1\n")
log = open(log_path, "a", encoding="utf-8", buffering=1)
print("ready", flush=True)
while True:
    conn, _ = server.accept()

    def send(**message):
        conn.sendall((json.dumps(message) + "\n").encode())

    for line in conn.makefile(encoding="utf-8"):
        log.write(line)
        message = json.loads(line)
        if message["type"] == "hello":
            send(type="state", v="connect/1", devices=[], callers=[])
        elif message["type"] == "contacts":
            words = message["words"].lower()
            found = [{"name": n, "number": t, "device": d, "phone": p} for n, t, d, p in PEOPLE if n.lower().startswith(words)]
            send(type="contacts", seq=message["seq"], phones=0 if words == "nobody" else 2, people=found)
        elif message["type"] == "write":
            send(type="answer", seq=message["seq"], error="failed" if "silent" in message["text"] else "unknown" if "gone" in message["text"] else "")
