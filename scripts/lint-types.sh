#!/usr/bin/env bash
# Type check tools/ga and scripts/*.py with `uv check` (ty). The packages from
# tools/ga/requirements.txt are installed into a cached environment of their
# own, so numpy, numba and matplotlib are checked against their real types.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$root/scripts/tool-versions.sh"

venv="${XDG_CACHE_HOME:-$HOME/.cache}/clanker/types-venv"
uv venv --quiet --clear --python "$TYPES_PYTHON_VERSION" "$venv"
uv pip install --quiet --python "$venv/bin/python" \
  --exclude-newer "$TYPES_EXCLUDE_NEWER" -r "$root/tools/ga/requirements.txt"

cd "$root"
# VIRTUAL_ENV, not --python: that resolves to the base interpreter and its packages.
VIRTUAL_ENV="$venv" uv check --no-project --ty-version "$TY_VERSION" \
  --preview-features check-command
