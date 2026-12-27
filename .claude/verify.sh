#!/usr/bin/env bash
set -uo pipefail
cd "${1:-$(dirname "$0")/..}" || exit 1
# Usage: verify.sh [repo]. StyLua check, Selene, Lune specs, rojo build, gameee contract; luau-lsp skipped (CI downloads defs).
tmp=$(mktemp -d)
rc=0
out=$( { stylua --check src && selene src && lune run test && rojo build -o "$tmp/place.rbxl" &&
	{ [ ! -f tools/check_contract.luau ] || lune run tools/check_contract; }; } 2>&1) || { echo "$out"; rc=1; }
rm -f "$tmp/place.rbxl"
rmdir "$tmp"
exit $rc
