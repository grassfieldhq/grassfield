#!/usr/bin/env python3
"""A stand-in Ollama for tests/shell/say_score.sh, on 127.0.0.1:11434 of its own network: MODE right gives each sentence its expected
answer, wrong always says dark, broken gives another form, missing answers 404. It writes the requests it got to LOG.
Usage: ollama.py SENTENCES LOG MODE"""
import http.server
import json
import sys

data = json.load(open(sys.argv[1], encoding="utf-8"))
wanted = {s["say"]: s for s in data["sentences"]}
log = open(sys.argv[2], "a", encoding="utf-8")
mode = sys.argv[3]


def action(text, lang):
    parts = text.split(" ")
    names = {a["id"]: a["name"] for a in data["apps"][lang]}
    value = names[parts[1]] if parts[0] == "open" else int(parts[1]) if parts[1].isdigit() else parts[1]
    if parts[0] in ("calm", "nightlight"):  # the model's own words for these two (Say.js, MEANS)
        value = {"on": "start", "off": "stop"}.get(value, value)
    out = {"action": parts[0], "value": value}
    if len(parts) > 2:
        out["app"] = "" if parts[2] == "-" else names[parts[2]]
    return out


class Handler(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        log.write(json.dumps({"path": self.path, "body": body}) + "\n")
        log.flush()
        s = wanted[body["prompt"]]
        if mode == "right":
            answer = {"possible": bool(s["steps"]), "actions": [action(t, s["lang"]) for t in s["steps"]]}
        elif mode == "wrong":
            answer = {"possible": True, "actions": [{"action": "appearance", "value": "dark"}]}
        else:
            answer = {"possible": True, "actions": [{"action": "shutdown", "value": "now"}]}
        reply = json.dumps({"response": json.dumps(answer), "done": True} if mode != "missing" else {"error": "model 'x' not found"}).encode()
        self.send_response(404 if mode == "missing" else 200)
        self.send_header("Content-Length", str(len(reply)))
        self.end_headers()
        self.wfile.write(reply)

    def log_message(self, *args):
        pass


server = http.server.HTTPServer(("127.0.0.1", 11434), Handler)
print("ready", flush=True)
server.serve_forever()
