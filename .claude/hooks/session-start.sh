#!/bin/sh
# SessionStart: tell Claude what this machine still needs and where the branch stands.
# Prints to stdout, which Claude Code adds to the session's context. Never fails the session.
cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
b="$HOME/.rokit/bin"
missing=""
for t in rojo stylua selene luau-lsp lune; do
	[ -x "$b/$t" ] || [ -x "$b/$t.exe" ] || missing="$missing $t"
done
command -v jq >/dev/null 2>&1 || missing="$missing jq"
command -v gh >/dev/null 2>&1 || missing="$missing gh"
[ -f globalTypes.d.luau ] || missing="$missing globalTypes.d.luau"
case "$(git config user.email)" in
*@users.noreply.github.com) ;;
*) missing="$missing git-no-reply-email" ;;
esac
if [ -n "$missing" ]; then
	echo "SETUP NEEDED: this machine is missing:$missing. Before any other work, tell the user and run the team-setup skill."
fi
behind=$(git rev-list --count HEAD..origin/main 2>/dev/null)
echo "Branch $(git branch --show-current); ${behind:-?} commits behind origin/main as of the last fetch. Follow 'Start of every session' in CLAUDE.md."
exit 0
