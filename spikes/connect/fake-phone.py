#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Spike of ADR-0093 (Grassfield Connect): a pretend phone that speaks the KDE Connect protocol, version 8, over the network.
# It connects to a running kdeconnectd, asks to pair, and once accepted sends a battery level, a notification with a reply
# field and an incoming call; every packet it receives is printed. Not a product file: nothing installs or imports it.
#
# usage: fake-phone.py HOST DEVICE_ID [SECONDS]
#   DEVICE_ID   the desktop's own id: gdbus call --session --dest org.kde.kdeconnect --object-path /modules/kdeconnect \
#                 --method org.kde.kdeconnect.daemon.selfId
#   SECONDS     how long it stays (25)
import datetime
import json
import socket
import ssl
import sys
import tempfile
import time
import uuid
from pathlib import Path

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.x509.oid import NameOID

PORT = 1716
NAME = "Test phone"
SENDS = ["kdeconnect.notification", "kdeconnect.telephony", "kdeconnect.battery", "kdeconnect.clipboard",
         "kdeconnect.share.request", "kdeconnect.runcommand.request", "kdeconnect.mousepad.request"]
TAKES = ["kdeconnect.notification.reply", "kdeconnect.notification.request", "kdeconnect.notification.action",
         "kdeconnect.telephony.request_mute", "kdeconnect.clipboard", "kdeconnect.clipboard.connect",
         "kdeconnect.findmyphone.request", "kdeconnect.runcommand", "kdeconnect.battery"]


def packet(kind, **body):
    return (json.dumps({"id": int(time.time() * 1000), "type": kind, "body": body}) + "\n").encode()


def identity(device, folder):
    """A self-signed certificate whose common name is the device id, as the protocol asks; returns (certificate, key) paths."""
    key = ec.generate_private_key(ec.SECP256R1())
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, device)])
    now = datetime.datetime.now(datetime.timezone.utc)
    cert = (x509.CertificateBuilder().subject_name(name).issuer_name(name).public_key(key.public_key()).serial_number(1)
            .not_valid_before(now - datetime.timedelta(days=365)).not_valid_after(now + datetime.timedelta(days=3650))
            .sign(key, hashes.SHA256()))
    paths = Path(folder, "cert.pem"), Path(folder, "key.pem")
    paths[0].write_bytes(cert.public_bytes(serialization.Encoding.PEM))
    paths[1].write_bytes(key.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                                           serialization.NoEncryption()))
    return paths


def main():
    if len(sys.argv) not in (3, 4):
        print("usage: fake-phone.py HOST DEVICE_ID [SECONDS]", file=sys.stderr)
        return 2
    host, target = sys.argv[1], sys.argv[2]
    end = time.time() + float(sys.argv[3] if len(sys.argv) == 4 else 25)
    device = uuid.uuid4().hex
    raw = socket.create_connection((host, PORT), 10)
    # In the clear: who connects, to whom. The side that opened the connection is then the TLS server.
    raw.sendall(packet("kdeconnect.identity", deviceId=device, deviceName=NAME, protocolVersion=8, targetDeviceId=target,
                       targetProtocolVersion=8))
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    with tempfile.TemporaryDirectory() as folder:
        context.load_cert_chain(*identity(device, folder))
    link = context.wrap_socket(raw, server_side=True)
    link.sendall(packet("kdeconnect.identity", deviceId=device, deviceName=NAME, deviceType="phone", protocolVersion=8,
                        incomingCapabilities=TAKES, outgoingCapabilities=SENDS))
    link.sendall(packet("kdeconnect.pair", pair=True, timestamp=int(time.time())))
    link.settimeout(1)
    paired, pending = False, b""
    while time.time() < end:
        try:
            data = link.recv(65536)
        except TimeoutError:
            continue
        if not data:
            print("closed by the desktop", flush=True)
            break
        pending += data
        while b"\n" in pending:
            line, pending = pending.split(b"\n", 1)
            got = json.loads(line)
            print("<<", got["type"], json.dumps(got["body"])[:200], flush=True)
            if got["type"] == "kdeconnect.pair" and got["body"].get("pair") and not paired:
                paired = True
                link.sendall(packet("kdeconnect.battery", currentCharge=64, isCharging=False, thresholdEvent=0))
                link.sendall(packet("kdeconnect.notification", id="0|org.example.chat|1", appName="Chat", title="Ama",
                                    ticker="Ama: See you <b>tomorrow</b>?", text="See you <b>tomorrow</b>?", isClearable=True,
                                    requestReplyId="r-1", actions=["Mark as read"]))
                link.sendall(packet("kdeconnect.telephony", event="ringing", phoneNumber="+10000000000", contactName="Ama"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
