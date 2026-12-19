#!/bin/sh
# Stop: when src/ has uncommitted changes, run the CI checks before Claude ends its turn.
# First failure: exit 2, so Claude gets the problems and keeps working.
# Still failing on that retry (stop_hook_active): let Claude stop and warn the user, so it never loops.
active=$(jq -r '.stop_hook_active // false')
cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
[ -n "$(git status --porcelain -- src)" ] || exit 0
b="$HOME/.rokit/bin"
p=""
out=$("$b/stylua" --check src 2>&1) || p="$p
== stylua --check src
$out"
out=$("$b/selene" src 2>&1) || p="$p
== selene src
$out"
# The session-start hook already reports missing type definitions; skip the type check without them.
if [ -f globalTypes.d.luau ]; then
	if ! out=$("$b/rojo" sourcemap -o sourcemap.json 2>&1); then
		p="$p
== rojo sourcemap (type check skipped)
$out"
	else
		out=$("$b/luau-lsp" analyze --platform roblox --sourcemap sourcemap.json --defs @roblox=globalTypes.d.luau --ignore "src/server/Packages/**" src 2>&1) || p="$p
== luau-lsp analyze
$(printf '%s\n' "$out" | grep -v -e '^\[INFO\]' -e '^\[WARN\]')"
	fi
fi
out=$("$b/lune" run test 2>&1) || p="$p
== lune run test
$out"
[ -z "$p" ] && exit 0
p=$(printf '%s\n' "$p" | tail -n 60)
if [ "$active" = true ]; then
	jq -n --arg m "CI checks still fail after one retry:$p" '{systemMessage: $m}'
	exit 0
fi
printf 'src/ has changes and the CI checks fail. Fix them before you finish:%s\n' "$p" >&2
exit 2
