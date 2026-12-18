#!/bin/sh
# PostToolUse on Edit|Write: format, lint and type-check the edited Luau file.
# Problems go to stderr with exit 2, so Claude sees and fixes them at once.
# Windows sends C:\...\x.luau; turn \ into / so the skip patterns below match there too.
f=$(jq -r '.tool_input.file_path // empty' | tr '\\' /)
case "$f" in */Packages/* | */.lune/*) exit 0 ;; *.lua | *.luau) ;; *) exit 0 ;; esac
# Check from the edited file's own repo: a file in another repo has its own sourcemap and config.
d=$(git -C "$(dirname "$f")" rev-parse --show-toplevel 2>/dev/null) || d="${CLAUDE_PROJECT_DIR:-.}"
cd "$d" || exit 0
# globalTypes.d.luau is gitignored, so a worktree uses the main checkout's copy.
defs=globalTypes.d.luau
[ -f "$defs" ] || defs="$(dirname "$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)")/globalTypes.d.luau"
b="$HOME/.rokit/bin"
"$b/stylua" "$f" >/dev/null 2>&1
lint=$("$b/selene" --display-style quiet "$f" 2>&1 | grep -v -e '^Results:' -e '^[0-9]* \(errors\|warnings\|parse errors\)$' -e '^$')
"$b/rojo" sourcemap -o sourcemap.json >/dev/null 2>&1
types=$("$b/luau-lsp" analyze --platform roblox --sourcemap sourcemap.json --defs "@roblox=$defs" --ignore "src/server/Packages/**" "$f" 2>&1 | grep -v -e '^\[INFO\]' -e '^\[WARN\]')
[ -z "$lint$types" ] && exit 0
printf 'Fix before moving on (%s):\n%s\n%s\n' "$f" "$lint" "$types" >&2
exit 2
