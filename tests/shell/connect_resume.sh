#!/usr/bin/env bash
# Continue on <computer> and Resume Its Session in the shell (docs/specs/connect.md CN-14, CN-15; ADR-0093 lot C4): the REAL Connect,
# SessionResume, Desktops and resume panel against tests/shell/connect_resume.d/run.py, which stands for grassfield-connect. The compositor
# and the launches are the stage's (ResumeStage.qml): no program is started. A dev session under `env -i`, every directory under a
# mktemp -d.
# Plain shell test: prints PASS/FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$root"
exec python3 -I tests/shell/connect_resume.d/run.py
