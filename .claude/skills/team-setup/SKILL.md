---
name: team-setup
description: Sets up this repo on a new machine for one of the two developers - GitHub access, no-reply commit email, Rokit tools, Rojo plugin, type definitions, the Studio MCP connection - and walks the person through the browser and Roblox steps only they can do. Use when the session-start note says SETUP NEEDED, or the user asks to set up, install, onboard or "get me ready".
---

# Team setup (new machine)

The human-readable version is README.md, "One-time setup". This skill is the same list with the commands. Work in order, run every step you can, and for each **(by hand)** step tell the person exactly what to click, then wait. Never ask for or store a password, token or cookie.

**Windows.** The repo has no `.gitattributes`, and Git for Windows turns LF into CRLF by default, which breaks the `#!/bin/sh` hooks and `stylua --check`. Clone with `git clone -c core.autocrlf=false https://github.com/jackon-jn/roblox.git C:\dev\roblox`, outside OneDrive, and always start Claude Code from that exact path (a local-scope MCP entry is tied to it, drive-letter case included). PATH changes from `winget install` reach Claude Code only after it restarts.

1. **GitHub CLI.** `gh auth status`. If `gh` is missing: `brew install gh` (macOS) or `winget install GitHub.cli` (Windows). If not logged in, ask the person to run `gh auth login` in a separate terminal (it is interactive), then continue.
2. **Who and access.** `gh api user --jq .login` must be `jackon-jn` or `omivie` (CLAUDE.md, Team). `gh api repos/jackon-jn/roblox --jq .permissions.push` must be `true`; if not, **(by hand)** accept the invite at https://github.com/jackon-jn/roblox/invitations.
3. **Commit email.** `git config user.email "$(gh api user --jq '"\(.id)+\(.login)@users.noreply.github.com"')"`. **(by hand)** At https://github.com/settings/emails turn on "Keep my email addresses private" and "Block command line pushes that expose my email".
4. **jq** (the check hooks need it): `brew install jq` or `winget install jqlang.jq`.
5. **Rokit and the pinned tools.** If `~/.rokit/bin/rokit` is missing: on macOS or Linux run `curl -sSfL https://raw.githubusercontent.com/rojo-rbx/rokit/v1.2.0/scripts/install.sh | bash -s -- 1.2.0`; on Windows, in PowerShell, `Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression` (Windows option 1 in Rokit's README, https://github.com/rojo-rbx/rokit). Then, in the repo, `rokit install --no-trust-check` (you cannot answer its trust prompt; the tools are the ones pinned in `rokit.toml`).
6. **Rojo plugin** (Studio must be installed): `rojo plugin install`.
7. **Type definitions:** `curl -sSfL https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/1.70.1/scripts/globalTypes.d.luau -o globalTypes.d.luau`.
8. **Verify:** `rojo sourcemap -o sourcemap.json && stylua --check src && selene src && lune run test`, then run `.claude/hooks/session-start.sh`. It must print no SETUP NEEDED line.
9. **Gameeee code.** If `C:\dev\gameee` (next to this repo) is missing, clone it next to this one: `git clone -c core.autocrlf=false https://github.com/jackon-jn/gameee.git`, then in it run `rokit install --no-trust-check`. Read its `CLAUDE.md` before any Gameeee work.
10. **Studio MCP.** Follow the `roblox-agent-studio` skill: check `claude mcp list` first, prefer Roblox's official plugin (the person installs it), otherwise add one local entry for this OS. Then Claude Code must be restarted in this folder to load it; prove it with `list_roblox_studios` in the new session.
11. **(by hand) Roblox.** Both people complete Roblox's age check (ID or face estimate) and are Roblox friends. The owner (`jackon-jn`) opens Gameeee (place 92802777016008, universe 10786522329) in Studio → **Collaborate** → finds the friend → **Edit** → **Save**. Then the person opens the game in the Creator Dashboard (https://create.roblox.com/dashboard/creations) → **Places** and opens Gameeee. Gameeee has no personal dev places yet. For the legacy game (universe 10782016887) the same access applies to `Test` for building and the person's own dev place for code. On Windows, with Studio already open, you can open a place yourself: run the running `RobloxStudioBeta.exe` with `-task EditPlace -placeId <id> -universeId <universe id>`.

**Report** as a checklist: done, waiting on the person (with the exact next click), and anything that failed with its error. Setup is finished when step 8 passes and, after the restart, `list_roblox_studios` shows Studio.
