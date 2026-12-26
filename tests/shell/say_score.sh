#!/usr/bin/env bash
# The tool that scores a local model for Say (scripts/dev/say-score.sh, ADR-0094 D-10), against a stand-in for Ollama
# (say_score.d/ollama.py): a model that is right passes with 100, one that always answers the same or gives another form does not, a
# missing one is an error, and each request holds one sentence of the fixture and nothing of this computer.
# In a network namespace of its own when the machine allows one, so that the owner's Ollama is never asked; else on the machine's
# loopback when the port is free, else SKIP. Prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"
for tool in qs python3; do
  command -v "$tool" >/dev/null || { echo "SKIP: say_score: $tool is not installed"; exit 0; }
done
if [[ ${1:-} == inside ]]; then
  python3 -Ic 'import fcntl, socket, struct; s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); fcntl.ioctl(s, 0x8914, struct.pack("16sh", b"lo", 1))'
elif unshare --user --map-current-user --net true 2>/dev/null; then
  exec unshare --user --map-current-user --net --keep-caps bash "$0" inside
elif ! python3 -c 'import socket; socket.create_server(("127.0.0.1", 11434)).close()' 2>/dev/null; then
  echo "SKIP: say_score: port 11434 is in use here and no network namespace is allowed"
  exit 0
fi
fail=0
tmp=$(mktemp -d "${TMPDIR:-/tmp}/gf-say-test.XXXXXX")
server=""
cleanup() {
  [[ -z $server ]] || kill "$server" 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT

score() { # MODE -> $status, $tmp/out
  python3 -I tests/shell/say_score.d/ollama.py tests/fixtures/say/sentences.json "$tmp/$1.log" "$1" >"$tmp/ready" &
  server=$!
  for _ in {1..100}; do [[ -s $tmp/ready ]] && break; sleep 0.05; done
  status=0
  timeout 60 scripts/dev/say-score.sh a-model >"$tmp/out" 2>&1 || status=$?
  kill "$server"
  wait "$server" 2>/dev/null || true
  server=""
  : >"$tmp/ready"
}
check() { # DESCRIPTION STATUS PATTERN
  if [[ $status == "$2" ]] && grep -q "$3" "$tmp/out"; then
    echo "PASS: say_score: $1"
  else
    echo "FAIL: say_score: $1 (exit $status)"
    tail -n 5 "$tmp/out"
    fail=1
  fi
}
score right
check "a model that is right passes" 0 '"right":100,"of":100,"en":50,"fr":50,"wrong":0,"refused":0.*"passes":true'
score wrong
check "always the same answer does not" 1 '"right":2,"of":100,"en":1,"fr":1,"wrong":98,"refused":0.*"passes":false'
score broken
check "an action outside the list is refused, never run" 1 '"right":0,"of":100,"en":0,"fr":0,"wrong":0,"refused":100'
score missing
check "a missing model is an error" 2 "model 'x' not found"
if python3 -I - "$tmp/right.log" <<'PY'; then
import json, sys
seen = [json.loads(line) for line in open(sys.argv[1], encoding="utf-8")]
said = [s["say"] for s in json.load(open("tests/fixtures/say/sentences.json", encoding="utf-8"))["sentences"]]
assert [r["body"]["prompt"] for r in seen] == said
rest = {json.dumps({k: v for k, v in r["body"].items() if k != "prompt"}) for r in seen}
assert len(rest) == 1 and {r["path"] for r in seen} == {"/api/generate"}
PY
  echo "PASS: say_score: each request holds one sentence, and the rest never changes"
else
  echo "FAIL: say_score: the requests"
  fail=1
fi
exit $fail
