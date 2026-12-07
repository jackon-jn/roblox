# Roblox game (name TBD)

A two-person Roblox project. The code lives in this repo. The world (map, lighting, UI built in Studio) lives in the shared Roblox place.

## Who owns what

| What | Lives in | How you change it |
|---|---|---|
| Scripts (`src/`) | this repo | edit the files, sync with Rojo; never edit them inside Studio |
| Map, lighting, terrain, UI built in Studio | the shared place (Team Create) | edit in Studio together |
| RemoteEvents | server code | created at startup, never placed by hand |

## One-time setup

Steps marked **(by hand)** need a browser or your Roblox account. Claude Code can run the rest for you (see [Set up with Claude Code](#set-up-with-claude-code)).

1. **(by hand)** Accept the GitHub invite. Then in GitHub **Settings → Emails**, turn on **Keep my email addresses private** and **Block command line pushes that expose my email**. This repo is public, so every commit shows the email it was made with.
2. Clone the repo and set your commit email to your GitHub no-reply address (`<id>+<username>@users.noreply.github.com`, shown on that Emails page):
   ```sh
   git clone https://github.com/jackon-jn/roblox.git
   cd roblox
   git config user.email "<your no-reply address>"
   ```
3. Install [Rokit](https://github.com/rojo-rbx/rokit), then run `rokit install` in the repo. It installs the pinned Rojo, StyLua, Selene, luau-lsp and Lune.
4. Install the Rojo plugin into Studio (Studio must be installed): `rojo plugin install`.
5. Download the Roblox type definitions (gitignored):
   `curl -sSfL https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau -o globalTypes.d.luau`
6. **(by hand) Roblox access.** Both of you must complete Roblox's age check (ID or face estimate) before Team Create lets you work together, and you must be Roblox friends. The owner opens the place in Studio, clicks **Collaborate**, searches for the friend, sets **Edit** and clicks **Save**. The friend opens it from the [Creator Dashboard](https://create.roblox.com/dashboard/creations) → the game tile → **Edit in Studio**.
7. **(by hand) Open your dev place.** Rojo must never sync into the shared place, so each person has a dev place, already made: `jackson dev` and `omivie dev`. Open yours from the Creator Dashboard → the game → **Places**. (A new one: open the shared place, **File → Publish As** → this game → **Add as a new place** → **Create**, then add its ID to `servePlaceIds` in `default.project.json`.)
8. Editor: VS Code with the *Luau Language Server* and *StyLua* extensions, and/or Claude Code.

## Set up with Claude Code

1. Install [Claude Code](https://code.claude.com) and `jq` (the project's check hook needs it: `brew install jq` on macOS, `winget install jqlang.jq` on Windows).
2. In the folder where you keep projects, run `claude` and paste:
   > Clone https://github.com/jackon-jn/roblox and set it up by following "One-time setup" in its README. Run every step you can. For steps marked (by hand), tell me exactly what to do and wait for me. Run `rokit install --no-trust-check`, because you can't answer its trust prompt. For my commit email, build the no-reply address from `gh api user` (`<id>+<login>@users.noreply.github.com`) if gh is logged in; otherwise ask me.
3. When it's done, quit and run `claude` again inside the `roblox` folder, so the project's instructions, skills and check hook load. Then ask: *"Connect to Roblox Studio using the roblox-agent-studio skill."*

## Daily loop

1. `git switch main && git pull`, then `git switch -c <your-name>/<topic>`.
2. If the shared map changed, refresh your dev place. Open the shared place, then **File → Publish As** → this game → select **your dev place** → **Overwrite**. Never pick `Test` while your dev place is open: that overwrites the shared map.
3. Open your dev place, run `rojo serve` and click **Connect** in the Rojo plugin.
4. Before you push, run `stylua src && selene src && lune run test`.
5. Push and open a pull request. CI runs the same checks. Merge when it's green, and keep branches to a day or two.
6. If your feature needs a change in the shared place (a part, a UI screen), say so in the PR.

## Rules that prevent lost work

- Never run Rojo against the shared place. Two Rojo sessions in one place overwrite each other's scripts. Rojo enforces this: it syncs only into the places listed in `servePlaceIds` in `default.project.json` (`jackson dev` and `omivie dev`).
- Only one person edits a script at a time. If you're both on one system, split it into separate files.
- Never push straight to `main` or force-push it. Use `git revert` for anything already pushed.
- Never commit API keys or `.ROBLOSECURITY` cookies. A leaked cookie lets someone take over the Roblox account.

## Commands

```sh
rojo serve                 # sync src/ into your dev place
rojo sourcemap -o sourcemap.json
lune run test              # headless specs
stylua src                 # format
selene src                 # lint
```
