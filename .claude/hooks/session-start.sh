#!/bin/sh
# SessionStart: bring in the team's latest rules, say what this machine still needs, and where the branch stands.
# Prints to stdout, which Claude Code adds to the session's context. Never fails the session.
cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0

GIT_TERMINAL_PROMPT=0 git fetch -q origin 2>/dev/null
branch=$(git branch --show-current)

# Rules changed on GitHub since this branch left main? (CLAUDE.md was loaded before this hook ran.)
git diff --quiet HEAD...origin/main -- CLAUDE.md .claude 2>/dev/null || rules_changed=1

# On a clean main, take the new commits (fast-forward only, so nothing local can be lost).
if [ "$branch" = main ] && [ -z "$(git status --porcelain)" ]; then
	n=$(git rev-list --count HEAD..origin/main 2>/dev/null)
	if [ "${n:-0}" -gt 0 ] && git merge -q --ff-only origin/main 2>/dev/null; then
		echo "Pulled $n new commit(s) from GitHub into main."
	fi
fi
if [ -n "$rules_changed" ]; then
	echo "TEAM RULES CHANGED on GitHub (CLAUDE.md or .claude/). Before any work, read the new rules with 'git show origin/main:CLAUDE.md' and follow them; they replace the CLAUDE.md loaded at the start of this session."
fi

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
echo "Branch $branch; ${behind:-?} commits behind origin/main. Follow 'Start of every session' in CLAUDE.md."
exit 0
