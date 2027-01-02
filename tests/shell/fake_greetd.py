#!/usr/bin/env python3
"""A fake greetd for the greeter's tests (ADR-0071; tests/shell/greeter_nested.sh).

  python3 -I tests/shell/fake_greetd.py --socket PATH --log PATH --password TEST_PASSWORD [options]

Speaks greetd's IPC on a unix socket: each message is a u32 length in NATIVE byte order, then that many bytes of UTF-8 JSON.
Requests it understands: create_session, post_auth_message_response, start_session, cancel_session. Replies: success,
error (auth_error or error, with a description), auth_message (visible, secret, info, error).

The conversation after create_session is scripted: the --pre messages in order (info:TEXT or error:TEXT, each shown, none
answered), then a visible prompt when --visible-prompt is given, then the secret prompt ("Password: "), then, with
--second-secret, a second secret prompt after a right password. The password answered to the first secret prompt is compared
with --password; right: success (the greeter then starts its session), wrong: an auth_error. An info or error message does not
wait for an answer longer than --info-wait seconds: Quickshell may or may not acknowledge it. With --hold-info an
acknowledgement does not advance it (the message stays on screen for the whole --info-wait). --create-error TEXT makes
create_session fail with a greetd error. --cancel-error TEXT answers a cancel_session with that error when no session is under
way (greetd's answer to the cancel of an attempt that had already failed).

The log (--log, JSON lines, mode 0600) NEVER holds a password: a post_auth_message_response is logged as
{"type": "post_auth_message_response", "response": "<redacted>" or null, "password_matched": true|false|null}. The start_session
command and environment are logged as received. Every request and every reply is one line, with its time in seconds ("at"); "event" lines mark the socket
(listening, connected, closed). Stop with SIGTERM or --max-seconds. Standard library only; run with python3 -I.
"""
import argparse
import json
import os
import signal
import socket
import struct
import sys
import time


def recv_exact(conn, n):
    data = b""
    while len(data) < n:
        chunk = conn.recv(n - len(data))
        if not chunk:
            return None
        data += chunk
    return data


def read_message(conn):
    head = recv_exact(conn, 4)
    if head is None:
        return None
    (length,) = struct.unpack("=I", head)
    if length > 1 << 20:
        return None
    body = recv_exact(conn, length)
    if body is None:
        return None
    return json.loads(body.decode("utf-8"))


def send_message(conn, obj):
    body = json.dumps(obj).encode("utf-8")
    conn.sendall(struct.pack("=I", len(body)) + body)


class Log:
    def __init__(self, path):
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
        self.f = os.fdopen(fd, "a", encoding="utf-8")

    def line(self, **kw):
        self.f.write(json.dumps({**kw, "at": round(time.monotonic(), 3)}, ensure_ascii=False) + "\n")
        self.f.flush()


class Session:
    """One scripted authentication conversation."""

    def __init__(self, args, user):
        self.args = args
        self.user = user
        self.steps = []
        for item in args.pre:
            kind, _, text = item.partition(":")
            if kind not in ("info", "error"):
                raise SystemExit("--pre wants info:TEXT or error:TEXT")
            self.steps.append((kind, text))
        if args.visible_prompt:
            self.steps.append(("visible", args.visible_prompt))
        self.steps.append(("secret", "Password: "))
        self.index = -1
        self.matched = None
        self.secrets_answered = 0

    def next_message(self):
        """The next auth_message, or None when the conversation is over."""
        self.index += 1
        if self.index < len(self.steps):
            kind, text = self.steps[self.index]
            return {"type": "auth_message", "auth_message_type": kind, "auth_message": text}
        return None

    def current_kind(self):
        return self.steps[self.index][0] if 0 <= self.index < len(self.steps) else None


