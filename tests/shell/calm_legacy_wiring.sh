#!/usr/bin/env bash
# Calm's deadline file before Q-42 (static). Calm took over Do Not Disturb, and its deadline moved from dnd-until.json to
# calm-until.json (docs/specs/notifications.md). While the new file does not exist, shell/notifications/Notifications.qml reads
# the old one once, keeps its "until" (CalmMode.parse: the same field, the same 48-hour bound) and saves it under the new name;
# it never writes the old file. The parse is tested by behaviour (tests/unit/tst_calmmode.qml, test_legacyFile); this checks the glue.
set -uo pipefail
root=${WIRING_ROOT:-$(git -C "$(dirname "$0")" rev-parse --show-toplevel)}
cd "$root" || exit 2
fail=0
check() { if "$@"; then echo "PASS: $desc"; else echo "FAIL: $desc"; fail=1; fi; }
f=shell/notifications/Notifications.qml

desc="the old file is asked for only after the new one failed to load, and only until the state is read"
check grep -qF 'path: root.calmLegacyTried && !root.calmUntilRead ? root.stateDir + "/dnd-until.json" : ""' "$f"

desc="the new file's failure tries the old file once before the state counts as read"
check bash -c 'b=$(awk "/id: calmReader/,/^    }/" "$1"); grep -qF "if (!root.calmLegacyTried) {" <<<"$b" && grep -qF "root.calmLegacyTried = true;" <<<"$b"' _ "$f"

desc="the old file's deadline goes through CalmMode.parse and is saved under the new name with no handled window"
check bash -c 'b=$(awk "/id: calmLegacyReader/,/^    }/" "$1"); grep -qF "const until = CalmMode.parse(text(), Date.now());" <<<"$b" && grep -qF "root.saveCalmState(until, 0);" <<<"$b" && grep -qF "root.calmUntilRead = true;" <<<"$b"' _ "$f"

desc="the old file is never written (only calm-until.json is)"
check bash -c '[ "$(grep -c "dnd-until.json" "$1")" -eq 2 ] && grep -qF "calmUntilPath, CalmMode.serialize(until, handled)" "$1"' _ "$f"

exit $fail
