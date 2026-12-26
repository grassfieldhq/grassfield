#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""A pretend phone that speaks the KDE Connect protocol, version 8, to a running kdeconnectd (ADR-0093; tests/integration/connect_engine.sh,
spikes/connect). It connects, then does what its standard input says and prints every packet it receives ("<< TYPE BODY").

usage: fake-connect-phone.py HOST DEVICE_ID FOLDER
  DEVICE_ID  the computer's own id (org.kde.kdeconnect.daemon.selfId)
  FOLDER     keeps the phone's id and certificate: the same folder is the same phone; what the computer sends goes to its "received"

The variable GF_PHONE_PAUSE makes it stop for so many seconds in the middle of each file it receives. With GF_PHONE_GRASSFIELD=1 it is
another computer with Grassfield Connect.

One command a line: pair | accept | unpair | battery N | notify | call | file NAME open|quiet | send TYPE JSON | say JSON | quit
"""
import base64
import json
import os
import select
import socket
import ssl
import subprocess
import sys
import threading
import time
import uuid
from pathlib import Path

PORT = 1716
COMPUTER = os.environ.get("GF_PHONE_GRASSFIELD") == "1"
NAME = "Test computer" if COMPUTER else "Test phone"
KIND = "desktop" if COMPUTER else "phone"
SENDS = ["kdeconnect.notification", "kdeconnect.telephony", "kdeconnect.battery", "kdeconnect.clipboard", "kdeconnect.share.request",
         "kdeconnect.runcommand.request", "kdeconnect.mousepad.request", "kdeconnect.mpris",
         "kdeconnect.mpris.request", "kdeconnect.lock.request"]
TAKES = ["kdeconnect.notification", "kdeconnect.notification.reply", "kdeconnect.notification.request", "kdeconnect.notification.action",
         "kdeconnect.telephony.request_mute", "kdeconnect.clipboard", "kdeconnect.clipboard.connect", "kdeconnect.findmyphone.request",
         "kdeconnect.runcommand", "kdeconnect.battery", "kdeconnect.mpris", "kdeconnect.share.request"]
if COMPUTER:
    SENDS.append("grassfield.connect.1")
    TAKES.append("grassfield.connect.1")


def packet(kind, extra=None, **body):
    return (json.dumps({"id": int(time.time() * 1000), "type": kind, "body": body, **(extra or {})}) + "\n").encode()


def identity(folder):
    """The id and a self-signed certificate whose common name is it, as the protocol asks."""
    cert, key, name = folder / "cert.pem", folder / "key.pem", folder / "id"
    if not name.exists():
        device = uuid.uuid4().hex
        subprocess.run(["openssl", "req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1", "-nodes", "-days", "3650",
                        "-subj", f"/CN={device}", "-keyout", key, "-out", cert], check=True, capture_output=True)
        name.write_text(device)
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(cert, key)
    return name.read_text(), context


def serve(listener, context, content):
    raw, _ = listener.accept()
    with context.wrap_socket(raw, server_side=True) as link:
        link.sendall(content)
    listener.close()


def fetch(host, port, size, target):
    """The side that receives a file opens the connection, and is the TLS client."""
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
    context.check_hostname = False
    context.verify_mode = ssl.CERT_NONE
    context.load_cert_chain(target.parent.parent / "cert.pem", target.parent.parent / "key.pem")
    content, pause = bytearray(), float(os.environ.get("GF_PHONE_PAUSE", 0))
    with context.wrap_socket(socket.create_connection((host, port), 10)) as link:
        while len(content) < size:
            data = link.recv(65536)
            if not data:
                break
            content += data
            if len(content) > size // 2 and pause:
                time.sleep(pause)
                pause = 0
    target.parent.mkdir(exist_ok=True)
    target.write_bytes(content)
    print("received", target.name, len(content), flush=True)


def main():
    if len(sys.argv) != 4:
        print(__doc__, file=sys.stderr)
        return 2
    host, target = sys.argv[1], sys.argv[2]
    device, context = identity(Path(sys.argv[3]))
    raw = socket.create_connection((host, PORT), 10)
    # In the clear: who connects, to whom. The side that opened the connection is then the TLS server.
    raw.sendall(packet("kdeconnect.identity", deviceId=device, deviceName=NAME, protocolVersion=8, targetDeviceId=target, targetProtocolVersion=8))
    link = context.wrap_socket(raw, server_side=True)
    link.sendall(packet("kdeconnect.identity", deviceId=device, deviceName=NAME, deviceType=KIND, protocolVersion=8,
                        incomingCapabilities=TAKES, outgoingCapabilities=SENDS))
    print("connected", device, flush=True)

    def act(line):
        word, _, rest = line.strip().partition(" ")
        if word == "pair":
            link.sendall(packet("kdeconnect.pair", pair=True, timestamp=int(time.time())))
        elif word == "accept":
            link.sendall(packet("kdeconnect.pair", pair=True))
        elif word == "unpair":
            link.sendall(packet("kdeconnect.pair", pair=False))
        elif word == "battery":
            link.sendall(packet("kdeconnect.battery", currentCharge=int(rest), isCharging=False, thresholdEvent=0))
        elif word == "notify":
            link.sendall(packet("kdeconnect.notification", id="0|org.example.chat|1", appName="Chat", title="Ama", isClearable=True,
                                ticker="Ama: See you <b>tomorrow</b>?", text="See you <b>tomorrow</b>?", requestReplyId="r-1",
                                actions=["Mark as read"]))
        elif word == "call":
            link.sendall(packet("kdeconnect.telephony", event="ringing", phoneNumber="+10000000000", contactName="Ama"))
        elif word == "file":
            name, _, how = rest.rpartition(" ")
            content = b"hello from the phone\n"
            listener = socket.create_server((link.getsockname()[0], 0))
            threading.Thread(target=serve, args=(listener, context, content), daemon=True).start()
            link.sendall(packet("kdeconnect.share.request", {"payloadSize": len(content),
                                                             "payloadTransferInfo": {"port": listener.getsockname()[1]}},
                                filename=name, open=how == "open", numberOfFiles=1, totalPayloadSize=len(content)))
        elif word == "say":  # to another Grassfield computer: a message carried as an address
            text = base64.urlsafe_b64encode(json.dumps(json.loads(rest)).encode()).decode().rstrip("=")
            link.sendall(packet("kdeconnect.share.request", url="grassfield-connect:" + text))
        elif word == "send":
            kind, _, body = rest.partition(" ")
            link.sendall(packet(kind, **json.loads(body)))
        return word != "quit"

    pending, typed = b"", b""
    while True:
        # What TLS has decrypted already does not show in select().
        ready = [link] if link.pending() else select.select([link, sys.stdin], [], [])[0]
        if sys.stdin in ready:
            # Read raw: lines left in Python's own buffer would not show in select().
            data = os.read(sys.stdin.fileno(), 65536)
            if not data:
                return 0
            typed += data
            while b"\n" in typed:
                line, typed = typed.split(b"\n", 1)
                if not act(line.decode()):
                    return 0
        if link in ready:
            data = link.recv(65536)
            if not data:
                print("closed by the computer", flush=True)
                return 0
            pending += data
            while b"\n" in pending:
                line, pending = pending.split(b"\n", 1)
                got = json.loads(line)
                print("<<", got["type"], json.dumps(got["body"])[:300], flush=True)
                scheme, _, text = str(got["body"].get("url", "")).partition(":")
                if scheme == "grassfield-connect":
                    print("said", base64.urlsafe_b64decode(text + "=" * (-len(text) % 4)).decode(), flush=True)
                if got["type"] == "kdeconnect.share.request" and "port" in got.get("payloadTransferInfo", {}):
                    target = Path(sys.argv[3]) / "received" / Path(got["body"]["filename"]).name
                    threading.Thread(target=fetch, args=(host, got["payloadTransferInfo"]["port"], got["payloadSize"], target), daemon=True).start()


if __name__ == "__main__":
    sys.exit(main())