def serve(conn, args, log, stop):
    session = None
    advance_at = None  # when to send the next message without an acknowledgement (after an info or error message)
    conn.settimeout(0.05)

    def say(obj):
        log.line(direction="reply", **obj)
        send_message(conn, obj)

    def step():
        nonlocal session, advance_at
        advance_at = None
        msg = session.next_message()
        if msg is None:
            say({"type": "success"} if session.matched else {"type": "error", "error_type": "auth_error", "description": "pam_authenticate: AUTH_ERR"})
            return
        say(msg)
        if msg["auth_message_type"] in ("info", "error"):
            advance_at = time.monotonic() + args.info_wait

    while not stop["now"]:
        if advance_at is not None and time.monotonic() >= advance_at and session is not None:
            step()
        try:
            conn.settimeout(0.05)
            first = conn.recv(4, socket.MSG_PEEK)
            if not first:
                return
        except socket.timeout:
            continue
        except OSError:
            return
        conn.settimeout(5)
        try:
            request = read_message(conn)
        except (socket.timeout, ValueError):
            return
        finally:
            conn.settimeout(0.05)
        if request is None:
            return
        kind = request.get("type")
        if kind == "create_session":
            log.line(direction="request", type=kind, username=request.get("username"))
            if args.create_error:
                say({"type": "error", "error_type": "error", "description": args.create_error})
                continue
            session = Session(args, request.get("username"))
            step()
        elif kind == "post_auth_message_response":
            answered = session.current_kind() if session else None
            response = request.get("response")
            if answered == "secret":
                session.secrets_answered += 1
                if session.secrets_answered == 1:
                    session.matched = response == args.password
                log.line(direction="request", type=kind, response="<redacted>", password_matched=(response == args.password))
                # A second secret prompt after the right password (an expired password's new one): the greeter must refuse it.
                if session.matched and args.second_secret and session.secrets_answered == 1:
                    session.steps.append(("secret", "New password: "))
                if not session.matched:
                    session.index = len(session.steps)
            else:
                log.line(direction="request", type=kind, response=None if response is None else "<redacted>", password_matched=None)
                if args.hold_info and answered in ("info", "error"):
                    continue
            step()
        elif kind == "start_session":
            log.line(direction="request", type=kind, cmd=request.get("cmd"), env=request.get("env"))
            say({"type": "success"})
        elif kind == "cancel_session":
            log.line(direction="request", type=kind)
            over = session is None or session.matched is False
            session = None
            advance_at = None
            say({"type": "error", "error_type": "error", "description": args.cancel_error} if over and args.cancel_error else {"type": "success"})
        else:
            log.line(direction="request", type=str(kind), unknown=True)
            say({"type": "error", "error_type": "error", "description": "unknown request"})


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--socket", required=True)
    ap.add_argument("--log", required=True)
    ap.add_argument("--password", required=True, help="the one password the fake accepts (a test value, never a real one)")
    ap.add_argument("--pre", action="append", default=[], metavar="info:TEXT|error:TEXT")
    ap.add_argument("--visible-prompt", default="", metavar="TEXT", help="a visible (echoed) prompt before the password")
    ap.add_argument("--second-secret", action="store_true", help="a second secret prompt after the right password")
    ap.add_argument("--hold-info", action="store_true", help="an acknowledgement of an info or error message does not advance")
    ap.add_argument("--create-error", default="", metavar="TEXT", help="answer create_session with a greetd error")
    ap.add_argument("--cancel-error", default="", metavar="TEXT", help="answer the cancel of an attempt that is over with this greetd error")
    ap.add_argument("--info-wait", type=float, default=0.4)
    ap.add_argument("--max-seconds", type=float, default=300)
    args = ap.parse_args()

    log = Log(args.log)
    if os.path.exists(args.socket):
        os.unlink(args.socket)
    srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    srv.bind(args.socket)
    os.chmod(args.socket, 0o600)
    srv.listen(4)
    srv.settimeout(0.2)
    stop = {"now": False}
    signal.signal(signal.SIGTERM, lambda *_: stop.update(now=True))
    signal.signal(signal.SIGINT, lambda *_: stop.update(now=True))
    log.line(event="listening", socket=args.socket)
    print("fake_greetd: listening on %s" % args.socket, flush=True)
    deadline = time.monotonic() + args.max_seconds
    try:
        while not stop["now"] and time.monotonic() < deadline:
            try:
                conn, _ = srv.accept()
            except socket.timeout:
                continue
            log.line(event="connected")
            try:
                serve(conn, args, log, stop)
            except (BrokenPipeError, ConnectionResetError):
                pass
            finally:
                conn.close()
                log.line(event="closed")
    finally:
        srv.close()
        try:
            os.unlink(args.socket)
        except OSError:
            pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
