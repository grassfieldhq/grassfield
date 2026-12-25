#!/usr/bin/env bash
# The pictures the shell draws keep their shape and are whole (S2-19, S2-20): tests/security/image_copy_pictures.d/pictures.py over the
# helper that makes them (shell/services/image-copy.py). Prints PASS or FAIL, exits non-zero on failure.
set -euo pipefail
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
if python3 -I "$root/tests/security/image_copy_pictures.d/pictures.py"; then
  echo "PASS: the image helper's reading of pictures"
else
  echo "FAIL: tests/security/image_copy_pictures.sh"
  exit 1
fi
