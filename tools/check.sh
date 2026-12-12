#!/usr/bin/env bash
# Checks every plugin, as CI does:
#   - its Lua compiles (luac -p);
#   - its plugin.toml passes the catalog's own rules (tools/plugin-index.py of Jantar,
#     from JANTAR_SRC, default ../jantar), so what passes here publishes;
#   - its tests in tests/<name>/test.lua pass (tests/harness.lua, recorded data).
# Needs lua5.4 and python3 (3.11+).
set -euo pipefail
cd "$(dirname "$0")/.."
JANTAR_SRC=${JANTAR_SRC:-../jantar}
LUAC=$(command -v luac5.4 || command -v luac)
LUA=$(command -v lua5.4 || command -v lua)
failed=0

for dir in plugins/*/; do
    name=$(basename "$dir")
    "$LUAC" -p "$dir"plugin.lua || failed=1
    if [[ ! -f tests/$name/test.lua ]]; then
        echo "$name: no tests (tests/$name/test.lua)" >&2
        failed=1
        continue
    fi
    "$LUA" tests/harness.lua "$name" || failed=1
done

out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
python3 "$JANTAR_SRC/tools/plugin-index.py" . "$out" || failed=1

if ((failed)); then
    echo "check: FAILED" >&2
    exit 1
fi
echo "check: all plugins pass"
