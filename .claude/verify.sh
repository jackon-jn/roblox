#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/.."
# StyLua check, Selene, Lune headless specs (CLAUDE.md:101-103, .github/workflows/ci.yml); luau-lsp skipped (CI downloads defs).
rc=0
out=$( { stylua --check src && selene src && lune run test; } 2>&1) || { echo "$out"; rc=1; }
exit $rc
