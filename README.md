# Roblox game (name TBD)

A two-person Roblox project, built with Claude Code. The code lives in this repo. The world (map, lighting, terrain) lives in the shared Roblox place `Test`. The full rulebook, which Claude Code loads automatically, is [CLAUDE.md](CLAUDE.md).

## Who owns what

| What | Lives in | How two people change it at once |
|---|---|---|
| Scripts, data tables, UI (built in code), RemoteEvents (made by code) | this repo | each on their own branch; git merges the pull requests |
| Map, lighting, terrain | the shared place `Test` | both in Studio at the same time; Team Create merges live |

Code finds things on the map by **tag**, never by path, so the map can change without breaking code.

| Place | ID | Used for |
|---|---|---|
| `Test` | 119765752663302 | the real game: building together, Team Test, publishing |
| `jackson dev` | 90407164298886 | Jackson's code (Rojo) |
| `jackson dev 2` | 138182319051292 | Jackson's second code place, so two builders can playtest at once (Rojo) |
| `omivie dev` | 81973621804992 | Omivie's code (Rojo) |

## Set up with Claude Code

1. Install Git, [Roblox Studio](https://create.roblox.com), [Claude Code](https://code.claude.com) and the GitHub CLI (`brew install gh` or `winget install GitHub.cli`), then run `gh auth login`.
2. Clone and start Claude Code in the repo:
   ```sh
   git clone https://github.com/jackon-jn/roblox.git
   cd roblox
   claude
   ```
3. Trust the folder when asked, then say **"set me up"**. A session-start check sees what this machine is missing, and Claude runs the `team-setup` skill. It installs the tools and sets your commit email, and it tells you each step only you can do (GitHub invite, email privacy, Roblox age check).
4. When it says so, quit and run `claude` again in the folder so the Studio connection loads.

## One-time setup (what `team-setup` does)

Steps marked **(by hand)** need a browser or your Roblox account.

1. **(by hand)** Accept the GitHub invite. In GitHub **Settings → Emails**, turn on **Keep my email addresses private** and **Block command line pushes that expose my email**. The repo is public, so every commit shows its email.
2. Set your commit email to your GitHub no-reply address: `git config user.email "<id>+<username>@users.noreply.github.com"` (shown on that Emails page).
3. Install `jq`, then [Rokit](https://github.com/rojo-rbx/rokit), then run `rokit install` in the repo. It installs the pinned Rojo, StyLua, Selene, luau-lsp and Lune.
4. Install the Rojo plugin into Studio: `rojo plugin install`.
5. Download the Roblox type definitions (gitignored):
   `curl -sSfL https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/1.70.1/scripts/globalTypes.d.luau -o globalTypes.d.luau`
6. Connect Claude Code to Studio (the `roblox-agent-studio` skill explains how, for macOS and Windows).
7. **(by hand) Roblox access.** Both people complete Roblox's age check (ID or face estimate) and are Roblox friends. The owner opens `Test` in Studio → **Collaborate** → finds the friend → **Edit** → **Save**. Then open the game from the [Creator Dashboard](https://create.roblox.com/dashboard/creations) → **Places**: `Test` to build, your dev place to code.

## Daily loop

1. **Pick work:** `gh issue list`. One issue per feature, assigned to one person. If you split a feature in two halves, first write its contract in `docs/MVP-SPEC.md` (what the server and client send each other) and merge that.
2. **Branch:** `git switch main && git pull`, then `git switch -c <github-login>/<topic>`.
3. **Code:** open your dev place, run `rojo serve` and click **Connect** in the Rojo plugin. Rojo refuses any other place.
4. **Build the map:** in `Test`, together, each in your own **area**. An area is a folder `Workspace.Map.<Area>` whose `Owner` attribute is your GitHub login. Agree new areas first. Terrain and lighting are shared: tell the other person before changing them. If your code needs a map change, make it in `Test` and mention it in the pull request.
5. **Need the newer map in your dev place?** Open `Test` → **File → Publish As** → the game → your dev place → **Overwrite**. Never pick `Test` in that window while a dev place is open.
6. **Ship:** push and open a pull request (the template asks what you changed in `Test` and how you tested). Merge when CI is green.
7. **Release:** whoever merged asks Claude to run `release-to-test`, which puts the new `main` into `Test`. Then play it together with Team Test.

## Rules that prevent lost work

- Rojo never syncs into `Test` except through `release-to-test`. Its `ReleaseLock` in `Test` makes sure only one person releases at a time.
- In `Test`, only change things in your own area. If two people (or two Claudes) edit the same object at once, one edit is lost without a warning.
- New team rules reach both of you automatically: when Claude Code starts, it pulls the latest `main` and re-reads the rules if they changed.
- Only one person works on a feature's files at a time. Issues show who.
- `main` takes changes only through pull requests with green CI. Use `git revert` for anything already pushed.
- Never commit API keys, passwords or `.ROBLOSECURITY` cookies. The repo is public.

## Commands

```sh
rojo serve                 # sync src/ into your dev place
rojo sourcemap -o sourcemap.json
lune run test              # headless specs
stylua src                 # format
selene src                 # lint
```
